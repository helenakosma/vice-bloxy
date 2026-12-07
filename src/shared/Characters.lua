-- Characters: the rules for an account's characters, shared by server and client.
-- Data and pure functions only (no Roblox services), so the rules and the save
-- migration can be tested outside Studio (tools/tests/characters_test.luau).
--
-- An account (one Roblox user) holds up to `slots` characters. Each character is
-- a whole life: identity, appearance, background, money, job, education, home,
-- inventory, needs, relationships, opportunities and personal history. The
-- account keeps what belongs to the person, not the character: slot count,
-- restrictions (moderation, later penalties), one-time claims, account
-- achievements and the deletion log.
--
-- Save record (DataStore "Profiles_v2", one key per user, one session lock):
--   { version = 2, account = {...}, characters = { [charId] = <character> },
--     order = { charId, ... }, active = charId?, nextId = n, trash = {...} }
-- A character is the v1 profile body plus `character` and `history`, so every
-- service that read a v1 profile reads the active character unchanged.
local Characters = {}

Characters.VERSION = 2

-- Free character slots per account. The account record keeps its own `slots`, so
-- this can rise later without touching saves. Never more than MaxSlots.
Characters.Slots = 3
Characters.MaxSlots = 6

-- Switching characters: at most once per this many seconds (not on join).
Characters.SwitchCooldownSeconds = 120
-- After deleting a character, wait this long before creating another. Starter
-- money is per character and characters can't give each other anything, so a
-- quick delete-and-recreate gains nothing; the wait just stops churn.
Characters.CreateAfterDeleteSeconds = 15 * 60
-- Deleted characters are kept this long (support can restore them), then purged.
Characters.KeepDeletedSeconds = 7 * 24 * 3600

Characters.NameMin = 2
Characters.NameMax = 20

-- Personal history entries kept per character (oldest dropped first, except the
-- first entry: how the character arrived).
Characters.HistoryMax = 60

-- Appearance presets. "own" is the player's Roblox avatar as it is; the others
-- dress it in plain clothes of these colours (torso = top, legs = trousers),
-- keeping the avatar's head, skin and hair. No asset ids needed.
local C = Color3 and Color3.fromRGB or function(r, g, b)
	return { r, g, b }
end
Characters.Looks = {
	{ id = "own", name = "My avatar" },
	{ id = "casual", name = "Casual", top = C(40, 60, 110), bottom = C(70, 100, 150) },
	{ id = "smart", name = "Smart", top = C(235, 235, 230), bottom = C(50, 52, 60) },
	{ id = "sporty", name = "Sporty", top = C(200, 40, 50), bottom = C(25, 25, 30) },
	{ id = "earthy", name = "Earthy", top = C(95, 110, 60), bottom = C(170, 150, 110) },
	{ id = "bright", name = "Bright", top = C(250, 200, 60), bottom = C(240, 240, 240) },
}
Characters.LookById = {}
for _, look in ipairs(Characters.Looks) do
	Characters.LookById[look.id] = look
end

---------------------------------------------------------------------------
-- Helpers
---------------------------------------------------------------------------
local function deepCopy(v)
	if type(v) ~= "table" then
		return v
	end
	local out = {}
	for k, x in pairs(v) do
		out[k] = deepCopy(x)
	end
	return out
end
Characters.deepCopy = deepCopy

-- A character name: letters, spaces, hyphens, apostrophes and full stops,
-- starting with a letter. Returns the tidied name, or nil and why. (The server
-- also runs it through Roblox's text filter before anyone sees it.)
function Characters.cleanName(text)
	if type(text) ~= "string" then
		return nil, "Type a name"
	end
	local name = text:gsub("^%s+", ""):gsub("%s+$", ""):gsub("%s+", " ")
	if #name < Characters.NameMin then
		return nil, "That name is too short"
	end
	if #name > Characters.NameMax then
		return nil, "Names can be up to " .. Characters.NameMax .. " letters"
	end
	if not name:match("^%a[%a '%-%.]*$") then
		return nil, "Use letters, spaces, hyphens and apostrophes only"
	end
	if name:find("(.)%1%1%1") then
		return nil, "That doesn't look like a name"
	end
	return name
end

---------------------------------------------------------------------------
-- Account
---------------------------------------------------------------------------
function Characters.newAccount(now)
	return {
		created = now,
		slots = Characters.Slots,
		restrictions = {}, -- { { kind, untilT, reason } } apply to every character
		claims = {}, -- one-time account rewards already given: { [key] = time }
		achievements = {}, -- account-wide achievements (later)
		created_n = 0, -- characters ever created on this account
		deleted = {}, -- { { id, name, t } } log
		lastSwitch = 0,
		lastDelete = 0,
	}
end

function Characters.newRecord(now)
	return {
		version = Characters.VERSION,
		account = Characters.newAccount(now),
		characters = {},
		order = {},
		active = nil,
		nextId = 1,
		trash = {},
	}
end

function Characters.count(record)
	return #record.order
end

-- Active restriction of a kind ("all", "switch", "create"), or nil.
function Characters.restriction(account, kind, now)
	for _, r in ipairs(account.restrictions or {}) do
		if (r.kind == kind or r.kind == "all") and (r.untilT == nil or r.untilT > now) then
			return r
		end
	end
	return nil
end

-- Can a new character be made now? ok, or false and why (and seconds to wait).
function Characters.canCreate(record, now)
	local account = record.account
	local slots = math.clamp(account.slots or Characters.Slots, 1, Characters.MaxSlots)
	if Characters.count(record) >= slots then
		return false, "All " .. slots .. " character slots are in use"
	end
	if Characters.restriction(account, "create", now) then
		return false, "New characters can't be made on this account right now"
	end
	local wait = (account.lastDelete or 0) + Characters.CreateAfterDeleteSeconds - now
	if wait > 0 and Characters.count(record) > 0 then
		return false, "You can make a new character in " .. math.ceil(wait / 60) .. " min", wait
	end
	return true
end

-- Can the account switch to character `id` now? (`initial` = the first pick
-- after joining, which has no cooldown.)
function Characters.canSwitch(record, id, now, initial)
	if type(id) ~= "string" or not record.characters[id] then
		return false, "That character doesn't exist"
	end
	if record.active == id then
		return false, "You're already playing as them"
	end
	if Characters.restriction(record.account, "switch", now) then
		return false, "Switching is paused on this account right now"
	end
	if not initial then
		local wait = (record.account.lastSwitch or 0) + Characters.SwitchCooldownSeconds - now
		if wait > 0 then
			return false, "You can switch again in " .. math.ceil(wait) .. " s", wait
		end
	end
	return true
end

function Characters.canDelete(record, id, confirmName)
	local char = type(id) == "string" and record.characters[id]
	if not char then
		return false, "That character doesn't exist"
	end
	if record.active == id then
		return false, "Switch to another character first"
	end
	if type(confirmName) ~= "string" or confirmName ~= char.character.name then
		return false, "Type the character's name exactly to confirm"
	end
	return true
end

-- Adds a character body to the record and returns its id.
function Characters.add(record, body, now)
	local id = "c" .. record.nextId
	record.nextId += 1
	body.character.id = id
	record.characters[id] = body
	table.insert(record.order, id)
	record.account.created_n = (record.account.created_n or 0) + 1
	return id
end

-- Moves a character to the trash (kept KeepDeletedSeconds) and logs it.
function Characters.remove(record, id, now)
	local char = record.characters[id]
	record.characters[id] = nil
	table.remove(record.order, table.find(record.order, id))
	record.trash = record.trash or {}
	record.trash[id] = { t = now, body = char }
	table.insert(record.account.deleted, { id = id, name = char.character.name, t = now })
	while #record.account.deleted > 20 do
		table.remove(record.account.deleted, 1)
	end
	record.account.lastDelete = now
end

function Characters.purgeTrash(record, now)
	for id, entry in pairs(record.trash or {}) do
		if now - (entry.t or 0) > Characters.KeepDeletedSeconds then
			record.trash[id] = nil
		end
	end
end

---------------------------------------------------------------------------
-- Personal history
---------------------------------------------------------------------------
-- kind: a short key ("arrived", "home", "job", "opportunity", ...). Entries are
-- private unless the player chooses to show them (`pub`).
function Characters.addHistory(char, kind, text, now)
	char.history = char.history or {}
	table.insert(char.history, { k = kind, text = text, t = now, pub = false })
	while #char.history > Characters.HistoryMax do
		table.remove(char.history, 2) -- keep the first (arrival)
	end
	return #char.history
end

function Characters.hasHistory(char, kind)
	for _, e in ipairs(char.history or {}) do
		if e.k == kind then
			return true
		end
	end
	return false
end

---------------------------------------------------------------------------
-- Migration from the v1 single profile (Profiles_v1). The v1 body becomes the
-- account's first character unchanged; the v1 save itself is never modified
-- (PlayerData only marks it as copied), so this is reversible: toV1 gives back
-- a v1 profile from any character.
---------------------------------------------------------------------------
local V1_ONLY = { __lock = true, version = true, _name = true }

function Characters.fromV1(v1, now, name)
	local record = Characters.newRecord(now)
	local body = {}
	for k, v in pairs(v1) do
		if not V1_ONLY[k] then
			body[k] = deepCopy(v)
		end
	end
	local joined = type(body.identity) == "table" and body.identity.joined or now
	body.character = {
		name = Characters.cleanName(name or "") or "Resident",
		background = "fresh_start",
		look = { outfit = "own" },
		created = joined,
		migrated = now, -- made from a save that predates characters
	}
	body.history = { { k = "arrived", text = "Arrived in Toronto", t = joined, pub = false } }
	Characters.add(record, body, now)
	record.active = record.order[1]
	record.account.created = joined
	record.account.claims.v1 = now
	record._name = v1._name
	return record
end

function Characters.toV1(record, id)
	local char = record.characters[id or record.active]
	if not char then
		return nil
	end
	local v1 = deepCopy(char)
	v1.character, v1.history = nil, nil
	v1.version = 1
	v1._name = record._name
	return v1
end

return Characters
