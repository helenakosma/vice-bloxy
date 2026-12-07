-- Characters: making, choosing, switching and deleting an account's characters
-- (rules in Shared/Characters, backgrounds in Catalog/Backgrounds), and putting
-- the chosen one into the world.
--
--   * Joining: one character → straight in as them. None → the creation
--     screen. Several → the character screen, last played first.
--     (The client shows the screen while the player attribute ChooseCharacter
--     is true; client/CharacterSelect.)
--   * Nobody has an avatar in the world until a character is active and the
--     world is built (Players.CharacterAutoLoads stays off; this service loads
--     and respawns avatars). The avatar wears the character's look, and its
--     overhead name is the character's name.
--   * Making a character: a filtered name, a background (starting money paid
--     once as a "starter" transaction with id starter:<charId>, a rent-free
--     starter home, and the background's head start), then straight in.
--   * Switching: not during a shift or with an unpaid basket, and at most once
--     per SwitchCooldownSeconds. The old character is put away first (its
--     leaving hooks run: shifts paid, home copy removed), then the new one is
--     loaded. Account restrictions apply to every character.
--   * Nothing moves between characters: no money, items, homes or jobs.
--
-- Router (account level, usable before a character is active):
--   "chars.list", "chars.create" { name, background, look },
--   "chars.select" { id }, "chars.delete" { id, confirm }
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TextService = game:GetService("TextService")

local Rules = require(ReplicatedStorage.Shared.Characters)
local Backgrounds = require(ReplicatedStorage.Shared.Catalog.Backgrounds)
local Homes = require(ReplicatedStorage.Shared.Catalog.Homes)
local OppCatalog = require(ReplicatedStorage.Shared.Catalog.Opportunities)
local EconomySettings = require(ReplicatedStorage.Shared.Economy)
local PlayerData = require(script.Parent.PlayerData)
local Economy = require(script.Parent.Economy)
local Router = require(script.Parent.Router)
local Notify = require(script.Parent.Notify)
local Housing = require(script.Parent.Housing)
local Remotes = require(script.Parent.Parent.Remotes)

local Characters = {}

local worldReady = false
local baseLook = {} -- player -> HumanoidDescription of their Roblox avatar
local busyRequest = {} -- player -> true while a create/select is in progress

---------------------------------------------------------------------------
-- Views
---------------------------------------------------------------------------
local function summary(record, id)
	local data = record.characters[id]
	local c = data.character
	local bg = Backgrounds.list[c.background]
	local job = data.employment.current
	local lease = data.housing.lease
	return {
		id = id,
		name = c.name,
		background = c.background,
		backgroundName = bg and bg.name or "Resident",
		icon = bg and bg.icon or "🙂",
		look = c.look and c.look.outfit or "own",
		created = c.created,
		lastPlayed = c.lastPlayed,
		balance = data.money.balance,
		job = job and job.title or nil,
		home = lease and lease.name or nil,
	}
end

local function listView(player)
	local record = PlayerData.record(player)
	local now = os.time()
	local list = {}
	for _, id in ipairs(record.order) do
		table.insert(list, summary(record, id))
	end
	-- last played first
	table.sort(list, function(a, b)
		return (a.lastPlayed or 0) > (b.lastPlayed or 0)
	end)
	local canCreate, why, wait = Rules.canCreate(record, now)
	local switchWait = math.max(0, (record.account.lastSwitch or 0) + Rules.SwitchCooldownSeconds - now)
	return {
		characters = list,
		active = PlayerData.get(player) and record.active or nil,
		slots = record.account.slots,
		canCreate = canCreate,
		createWhy = why,
		createWait = wait,
		switchWait = PlayerData.get(player) and switchWait or 0,
		funds = EconomySettings.Characters.StartingFunds, -- TEMPORARY TEST VALUES, shown on the backgrounds
		savingOff = PlayerData.isGuest(player),
	}
end

---------------------------------------------------------------------------
-- Appearance and spawning
---------------------------------------------------------------------------
local function describe(player, data)
	local look = Rules.LookById[data.character.look and data.character.look.outfit or "own"]
	if baseLook[player] == nil then
		local ok, desc = false, nil
		if player.UserId > 0 then -- Studio's test players have no avatar to fetch
			ok, desc = pcall(function()
				return Players:GetHumanoidDescriptionFromUserId(player.UserId)
			end)
		end
		baseLook[player] = ok and desc or false
	end
	local base = baseLook[player]
	if not base then
		return nil
	end
	local desc = base:Clone()
	if look and look.top then
		-- Plain clothes in the look's colours: classic clothing off, layered
		-- clothing off (it would cover them), the avatar's head, hair and
		-- accessories kept.
		desc.Shirt, desc.Pants, desc.GraphicTShirt = 0, 0, 0
		desc.TorsoColor = look.top
		desc.LeftLegColor, desc.RightLegColor = look.bottom, look.bottom
		pcall(function()
			local keep = {}
			for _, a in ipairs(desc:GetAccessories(true)) do
				if not a.IsLayered then
					table.insert(keep, a)
				end
			end
			desc:SetAccessories(keep, true)
		end)
	end
	return desc
end

local function spawn(player)
	local data = PlayerData.get(player)
	if not worldReady or not data or not player.Parent then
		return
	end
	local desc = describe(player, data)
	if not (player.Parent and PlayerData.get(player) == data) then
		return
	end
	local ok, err = pcall(function()
		if desc then
			player:LoadCharacterWithHumanoidDescription(desc)
		else
			player:LoadCharacter()
		end
	end)
	if not ok then
		warn("[Characters] couldn't load " .. player.Name .. "'s avatar: " .. tostring(err))
		pcall(function()
			player:LoadCharacter()
		end)
	end
end

local function onAvatar(player, avatar)
	local data = PlayerData.get(player)
	local humanoid = avatar:WaitForChild("Humanoid", 10)
	if not humanoid then
		return
	end
	if data and data.character.name ~= "" then
		humanoid.DisplayName = data.character.name
	end
	humanoid.Died:Connect(function()
		task.delay(Players.RespawnTime, function()
			if player.Parent and player.Character == avatar then
				spawn(player)
			end
		end)
	end)
end

---------------------------------------------------------------------------
-- Rules that need other services
---------------------------------------------------------------------------
-- Is the active character in the middle of something that can't be put away?
local function busyReason(player)
	local Services = script.Parent
	local okW, Work = pcall(require, Services.Work)
	if okW and Work.onShift and Work.onShift(player) then
		return "Clock out of your shift first"
	end
	local okS, Shopping = pcall(require, Services.Shopping)
	if okS and Shopping.hasBasket and Shopping.hasBasket(player) then
		return "Pay for or put back your basket first"
	end
	return nil
end

local function filterName(player, name)
	local ok, result = pcall(function()
		local filtered = TextService:FilterStringAsync(name, player.UserId, Enum.TextFilterContext.PublicChat)
		return filtered:GetNonChatStringForBroadcastAsync()
	end)
	if not ok then
		return nil, "Couldn't check that name right now, try again"
	end
	if result ~= name then
		return nil, "That name isn't allowed, try another"
	end
	return name
end

local function applyBackground(data, bgId, now)
	local bg = Backgrounds.list[bgId]
	data.character.background = bgId
	Housing.assignStarter(data, bg.home)
	if bg.degree then
		table.insert(data.education.degrees, { name = bg.degree.name, school = bg.degree.school, t = now, from = "background" })
	end
	if bg.enrolment then
		data.education.enrolment = { school = bg.enrolment.school, program = bg.enrolment.program, since = now }
	end
	for industry, shifts in pairs(bg.experience or {}) do
		data.employment.experience[industry] = (data.employment.experience[industry] or 0) + shifts
		data.employment.totalShifts += shifts
	end
	for giver, points in pairs(bg.contacts or {}) do
		data.relationships[giver] = (data.relationships[giver] or 0) + points
	end
	Rules.addHistory(data, "arrived", "Arrived in Toronto: " .. bg.name:lower(), now)
end

-- Show the phone what changed (it reloads its theme, balance and badges).
local function tellPhone(player)
	Remotes.Push:FireClient(player, { type = "character" })
end

-- Starting money, once per character (transaction id starter:<charId>, so it
-- can never pay twice). Runs whenever a character becomes active, so one that
-- missed it (a crash, or the 2026-12-06 switching bug) gets it on next load.
-- Characters copied from v1 saves kept their own balance and get none.
local function grantStarter(player, data)
	local record = PlayerData.record(player)
	local id = data.character.id
	local key = "starter:" .. tostring(id)
	if not record or not id or data.character.migrated or record.account.claims[key] then
		return
	end
	local funds = EconomySettings.Characters.StartingFunds[data.character.background] or 0
	if funds > 0 then
		local ok = Economy.pay(player, funds, "starter", "Moving-in money", key)
		if not ok then
			return
		end
	end
	record.account.claims[key] = os.time()
end

-- Make `id` active, put the avatar in the world.
local function activate(player, id, initial)
	local record = PlayerData.record(player)
	if not initial then
		record.account.lastSwitch = os.time()
	end
	local data = PlayerData.activate(player, id)
	player:SetAttribute("ChooseCharacter", false)
	task.spawn(spawn, player)
	tellPhone(player)
	return data
end


local function welcome(player, data)
	local bg = Backgrounds.list[data.character.background]
	local home = data.housing.lease and Homes.list[data.housing.lease.home]
	local intro = bg and bg.intro and OppCatalog.list[bg.intro]
	local body = "Press P for your phone."
	if home then
		body ..= " Your " .. (home.kind == "starter" and "place" or "home") .. " is ready: " .. home.name .. "."
	end
	if intro then
		body ..= " Activities has a first thing to try: " .. intro.title .. "."
	end
	Notify.send(player, { title = "Welcome to Toronto, " .. data.character.name, body = body, app = intro and "opps" or "home" })
end

---------------------------------------------------------------------------
-- Start
---------------------------------------------------------------------------
-- Called by Main once the world is built and the spawn is at the arrival place.
function Characters.worldIsReady()
	worldReady = true
	for _, player in ipairs(Players:GetPlayers()) do
		if PlayerData.get(player) and not player.Character then
			task.spawn(spawn, player)
		end
	end
end

function Characters.start()
	-- Everyone has a home: characters from before homes existed (v1 saves) get
	-- their background's starter home the first time they're played.
	PlayerData.onLoaded(function(player, data)
		grantStarter(player, data)
		if not data.housing.lease then
			local bg = Backgrounds.list[data.character.background] or Backgrounds.list.fresh_start
			Housing.assignStarter(data, bg.home)
		end
	end)
	PlayerData.onAccountLoaded(function(player, record)
		player.CharacterAdded:Connect(function(avatar)
			onAvatar(player, avatar)
		end)
		if #record.order == 1 then
			activate(player, record.order[1], true)
		else
			player:SetAttribute("ChooseCharacter", true)
		end
	end)
	Players.PlayerRemoving:Connect(function(player)
		baseLook[player], busyRequest[player] = nil, nil
	end)

	Router.onAccount("chars.list", function(player)
		return listView(player)
	end)

	Router.onAccount("chars.create", function(player, args)
		local record = PlayerData.record(player)
		local now = os.time()
		if busyRequest[player] then
			return nil, "One moment…"
		end
		local ok, why = Rules.canCreate(record, now)
		if not ok then
			return nil, why
		end
		local name, nameWhy = Rules.cleanName(args.name)
		if not name then
			return nil, nameWhy
		end
		if type(args.background) ~= "string" or not Backgrounds.list[args.background] then
			return nil, "Choose a background"
		end
		local look = type(args.look) == "string" and Rules.LookById[args.look] and args.look or "own"
		-- Making a character while playing another is a switch: same rules.
		local function switchBlocked()
			if not PlayerData.get(player) then
				return nil
			end
			local wait = (record.account.lastSwitch or 0) + Rules.SwitchCooldownSeconds - os.time()
			if wait > 0 then
				return "You can switch again in " .. math.ceil(wait) .. " s"
			end
			if Rules.restriction(record.account, "switch", os.time()) then
				return "Switching is paused on this account right now"
			end
			return busyReason(player)
		end
		local blocked = switchBlocked()
		if blocked then
			return nil, blocked
		end
		busyRequest[player] = true
		local filtered, filterWhy = filterName(player, name)
		busyRequest[player] = nil
		if not filtered then
			return nil, filterWhy
		end
		if not player.Parent then
			return nil, "Left"
		end
		-- the filter yields: check everything again
		ok, why = Rules.canCreate(record, os.time())
		if not ok then
			return nil, why
		end
		blocked = switchBlocked()
		if blocked then
			return nil, blocked
		end

		local body = PlayerData.newCharacter()
		body.character.name = filtered
		body.character.look = { outfit = look }
		body.character.created = now
		body.achievements.welcome = now -- the welcome below replaces the phone's generic one
		applyBackground(body, args.background, now)
		local id = Rules.add(record, body, now)
		local initial = PlayerData.get(player) == nil
		local data = activate(player, id, initial)
		grantStarter(player, data)
		task.spawn(PlayerData.saveNow, player)
		task.delay(3, function()
			if player.Parent and PlayerData.get(player) == data then
				welcome(player, data)
			end
		end)
		return { id = id }
	end)

	Router.onAccount("chars.select", function(player, args)
		local record = PlayerData.record(player)
		if busyRequest[player] then
			return nil, "One moment…"
		end
		local initial = PlayerData.get(player) == nil
		local ok, why = Rules.canSwitch(record, args.id, os.time(), initial)
		if not ok then
			return nil, why
		end
		if not initial then
			local busy = busyReason(player)
			if busy then
				return nil, busy
			end
		end
		activate(player, args.id, initial)
		return { id = args.id }
	end)

	Router.onAccount("chars.delete", function(player, args)
		local record = PlayerData.record(player)
		local ok, why = Rules.canDelete(record, args.id, args.confirm)
		if not ok then
			return nil, why
		end
		Rules.remove(record, args.id, os.time())
		task.spawn(PlayerData.saveNow, player)
		if #record.order == 0 then
			player:SetAttribute("ChooseCharacter", true)
		end
		return listView(player)
	end)
end

return Characters
