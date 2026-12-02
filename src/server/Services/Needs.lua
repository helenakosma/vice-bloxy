-- Personal needs (Shared/Needs): hunger, energy, hygiene, health, happiness,
-- social. Server-authoritative.
--
--   * Time-based, paused offline: each player's needs are brought up to date
--     from the time since the last update while they're here. Nothing is
--     saved about the time, so time away never counts.
--   * One loop every TICK seconds over the players in the server (no
--     per-player loops): brings needs up to date, then resting, company, the
--     tired walk speed, reminders, and a push to the client when a value moved.
--   * Restoring: eating and drinking from your inventory ("needs.use"),
--     resting still at a rest place, freshening up at a washroom ("NeedSpot"
--     tagged anchors), company, and gains from other services (Needs.add).
--
-- Profile: data.needs = { v = { hunger = 0-100, ... }, low = { [need] = true } }
-- Router: "needs.get", "needs.use" { id }. Push: { type = "needs", v, low, resting }.
local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local HttpService = game:GetService("HttpService")

local Config = require(ReplicatedStorage.Shared.Needs)
local Products = require(ReplicatedStorage.Shared.Catalog.Products)
local PlayerData = require(script.Parent.PlayerData)
local Notify = require(script.Parent.Notify)
local Router = require(script.Parent.Router)
local Locations = require(script.Parent.Locations)
local Remotes = require(script.Parent.Parent.Remotes)

local Needs = {}

local TICK = 10
local NORMAL_WALK = 16

local lastFold = {} -- player -> os.clock() of the last update
local lastPos = {} -- player -> root position at the last tick
local lastSent = {} -- player -> string of the values last pushed
local resting = {} -- player -> true while resting
local useCooldown = {} -- player -> os.clock()
local washCooldown = {} -- player -> os.clock()

local function clamp(x)
	return math.clamp(x, 0, 100)
end

-- The profile's needs section, filled in if anything is missing.
local function section(data)
	data.needs = data.needs or {}
	local n = data.needs
	n.v = n.v or {}
	for _, k in ipairs(Config.order) do
		if type(n.v[k]) ~= "number" or n.v[k] ~= n.v[k] then
			n.v[k] = Config.Start
		end
	end
	n.low = n.low or {}
	return n
end

-- Bring a player's needs up to date (time online since the last update).
local function fold(player, data)
	local now = os.clock()
	local dt = now - (lastFold[player] or now)
	lastFold[player] = now
	if dt <= 0 then
		return
	end
	local v = section(data).v
	local hours = dt / 3600
	for _, k in ipairs(Config.order) do
		if k ~= "health" then
			v[k] = clamp(v[k] + (Config.PerHour[k] or 0) * hours)
		end
	end
	local H = Config.Health
	if v.hunger < H.FallBelow or v.energy < H.FallBelow then
		v.health = clamp(v.health + H.FallPerHour * hours)
	else
		v.health = clamp(v.health + H.RecoverPerHour * hours)
	end
end

local function snapshot(data)
	local n = section(data)
	local v = {}
	for _, k in ipairs(Config.order) do
		v[k] = math.floor(n.v[k] + 0.5)
	end
	local low = {}
	for k in pairs(n.low) do
		table.insert(low, k)
	end
	return v, low
end

local function push(player, data, force)
	local v, low = snapshot(data)
	local parts = {}
	for _, k in ipairs(Config.order) do
		table.insert(parts, tostring(v[k]))
	end
	local key = table.concat(parts, ",") .. (resting[player] and "r" or "")
	if not force and lastSent[player] == key then
		return
	end
	lastSent[player] = key
	Remotes.Push:FireClient(player, { type = "needs", v = v, low = low, resting = resting[player] == true })
end

-- Low-need reminders: once when a need drops under Low, again only after it
-- has come back up a bit.
local function remind(player, data)
	local n = section(data)
	for _, k in ipairs(Config.order) do
		local value = n.v[k]
		if value < Config.Low and not n.low[k] then
			n.low[k] = true
			local info = Config.info[k]
			Notify.send(player, { title = info.icon .. "  " .. info.low, body = info.hint, app = "needs", category = "system" })
		elseif value >= Config.Low + 10 and n.low[k] then
			n.low[k] = nil
		end
	end
end

-- Exhausted: walk a little slower. Only changes the walk speed when nothing
-- else has (it's the normal speed, or the speed this set).
local function walkSpeed(player, data)
	local humanoid = player.Character and player.Character:FindFirstChildOfClass("Humanoid")
	if not humanoid then
		return
	end
	local E = Config.Effects
	local energy = section(data).v.energy
	if energy < E.TiredBelow then
		if humanoid.WalkSpeed == NORMAL_WALK then
			humanoid.WalkSpeed = E.TiredWalkSpeed
			humanoid:SetAttribute("NeedsTired", true)
		end
	elseif humanoid:GetAttribute("NeedsTired") and energy >= E.TiredBelow + 3 then
		if humanoid.WalkSpeed == E.TiredWalkSpeed then
			humanoid.WalkSpeed = NORMAL_WALK
		end
		humanoid:SetAttribute("NeedsTired", nil)
	end
end

local function addTo(data, deltas, scale)
	local v = section(data).v
	for k, d in pairs(deltas) do
		if type(v[k]) == "number" and type(d) == "number" then
			v[k] = clamp(v[k] + d * (scale or 1))
		end
	end
end

-- For other services: Needs.add(player, { social = 10, happiness = 5 }).
function Needs.add(player, deltas)
	local data = PlayerData.get(player)
	if not data or type(deltas) ~= "table" then
		return
	end
	fold(player, data)
	addTo(data, deltas)
	remind(player, data)
	push(player, data)
end

local function restPlaces()
	local list = {}
	for _, id in ipairs(Config.Rest.places) do
		local place = Locations.resolve(id)
		if place then
			table.insert(list, place)
		end
	end
	return list
end

local function tick(dt)
	local places = restPlaces()
	local roots = {}
	for _, player in ipairs(Players:GetPlayers()) do
		local char = player.Character
		local hum = char and char:FindFirstChildOfClass("Humanoid")
		local root = char and char:FindFirstChild("HumanoidRootPart")
		if root and hum and hum.Health > 0 then
			roots[player] = root.Position
		end
	end
	local hours = dt / 3600
	for _, player in ipairs(Players:GetPlayers()) do
		local data = PlayerData.get(player)
		if data then
			fold(player, data)
			local pos = roots[player]
			-- Resting: still, inside a rest place.
			local isResting = false
			if pos and lastPos[player] and (pos - lastPos[player]).Magnitude < Config.Rest.StillStuds then
				for _, place in ipairs(places) do
					if (pos - place.position).Magnitude < (place.radius or 30) then
						isResting = true
						break
					end
				end
			end
			lastPos[player] = pos
			if isResting then
				addTo(data, Config.Rest.PerHour, hours)
			end
			resting[player] = isResting or nil
			-- Company: another player nearby.
			if pos then
				for other, p in pairs(roots) do
					if other ~= player and (p - pos).Magnitude < Config.Company.Studs then
						addTo(data, Config.Company.PerHour, hours)
						break
					end
				end
			end
			remind(player, data)
			walkSpeed(player, data)
			push(player, data)
		end
	end
end

-- Food and drink in the inventory, with what each restores.
local function foodList(data)
	local list = {}
	for id, e in pairs(data.inventory.items) do
		local restores = Config.Food[id]
		local p = Products.get(id)
		if restores and p and type(e) == "table" and (e.n or 0) > 0 then
			table.insert(list, { id = id, name = p.name, n = e.n, restores = restores })
		end
	end
	table.sort(list, function(a, b)
		return a.name < b.name
	end)
	return list
end

local function setupWashSpot(part)
	if not part:IsA("BasePart") or part:GetAttribute("Need") ~= "hygiene" or part:FindFirstChildOfClass("ProximityPrompt") then
		return
	end
	local prompt = Instance.new("ProximityPrompt")
	prompt.ActionText = "Freshen up"
	prompt.ObjectText = "Washroom"
	prompt.HoldDuration = 2
	prompt.MaxActivationDistance = 10
	prompt.RequiresLineOfSight = false
	prompt.Parent = part
	prompt.Triggered:Connect(function(player)
		local data = PlayerData.get(player)
		if not data then
			return
		end
		local now = os.clock()
		if now - (washCooldown[player] or -math.huge) < Config.Wash.CooldownSeconds then
			Remotes.notify(player, "You've just freshened up")
			return
		end
		washCooldown[player] = now
		fold(player, data)
		addTo(data, { hygiene = Config.Wash.hygiene, happiness = Config.Wash.happiness })
		remind(player, data)
		push(player, data)
		Remotes.notify(player, "🧼 Freshened up · hygiene +" .. Config.Wash.hygiene)
	end)
end

function Needs.start()
	PlayerData.onLoaded(function(player, data)
		section(data)
		lastFold[player] = os.clock() -- time away is skipped
		task.delay(2, function()
			if player.Parent then
				push(player, data, true)
			end
		end)
	end)
	PlayerData.onLeaving(function(player, data)
		fold(player, data)
	end)
	Players.PlayerRemoving:Connect(function(player)
		task.defer(function()
			lastFold[player], lastPos[player], lastSent[player] = nil, nil, nil
			resting[player], useCooldown[player], washCooldown[player] = nil, nil, nil
		end)
	end)

	for _, part in ipairs(CollectionService:GetTagged("NeedSpot")) do
		setupWashSpot(part)
	end
	CollectionService:GetInstanceAddedSignal("NeedSpot"):Connect(setupWashSpot)

	Router.on("needs.get", function(player)
		local data = PlayerData.get(player)
		if not data then
			return nil, "Still loading"
		end
		fold(player, data)
		local v, low = snapshot(data)
		return { v = v, low = low, resting = resting[player] == true, food = foodList(data) }
	end)

	Router.on("needs.use", function(player, args)
		local data = PlayerData.get(player)
		if not data then
			return nil, "Still loading"
		end
		local id = type(args) == "table" and args.id
		if type(id) ~= "string" or #id > 64 then
			return nil, "Unknown item"
		end
		local restores = Config.Food[id]
		local p = Products.get(id)
		local entry = data.inventory.items[id]
		if not (restores and p and p.kind == "treat") then
			return nil, "You can't eat that"
		end
		if type(entry) ~= "table" or (entry.n or 0) < 1 then
			return nil, "You don't have any"
		end
		local now = os.clock()
		if now - (useCooldown[player] or -math.huge) < 1.5 then
			return nil, "One at a time"
		end
		useCooldown[player] = now
		entry.n -= 1
		if entry.n <= 0 then
			data.inventory.items[id] = nil
		end
		fold(player, data)
		addTo(data, restores)
		remind(player, data)
		push(player, data)
		local v, low = snapshot(data)
		return { v = v, low = low, resting = resting[player] == true, food = foodList(data), used = p.name }
	end)

	-- Studio only, for testing: ServerStorage.NeedsDebug:Invoke(player,
	-- { set = { hunger = 20 }, give = "latte" }). Never exists on a live server.
	if RunService:IsStudio() then
		local debug = Instance.new("BindableFunction")
		debug.Name = "NeedsDebug"
		debug.OnInvoke = function(player, opts)
			local data = PlayerData.get(player)
			if not data then
				return "no profile"
			end
			fold(player, data)
			for k, value in pairs(opts.set or {}) do
				section(data).v[k] = clamp(value)
			end
			if opts.give then
				local inv = data.inventory.items
				inv[opts.give] = inv[opts.give] or { n = 0, t = os.time(), from = "test" }
				inv[opts.give].n += 1
			end
			remind(player, data)
			walkSpeed(player, data)
			push(player, data)
			local v = snapshot(data)
			return HttpService:JSONEncode(v)
		end
		debug.Parent = game:GetService("ServerStorage")
	end

	task.spawn(function()
		local last = os.clock()
		while true do
			task.wait(TICK)
			local now = os.clock()
			local ok, err = pcall(tick, now - last)
			last = now
			if not ok then
				warn("[Needs] " .. tostring(err))
			end
		end
	end)
end

return Needs
