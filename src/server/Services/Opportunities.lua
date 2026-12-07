-- Opportunities: favours, social invitations and pet walks (Catalog/
-- Opportunities). Server-authoritative: the client can only ask to see,
-- accept or drop one; every step is checked here against the player's real
-- position (via the location registry) and inventory, and rewards go through
-- Economy with a transaction id per completion, so nothing pays twice.
--
-- Profile (PlayerData):
--   opportunities = { active = { id, step, progress = {}, started } | nil,
--                     done = { [id] = { n, last } }, social = <points>,
--                     offers = { [id] = { t, expires } },
--                     declined = { [id] = <time> } }
--   relationships = { [giverId] = <points> }
--
-- One bounded loop (every CHECK seconds) looks only at players with an active
-- opportunity. Router: "opps.get", "opps.accept" { id }, "opps.abandon",
-- "opps.decline" { id }.
--
-- Offers: templates marked `offer` are never listed for anyone to pick. A
-- Clock job (every OFFER_TICK s) visits only characters whose next offer is
-- due, and the giver asks them directly through the phone: when your
-- relationship with the giver is high enough and the in-game hour suits.
-- An offer lasts Offers.LifeSeconds; "Not now" quiets that one for a while,
-- with no penalty. Not while you're on a shift.
-- Push to the client: { type = "opp", active = <summary or nil> } (the phone
-- app and the on-screen marker use it).
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local ServerStorage = game:GetService("ServerStorage")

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
local Clock = require(script.Parent.Clock)
local NeedGains = require(ReplicatedStorage.Shared.Needs).Gains

local Opportunities = {}

local CHECK = 1
local OFFER_TICK = 15
local OfferSettings = Settings.Offers
local nextOffer = {} -- [player] = os.clock() when the next offer may come

local function section(data)
	data.opportunities = data.opportunities or { done = {}, social = 0 }
	data.opportunities.done = data.opportunities.done or {}
	data.opportunities.social = data.opportunities.social or 0
	data.opportunities.offers = data.opportunities.offers or {}
	data.opportunities.declined = data.opportunities.declined or {}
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

local function waitLeft(opps, def, id, now)
	local done = opps.done[id]
	return done and math.max(0, (def.cooldown or 0) - (now - done.last)) or 0
end

-- Could the giver ask this character for this one right now?
local function offerable(data, def, id, now)
	if not def.offer or not eligible(data, def, id) then
		return false
	end
	local opps = section(data)
	if opps.offers[id] or (opps.active and opps.active.id == id) then
		return false
	end
	if waitLeft(opps, def, id, now) > 0 then
		return false
	end
	local declined = opps.declined[id]
	if declined and now - declined < OfferSettings.DeclineQuietSeconds then
		return false
	end
	if (data.relationships[def.giver.id] or 0) < (def.minRelationship or 0) then
		return false
	end
	if def.hours and not Clock.between(def.hours[1], def.hours[2]) then
		return false
	end
	return true
end

-- Drops offers that ran out (or whose template is gone) and old "not now"s.
local function tidyOffers(data, now)
	local opps = section(data)
	local n = 0
	for id, o in pairs(opps.offers) do
		if now >= o.expires or not Catalog.list[id] then
			opps.offers[id] = nil
		else
			n += 1
		end
	end
	for id, t in pairs(opps.declined) do
		if now - t >= OfferSettings.DeclineQuietSeconds then
			opps.declined[id] = nil
		end
	end
	return n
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
		if def.offer or not eligible(data, def, id) then
			continue
		end
		local done = opps.done[id]
		local wait = waitLeft(opps, def, id, now)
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

-- What people have asked you (soonest to expire first).
local function offersView(data)
	local now = os.time()
	tidyOffers(data, now)
	local out = {}
	for id, o in pairs(section(data).offers) do
		local def = Catalog.list[id]
		table.insert(out, {
			id = id,
			title = def.title,
			kind = def.kind,
			giver = def.giver.name,
			blurb = def.blurb,
			rewards = rewardText(def),
			steps = #def.steps,
			expiresIn = o.expires - now,
		})
	end
	table.sort(out, function(a, b)
		return a.expiresIn < b.expiresIn
	end)
	return out
end

-- Picks one offer for this character if one fits; returns its id.
local function makeOffer(player, data)
	local now = os.time()
	if tidyOffers(data, now) >= OfferSettings.Max then
		return nil
	end
	local choices = {}
	for id, def in pairs(Catalog.list) do
		if offerable(data, def, id, now) then
			table.insert(choices, id)
		end
	end
	if #choices == 0 then
		return nil
	end
	table.sort(choices) -- pairs order isn't stable; keep the pick reproducible
	local id = choices[math.random(#choices)]
	local def = Catalog.list[id]
	section(data).offers[id] = { t = now, expires = now + OfferSettings.LifeSeconds }
	Notify.send(player, {
		title = def.giver.name .. " is asking",
		body = def.title .. ". Open Activities to say yes or not now.",
		app = "opps",
		category = "opps",
	})
	Remotes.Push:FireClient(player, { type = "opp", active = summary(data) })
	return id
end

local Work -- required lazily (it needs the world's workplaces)
local function onShift(player)
	if Work == nil then
		local ok, mod = pcall(require, script.Parent.Work)
		Work = ok and mod or false
	end
	return Work and Work.onShift(player) or false
end

-- The Clock job: only characters whose next offer is due.
local function offerTick()
	local now = os.clock()
	for player, due in pairs(nextOffer) do
		if now < due then
			continue
		end
		if not player.Parent then
			nextOffer[player] = nil
			continue
		end
		local data = PlayerData.get(player)
		if not data then
			continue
		end
		local made = nil
		if not onShift(player) then
			made = makeOffer(player, data)
		end
		-- nothing fitted (hour, relationships, busy): look again in a minute
		nextOffer[player] = now + (made and OfferSettings.EverySeconds or 60)
	end
end

function Opportunities.start()
	Router.on("opps.get", function(player)
		local data = PlayerData.get(player)
		return {
			list = available(data),
			offers = offersView(data),
			active = summary(data),
			social = section(data).social,
		}
	end)

	Router.on("opps.decline", function(player, args)
		local id = args.id
		if type(id) ~= "string" or #id > 64 then
			return nil, "Bad request"
		end
		local data = PlayerData.get(player)
		local opps = section(data)
		if not opps.offers[id] then
			return nil, "That offer has gone"
		end
		opps.offers[id] = nil
		opps.declined[id] = os.time()
		return {}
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
		if def.offer then
			-- only when they asked you, and the offer hasn't run out
			tidyOffers(data, os.time())
			if not opps.offers[id] then
				return nil, "That offer has gone"
			end
			opps.offers[id] = nil
		elseif waitLeft(opps, def, id, os.time()) > 0 then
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

	-- Tell a returning player about the one they had going; offers start a
	-- little after a character starts playing.
	PlayerData.onLoaded(function(player, data)
		nextOffer[player] = os.clock() + OfferSettings.FirstAfterSeconds
		task.delay(3, function()
			if player.Parent then
				push(player, data)
			end
		end)
	end)

	PlayerData.onLeaving(function(player)
		nextOffer[player] = nil
	end)
	Players.PlayerRemoving:Connect(function(player)
		nextOffer[player] = nil
	end)
	Clock.every(OFFER_TICK, "offers", offerTick)

	-- Studio only, for testing: ServerStorage.OppsDebug:Invoke(player,
	-- { offer = true } or { relationship = { maya = 20 } }). Never on a live server.
	if RunService:IsStudio() then
		local debug = Instance.new("BindableFunction")
		debug.Name = "OppsDebug"
		debug.OnInvoke = function(player, opts)
			local data = PlayerData.get(player)
			if not data then
				return "no profile"
			end
			section(data)
			for giver, points in pairs(opts.relationship or {}) do
				data.relationships[giver] = points
			end
			if opts.offer then
				return makeOffer(player, data) or "nothing fits right now (hour, relationships, Max, cooldowns)"
			end
			return "ok"
		end
		debug.Parent = ServerStorage
	end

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
