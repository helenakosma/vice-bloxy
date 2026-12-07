-- Saves and loads each account and its characters (DataStore "Profiles_v2",
-- key = UserId; Shared/Characters describes the record).
--
--   * Session lock: the record is marked with this server's id while the player
--     is here, so two servers can never overwrite each other's copy. A lock that
--     hasn't been refreshed for SessionLockSeconds is treated as abandoned. The
--     whole account, every character included, is one record under one lock, so
--     switching characters never needs a multi-key transaction.
--   * Saves every SaveEverySeconds, when the player leaves, after a character is
--     made or switched, and when the server shuts down (BindToClose), with
--     retries on failure.
--   * Versioned: missing fields are filled from the templates. A player whose
--     only save is the old single profile ("Profiles_v1") has it copied forward
--     as their first character the first time they join (Characters.fromV1).
--     The v1 save isn't changed apart from a `migratedV2` mark and its lock
--     being released, so the copy can be undone (Characters.toV1).
--   * If DataStores aren't available (Studio without API access), the player
--     plays with a fresh, unsaved account and is told saving is off.
--
-- Characters: an account can have several characters but plays one at a time.
-- Every service sees the active character as "the player's data":
--   PlayerData.get(player)            the active character's data, or nil (still
--                                     loading, choosing, or switching)
--   PlayerData.onLoaded(fn(player, data))   a character became active (join or
--                                     switch); also for anyone already active
--   PlayerData.onLeaving(fn(player, data))  the active character is about to be
--                                     put away (leaving, or switching): end
--                                     shifts and the like here
-- Account level (Services/Characters):
--   PlayerData.account(player), PlayerData.record(player),
--   PlayerData.onAccountLoaded(fn(player, record)), PlayerData.newCharacter(player),
--   PlayerData.activate(player, id), PlayerData.saveNow(player), PlayerData.isGuest(player)
local DataStoreService = game:GetService("DataStoreService")
local HttpService = game:GetService("HttpService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local IS_STUDIO = RunService:IsStudio()

local Economy = require(ReplicatedStorage.Shared.Economy)
local NeedsConfig = require(ReplicatedStorage.Shared.Needs)
local Characters = require(ReplicatedStorage.Shared.Characters)

local PlayerData = {}

local SESSION = HttpService:GenerateGUID(false)
local SIZE_WARN = 3000000 -- bytes; a DataStore value can be 4 MB

local storeV1, storeV2 = nil, nil
do
	local ok, err = pcall(function()
		storeV1 = DataStoreService:GetDataStore("Profiles_v1")
		storeV2 = DataStoreService:GetDataStore("Profiles_v2")
	end)
	if not ok then
		storeV1, storeV2 = nil, nil
		warn("[PlayerData] DataStores unavailable, profiles won't save: " .. tostring(err))
	end
end

-- Everything a new character starts with. Later milestones add their sections here.
local function template()
	return {
		character = { name = "", background = nil, look = { outfit = "own" }, created = os.time() },
		history = {},
		identity = {
			joined = os.time(),
			bio = "",
			privacy = { profile = "public", job = true, home = true, education = true },
		},
		money = { balance = Economy.StartingBalance, ledger = {}, seen = {} },
		transit = { card = false, balance = 0 },
		phone = { wallpaper = 1, theme = "dark", notify = { bank = true, jobs = true, system = true, opps = true } },
		inbox = {},
		employment = { history = {}, applications = {}, saved = {}, experience = {}, skills = {}, totalShifts = 0 },
		education = { applications = {}, enrolment = nil, degrees = {} },
		housing = { lease = nil, owned = {}, layouts = {}, furniture = {}, orders = 0 },
		inventory = { furniture = {}, items = {} },
		social = { connections = {}, requestsIn = {}, requestsOut = {}, referrals = { given = {}, received = {} } },
		-- favours, social invitations, pet walks (Services/Opportunities)
		opportunities = { done = {}, social = 0 },
		relationships = {}, -- giver id -> points
		-- personal needs, 0-100 (Services/Needs)
		needs = { v = (function()
			local v = {}
			for _, k in ipairs(NeedsConfig.order) do
				v[k] = NeedsConfig.Start
			end
			return v
		end)(), low = {} },
		achievements = {},
		stats = { playSeconds = 0 },
	}
end

-- Fills in anything the saved data is missing (new fields from later versions).
local function reconcile(data, base)
	for k, v in pairs(base) do
		if data[k] == nil then
			data[k] = v
		elseif type(v) == "table" and type(data[k]) == "table" and next(v) ~= nil and #v == 0 then
			reconcile(data[k], v)
		end
	end
	return data
end

-- Brings a loaded record up to date: fields, versions, the trash.
local function tidy(record, player)
	record.version = Characters.VERSION
	record._name = player.Name
	reconcile(record, Characters.newRecord(os.time()))
	reconcile(record.account, Characters.newAccount(os.time()))
	for id, char in pairs(record.characters) do
		reconcile(char, template())
		if not table.find(record.order, id) then
			table.insert(record.order, id)
		end
	end
	for i = #record.order, 1, -1 do
		if not record.characters[record.order[i]] then
			table.remove(record.order, i)
		end
	end
	if record.active and not record.characters[record.active] then
		record.active = nil
	end
	Characters.purgeTrash(record, os.time())
	return record
end

local profiles = {} -- player -> { record, guest, ready, activeAt }
local loadedEvent = Instance.new("BindableEvent")
local listeners = {}
local accountListeners = {}
local leavingHooks = {} -- run before a character is put away (e.g. pay out a shift in progress)

local function key(player)
	return "u" .. player.UserId
end

local function lockedByOther(old)
	local lock = old and old.__lock
	-- A lock left by an earlier Studio test (stopping Play often skips the
	-- final save) is taken over in Studio; live servers' locks never are.
	local staleStudio = IS_STUDIO and lock and lock.studio
	return lock ~= nil and lock.id ~= SESSION and not staleStudio and os.time() - (lock.t or 0) < Economy.SessionLockSeconds
end

local function myLock()
	return { id = SESSION, t = os.time(), studio = IS_STUDIO or nil }
end

-- One load attempt of the v2 record. Returns record, or nil plus "absent",
-- "locked" or an error message.
local function tryLoad(player)
	local status = nil
	local ok, result = pcall(function()
		return storeV2:UpdateAsync(key(player), function(old)
			if old == nil then
				status = "absent"
				return nil
			end
			if lockedByOther(old) then
				status = "locked"
				return nil -- leave it alone; the other server still has it
			end
			old.__lock = myLock()
			return old
		end)
	end)
	if not ok then
		return nil, tostring(result)
	end
	if status then
		return nil, status
	end
	return result, nil
end

-- First join since characters: copy the v1 profile forward (or start a new
-- account), then write it as the v2 record. Returns record, or nil and why.
local function createFromV1(player)
	local v1, status = nil, nil
	local ok, err = pcall(function()
		storeV1:UpdateAsync(key(player), function(old)
			if old == nil then
				return nil -- a brand-new player
			end
			if lockedByOther(old) then
				status = "locked"
				return nil
			end
			v1 = old
			old.__lock = myLock() -- hold it while copying, so nothing changes under us
			return old
		end)
	end)
	if not ok then
		return nil, tostring(err)
	end
	if status then
		return nil, status
	end
	local now = os.time()
	local record = v1 and Characters.fromV1(v1, now, player.DisplayName) or Characters.newRecord(now)
	record._name = player.Name
	local raced = false
	ok, err = pcall(function()
		storeV2:UpdateAsync(key(player), function(old)
			if old ~= nil then
				raced = true -- another server made it first: load that one instead
				return nil
			end
			record.__lock = myLock()
			return record
		end)
	end)
	if not ok then
		return nil, tostring(err)
	end
	if raced then
		return nil, "retry"
	end
	if v1 then
		print(string.format("[PlayerData] copied %s's v1 profile forward as their first character", player.Name))
		task.spawn(function()
			pcall(function()
				storeV1:UpdateAsync(key(player), function(old)
					if not old or (old.__lock and old.__lock.id ~= SESSION) then
						return nil
					end
					old.migratedV2 = now
					old.__lock = nil
					return old
				end)
			end)
		end)
	end
	return record, nil
end

local function load(player)
	if not storeV2 then
		return Characters.newRecord(os.time()), true
	end
	for attempt = 1, 6 do
		local record, err = tryLoad(player)
		if err == "absent" then
			record, err = createFromV1(player)
		end
		if record then
			return tidy(record, player), false
		end
		if err ~= "locked" and err ~= "retry" and (err:find("403") or err:find("API") or err:find("publish")) then
			warn("[PlayerData] " .. err)
			return Characters.newRecord(os.time()), true -- no access in this place: play unsaved
		end
		if not player.Parent then
			return nil, false
		end
		if err ~= "retry" then
			task.wait(err == "locked" and 6 or math.min(2 ^ attempt, 16))
		end
	end
	return nil, false
end

-- Writes the record. release = true drops the session lock (player left).
local function save(player, entry, release)
	if entry.guest or not storeV2 then
		return true
	end
	local record = entry.record
	local active = record.active and record.characters[record.active]
	if active then
		active.stats.lastSaved = os.time()
	end
	local okSize, json = pcall(HttpService.JSONEncode, HttpService, record)
	if okSize and #json > SIZE_WARN then
		warn(string.format("[PlayerData] %s's save is %d bytes (limit 4 MB)", player.Name, #json))
	end
	for attempt = 1, 4 do
		local lost = false
		local ok, err = pcall(function()
			storeV2:UpdateAsync(key(player), function(old)
				if old and old.__lock and old.__lock.id ~= SESSION then
					lost = true -- another server took over: never overwrite its copy
					return nil
				end
				record.__lock = (not release) and myLock() or nil
				return record
			end)
		end)
		if ok then
			if lost then
				warn("[PlayerData] lost the session lock for " .. player.Name .. "; not saving over it")
			end
			return not lost
		end
		warn(string.format("[PlayerData] save failed for %s (try %d): %s", player.Name, attempt, tostring(err)))
		task.wait(math.min(2 ^ attempt, 8))
	end
	return false
end

local function activeData(entry)
	if not entry or not entry.ready then
		return nil
	end
	local record = entry.record
	return record.active and record.characters[record.active]
end

-- Runs the leaving hooks for the active character and adds up its play time.
local function putAway(player, entry)
	local data = activeData(entry)
	if not data then
		return
	end
	for _, fn in ipairs(leavingHooks) do
		local ok, err = pcall(fn, player, data)
		if not ok then
			warn("[PlayerData] leaving hook failed: " .. tostring(err))
		end
	end
	data.stats.playSeconds += os.clock() - (entry.activeAt or os.clock())
	data.character.lastPlayed = os.time()
	entry.ready = false -- put away once only (leaving and shutdown can both get here)
end

local function onPlayerAdded(player)
	local record, guest = load(player)
	if not record then
		if player.Parent then
			player:Kick("Your profile is still being saved by another server. Please rejoin in a moment.")
		end
		return
	end
	local entry = { record = record, guest = guest, ready = false }
	if not player.Parent then
		-- Left while loading: hand the lock straight back.
		save(player, entry, true)
		return
	end
	profiles[player] = entry
	player:SetAttribute("ProfileLoaded", true)
	player:SetAttribute("SavingOff", guest)
	for _, fn in ipairs(accountListeners) do
		task.spawn(fn, player, record)
	end
end

local function onPlayerRemoving(player)
	local entry = profiles[player]
	if not entry then
		return
	end
	putAway(player, entry)
	save(player, entry, true)
	profiles[player] = nil
end

---------------------------------------------------------------------------
-- API
---------------------------------------------------------------------------
function PlayerData.get(player)
	return activeData(profiles[player])
end

function PlayerData.account(player)
	local entry = profiles[player]
	return entry and entry.record.account
end

function PlayerData.record(player)
	local entry = profiles[player]
	return entry and entry.record
end

function PlayerData.isGuest(player)
	local entry = profiles[player]
	return entry ~= nil and entry.guest
end

function PlayerData.waitFor(player, timeout)
	local deadline = os.clock() + (timeout or 30)
	while player.Parent and not PlayerData.get(player) and os.clock() < deadline do
		task.wait(0.2)
	end
	return PlayerData.get(player)
end

-- fn(player, data) runs each time a character becomes active (and for anyone
-- already playing when this is called).
function PlayerData.onLoaded(fn)
	table.insert(listeners, fn)
	for player, entry in pairs(profiles) do
		local data = activeData(entry)
		if data then
			task.spawn(fn, player, data)
		end
	end
end

-- fn(player, data) runs when the active character is put away (the player
-- leaves or switches), just before the save.
function PlayerData.onLeaving(fn)
	table.insert(leavingHooks, fn)
end

-- fn(player, record) runs once each player's account has loaded (before any
-- character is active).
function PlayerData.onAccountLoaded(fn)
	table.insert(accountListeners, fn)
	for player, entry in pairs(profiles) do
		task.spawn(fn, player, entry.record)
	end
end

-- A fresh character body (not yet added to the account).
function PlayerData.newCharacter()
	return template()
end

-- Makes character `id` the active one: the current one (if any) is put away
-- first. Rules (cooldowns, busy checks) are the caller's (Services/Characters).
function PlayerData.activate(player, id)
	local entry = profiles[player]
	if not entry or not entry.record.characters[id] then
		return nil
	end
	putAway(player, entry)
	entry.record.active = id
	local data = entry.record.characters[id]
	data.character.lastPlayed = os.time()
	entry.activeAt = os.clock()
	entry.ready = true
	player:SetAttribute("CharacterId", id)
	player:SetAttribute("CharacterName", data.character.name)
	for _, fn in ipairs(listeners) do
		task.spawn(fn, player, data)
	end
	loadedEvent:Fire(player)
	task.spawn(save, player, entry, false)
	return data
end

-- Puts the active character away without choosing another (back to the
-- character screen).
function PlayerData.deactivate(player)
	local entry = profiles[player]
	if not entry or not entry.ready then
		return
	end
	putAway(player, entry)
	player:SetAttribute("CharacterId", nil)
	player:SetAttribute("CharacterName", nil)
	task.spawn(save, player, entry, false)
end

function PlayerData.saveNow(player)
	local entry = profiles[player]
	if entry then
		return save(player, entry, false)
	end
	return false
end

function PlayerData.start()
	Players.PlayerAdded:Connect(onPlayerAdded)
	Players.PlayerRemoving:Connect(onPlayerRemoving)
	for _, player in ipairs(Players:GetPlayers()) do
		task.spawn(onPlayerAdded, player)
	end
	-- Autosave, spread out so every save doesn't hit at once.
	task.spawn(function()
		while true do
			task.wait(Economy.SaveEverySeconds)
			for player, entry in pairs(profiles) do
				if player.Parent then
					task.spawn(save, player, entry, false)
					task.wait(0.5)
				end
			end
		end
	end)
	-- Server shutting down: save everyone (in parallel) before it closes.
	game:BindToClose(function()
		if RunService:IsStudio() and not storeV2 then
			return
		end
		local pending = 0
		for player, entry in pairs(profiles) do
			pending += 1
			task.spawn(function()
				putAway(player, entry)
				save(player, entry, true)
				pending -= 1
			end)
		end
		local deadline = os.clock() + 25
		while pending > 0 and os.clock() < deadline do
			task.wait(0.1)
		end
	end)
end

return PlayerData
