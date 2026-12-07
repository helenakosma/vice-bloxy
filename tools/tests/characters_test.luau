-- Tests for src/shared/Characters.lua (rules and the v1 -> v2 save migration).
-- Run from the repo root:  luau tools/tests/characters_test.luau
-- Pure Luau: no Roblox services are needed.
local Characters = require("../../src/shared/Characters")

local passed, failed = 0, 0
local function check(name, cond)
	if cond then
		passed += 1
	else
		failed += 1
		print("FAIL  " .. name)
	end
end

-- Names
check("plain name", Characters.cleanName("Sam") == "Sam")
check("trims and collapses spaces", Characters.cleanName("  Ana   Lima ") == "Ana Lima")
check("apostrophe and hyphen", Characters.cleanName("D'Arcy Smith-Lee") == "D'Arcy Smith-Lee")
check("too short", Characters.cleanName("A") == nil)
check("too long", Characters.cleanName(string.rep("a", 21)) == nil)
check("digits refused", Characters.cleanName("Sam123") == nil)
check("must start with a letter", Characters.cleanName("-Sam") == nil)
check("repeated letters refused", Characters.cleanName("Saaaam") == nil)
check("non-string refused", Characters.cleanName(42) == nil)

-- Creating, slots, cooldowns
local now = 1000000
local record = Characters.newRecord(now)
check("new record has no characters", Characters.count(record) == 0)
check("can create first", Characters.canCreate(record, now) == true)
local function body(name)
	return { character = { name = name }, money = { balance = 0 } }
end
local a = Characters.add(record, body("Ana"), now)
local b = Characters.add(record, body("Ben"), now)
local c = Characters.add(record, body("Cy"), now)
check("ids are stable and distinct", a == "c1" and b == "c2" and c == "c3")
check("three slots full", Characters.canCreate(record, now) == false)
check("created count", record.account.created_n == 3)

-- Switching
record.active = a
check("can't switch to self", Characters.canSwitch(record, a, now) == false)
check("can't switch to unknown", Characters.canSwitch(record, "c9", now) == false)
check("first pick has no cooldown", Characters.canSwitch(record, b, now, true) == true)
record.account.lastSwitch = now
check("cooldown blocks switch", Characters.canSwitch(record, b, now + 10) == false)
check("cooldown ends", Characters.canSwitch(record, b, now + Characters.SwitchCooldownSeconds + 1) == true)
table.insert(record.account.restrictions, { kind = "switch", untilT = now + 500, reason = "test" })
check("account restriction blocks switch for every character", Characters.canSwitch(record, b, now + 400, true) == false)
check("restriction expires", Characters.canSwitch(record, b, now + 600, true) == true)

-- Deleting
check("can't delete the active one", Characters.canDelete(record, a, "Ana") == false)
check("needs the exact name", Characters.canDelete(record, b, "ben") == false)
check("delete ok with name", Characters.canDelete(record, b, "Ben") == true)
Characters.remove(record, b, now)
check("removed from order", table.find(record.order, b) == nil and record.characters[b] == nil)
check("kept in trash", record.trash[b] ~= nil)
check("logged", #record.account.deleted == 1 and record.account.deleted[1].name == "Ben")
check("slot free but wait after delete", Characters.canCreate(record, now + 60) == false)
check("can create after the wait", Characters.canCreate(record, now + Characters.CreateAfterDeleteSeconds + 1) == true)
local d = Characters.add(record, body("Dee"), now + 2000)
check("ids never reused after delete", d == "c4")
check("created count keeps counting", record.account.created_n == 4)
Characters.purgeTrash(record, now + Characters.KeepDeletedSeconds + 1)
check("trash purged after the keep period", record.trash[b] == nil)

-- History
local char = { character = { name = "Ana" } }
Characters.addHistory(char, "arrived", "Arrived", now)
for i = 1, Characters.HistoryMax + 10 do
	Characters.addHistory(char, "x", "event " .. i, now + i)
end
check("history capped", #char.history == Characters.HistoryMax)
check("arrival kept first", char.history[1].k == "arrived")
check("history private by default", char.history[2].pub == false)
check("hasHistory", Characters.hasHistory(char, "arrived") and not Characters.hasHistory(char, "job"))

-- Migration from a v1 profile
local v1 = {
	version = 1,
	_name = "builderman",
	__lock = { id = "server", t = now },
	identity = { joined = 900000, bio = "hi", privacy = { profile = "public" } },
	money = { balance = 1234, ledger = { { id = "tx1", a = 5 } }, seen = { "tx1" } },
	employment = { current = { title = "Barista" }, history = {}, applications = {}, experience = { food = 3 }, skills = {}, totalShifts = 3 },
	housing = { lease = nil, owned = {}, layouts = {} },
	achievements = { welcome = 900001 },
}
local migrated = Characters.fromV1(v1, now, "Builder Man")
local first = migrated.characters[migrated.active]
check("migrated version", migrated.version == 2)
check("one character, active", #migrated.order == 1 and migrated.active == "c1")
check("balance kept", first.money.balance == 1234)
check("ledger and seen ids kept", first.money.ledger[1].id == "tx1" and first.money.seen[1] == "tx1")
check("job kept", first.employment.current.title == "Barista")
check("experience kept", first.employment.experience.food == 3)
check("named from display name", first.character.name == "Builder Man")
check("marked migrated", first.character.migrated == now)
check("lock not copied into character", first.__lock == nil and first.version == nil)
check("account created = joined", migrated.account.created == 900000)
check("v1 claim recorded", migrated.account.claims.v1 == now)
check("v1 not modified", v1.money.balance == 1234 and v1.character == nil)
v1.money.balance = 1
check("deep copy (v1 changes don't leak)", first.money.balance == 1234)
local bad = Characters.fromV1({ identity = {} }, now, "???")
check("unusable display name falls back", bad.characters.c1.character.name == "Resident")

-- And back again
local back = Characters.toV1(migrated)
check("toV1 version", back.version == 1)
check("toV1 drops character fields", back.character == nil and back.history == nil)
check("toV1 keeps balance", back.money.balance == 1234)
check("toV1 keeps name", back._name == "builderman")

print(string.format("%d passed, %d failed", passed, failed))
if failed > 0 then
	error("characters_test failed")
end
