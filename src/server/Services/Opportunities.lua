-- Opportunities: favours, social invitations and pet walks (Catalog/
-- Opportunities). Server-authoritative: the client can only ask to see,
-- accept or drop one; every step is checked here against the player's real
-- position (via the location registry) and inventory, and rewards go through
-- Economy with a transaction id per completion, so nothing pays twice.
--
-- Profile (PlayerData):
--   opportunities = { active = { id, step, progress = {}, started } | nil,
--                     done = { [id] = { n, last } }, social = <points> }
--   relationships = { [giverId] = <points> }
--
-- One bounded loop (every CHECK seconds) looks only at players with an active
-- opportunity. Router: "opps.get", "opps.accept" { id }, "opps.abandon".
-- Push to the client: { type = "opp", active = <summary or nil> } (the phone
-- app and the on-screen marker use it).
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Catalog = require(ReplicatedStorage.Shared.Catalog.Opportunities)
local Products = require(ReplicatedStorage.Shared.Catalog.Products)
local Settings = require(ReplicatedStorage.Shared.Economy).Opportunities
local PlayerData = require(script.Parent.PlayerData)
local Economy = require(script.Parent.Economy)
local Notify = require(script.Parent.Notify)
local Router = require(script.Parent.Router)
local Locations = require(script.Parent.Locations)
local Remotes = require(script.Parent.Parent.Remotes)
local Needs = require(script.Parent.Needs)
local History = require(script.Parent.History)
local NeedGains = require(ReplicatedStorage.Shared.Needs).Gains

local Opportunities = {}

local CHECK = 1

local function section(data)
	data.opportunities = data.opportunities or { done = {}, social = 0 }
	data.opportunities.done = data.opportunities.done or {}
	data.opportunities.social = data.opportunities.social or 0
	data.relationships = data.relationships or {}
	return data.opportunities
end

local function moneyFor(def)
	local key = def.rewards and def.rewards.moneyKey
	return key and Settings.Money[key] or 0
end

local function itemCount(data, product)
	local items = data.inventory and data.inventory.items
	local entry = items and items[product]
	return entry and (entry.n or 0) or 0
end

local function takeItem(data, product)
	local entry = data.inventory.items[product]
	entry.n -= 1
	if entry.n <= 0 then
		data.inventory.items[product] = nil
	end
end

-- "check" steps: facts about the character's life, read from their profile.
local CHECKS = {
	movedIn = function(data)
		local lease = data.housing and data.housing.lease
		return lease ~= nil and lease.movedIn ~= nil
	end,
	appliedJob = function(data)
		return data.employment.current ~= nil or next(data.employment.applications) ~= nil
	end,
	employed = function(data)
		return data.employment.current ~= nil
	end,
	transitCard = function(data)
		return data.transit.card == true
	end,
}

-- Is this opportunity for this character (background, done-once)?
local function eligible(data, def, id)
	if def.background and (data.character and data.character.background) ~= def.background then
		return false
	end
	if def.once and section(data).done[id] then
		return false
	end
	return true
end

local function place(id)
	local p = id and Locations.resolve(id)
	return p
end

local function radiusOf(p)
	return math.max(12, p and p.radius or Settings.ArriveStuds)
end

-- What the client is told about the active one (for the phone and the marker).
local function summary(data)
	local active = section(data).active
	if not active then
		return nil
	end
	local def = Catalog.list[active.id]
	if not def then
		return nil
	end
	local step = def.steps[active.step]
	local target, targetName
	local locId = step.location or step.near
	if step.type == "route" then
		locId = step.locations[(active.progress.i or 1)]
	end
	local p = place(locId)
	if p then
		target = { x = p.position.X, y = p.position.Y, z = p.position.Z }
		targetName = p.name
	end
	return {
		id = active.id,
		title = def.title,
		kind = def.kind,
		giver = def.giver.name,
		step = active.step,
		steps = #def.steps,
		text = step.text,
		target = target,
		targetName = targetName,
		stayLeft = step.type == "stay" and math.max(0, math.ceil(step.seconds - (active.progress.t or 0))) or nil,
		routeLeg = step.type == "route" and { (active.progress.i or 1), #step.locations } or nil,
		companion = def.companion and active.step >= 2 and def.companion or nil,
	}
end

local function push(player, data)
	Remotes.Push:FireClient(player, { type = "opp", active = summary(data) })
end

local function rewardText(def)
	local parts = {}
	local money = moneyFor(def)
	if money > 0 then
		table.insert(parts, "$" .. money)
	end
	if (def.rewards.relationship or 0) > 0 then
		table.insert(parts, "+" .. def.rewards.relationship .. " with " .. def.giver.name)
	end
	if (def.rewards.social or 0) > 0 then
		table.insert(parts, "+" .. def.rewards.social .. " social")
	end
	return table.concat(parts, " · ")
end

local function complete(player, data, def, id)
	local opps = section(data)
	local record = opps.done[id] or { n = 0, last = 0 }
	local n = record.n + 1
	local money = moneyFor(def)
	if money > 0 then
		-- one transaction id per completion: a retry can't pay again
		Economy.pay(player, money, "opportunity", def.title, "opp:" .. id .. ":" .. n)
	end
	data.relationships[def.giver.id] = (data.relationships[def.giver.id] or 0) + (def.rewards.relationship or 0)
	opps.social += def.rewards.social or 0
	opps.done[id] = { n = n, last = os.time() }
	opps.active = nil
	if def.intro then
		History.add(player, "intro", def.title)
	else
		History.first(player, "opp." .. def.kind, "First " .. (def.kind == "pet" and "pet walk" or def.kind) .. ": " .. def.title)
	end
	Needs.add(player, {
		social = (def.rewards.social or 0) * NeedGains.opportunitySocialScale,
		happiness = NeedGains.opportunityHappiness,
	})
	Notify.send(player, { title = def.title .. " done", body = rewardText(def), app = "opps", category = "system" })
	push(player, data)
end

local function advance(player, data, def, id)
	local active = section(data).active
	active.step += 1
	active.progress = {}
	if active.step > #def.steps then
		complete(player, data, def, id)
		return
	end
	Notify.send(player, { title = def.title, body = def.steps[active.step].text, app = "opps", category = "system" })
	push(player, data)
end

-- Checks the active step for one player; returns true if it changed.
local function check(player, data)
	local active = section(data).active
	if not active then
		return
	end
	local def = Catalog.list[active.id]
	if not def then
		section(data).active = nil
		return
	end
	local step = def.steps[active.step]
	local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
	local pos = root and root.Position
	local function near(locId, extra)
		local p = place(locId)
		return pos and p and (pos - p.position).Magnitude <= radiusOf(p) + (extra or 0)
	end
	if step.type == "visit" then
		if near(step.location) then
			advance(player, data, def, active.id)
		end
	elseif step.type == "item" then
		if itemCount(data, step.product) >= 1 then
			advance(player, data, def, active.id)
		end
	elseif step.type == "deliver" then
		if near(step.location) then
			if itemCount(data, step.product) >= 1 then
				takeItem(data, step.product)
				advance(player, data, def, active.id)
			elseif not active.progress.warned then
				active.progress.warned = true
				local info = Products.items[step.product]
				local name = info and info.name or step.product
				Notify.send(player, { title = def.title, body = "You'll need a " .. string.lower(name) .. " to hand over.", app = "opps" })
			end
		end
	elseif step.type == "stay" then
		if near(step.location, Settings.StayGraceStuds) then
			active.progress.t = (active.progress.t or 0) + CHECK
			if active.progress.t >= step.seconds then
				advance(player, data, def, active.id)
			elseif math.floor(active.progress.t) % 10 == 0 then
				push(player, data)
			end
		end
	elseif step.type == "check" then
		local fn = CHECKS[step.check]
		if fn and fn(data) then
			advance(player, data, def, active.id)
		end
	elseif step.type == "route" then
		local i = active.progress.i or 1
		if near(step.locations[i]) then
			i += 1
			active.progress.i = i
			if i > #step.locations then
				advance(player, data, def, active.id)
			else
				push(player, data)
			end
		end
	end
end

local function available(data)
	local opps = section(data)
	local out = {}
	local now = os.time()
	for id, def in pairs(Catalog.list) do
		if not eligible(data, def, id) then
			continue
		end
		local done = opps.done[id]
		local wait = done and math.max(0, (def.cooldown or 0) - (now - done.last)) or 0
		table.insert(out, {
			id = id,
			title = def.title,
			kind = def.kind,
			giver = def.giver.name,
			blurb = def.blurb,
			rewards = rewardText(def),
			steps = #def.steps,
			waitSeconds = wait,
			active = opps.active and opps.active.id == id or false,
			times = done and done.n or 0,
			intro = def.intro or nil,
		})
	end
	table.sort(out, function(a, b)
		if (a.intro or false) ~= (b.intro or false) then
			return a.intro == true
		end
		return a.title < b.title
	end)
	return out
end

function Opportunities.start()
	Router.on("opps.get", function(player)
		local data = PlayerData.get(player)
		return { list = available(data), active = summary(data), social = section(data).social }
	end)

	Router.on("opps.accept", function(player, args)
		local id = args.id
		if type(id) ~= "string" or #id > 64 then
			return nil, "Bad request"
		end
		local def = Catalog.list[id]
		if not def then
			return nil, "That's no longer available"
		end
		local data = PlayerData.get(player)
		if not eligible(data, def, id) then
			return nil, "That's not on offer for you"
		end
		local opps = section(data)
		if opps.active then
			return nil, "Finish or drop what you're doing first"
		end
		local done = opps.done[id]
		if done and os.time() - done.last < (def.cooldown or 0) then
			return nil, "Not right now: try again a bit later"
		end
		opps.active = { id = id, step = 1, progress = {}, started = os.time() }
		Notify.send(player, { title = def.title, body = def.steps[1].text, app = "opps" })
		push(player, data)
		return { active = summary(data) }
	end)

	Router.on("opps.abandon", function(player)
		local data = PlayerData.get(player)
		local opps = section(data)
		if not opps.active then
			return nil, "Nothing to drop"
		end
		opps.active = nil
		push(player, data)
		return {}
	end)

	-- Tell a returning player about the one they had going.
	PlayerData.onLoaded(function(player, data)
		task.delay(3, function()
			if player.Parent then
				push(player, data)
			end
		end)
	end)

	task.spawn(function()
		while true do
			task.wait(CHECK)
			for _, player in ipairs(Players:GetPlayers()) do
				local data = PlayerData.get(player)
				if data and data.opportunities and data.opportunities.active then
					local ok, err = pcall(check, player, data)
					if not ok then
						warn("[Opportunities] " .. tostring(err))
					end
				end
			end
		end
	end)
end

return Opportunities
