-- Tests for src/shared/HomeGrid.lua (furniture placement in homes).
-- Run from the repo root:  luau tools/tests/homegrid_test.luau
-- Pure Luau: the catalogs here are stand-ins (footprints only, and ids for
-- the decorating choices), since Catalog/Homes needs Roblox types.
local G = require("../../src/shared/HomeGrid")

local passed, failed = 0, 0
local function check(name, cond)
	if cond then
		passed += 1
	else
		failed += 1
		print("FAIL  " .. name)
	end
end

local room = G.Interiors.studio
local catalog = {
	sofa = { cells = { 3, 2 } },
	lamp = { cells = { 1, 1 } },
	shelf = { cells = { 2, 1 } },
	rug = { cells = { 3, 2 }, flat = true },
	runner = { cells = { 2, 1 }, flat = true },
}

-- Sizes and cells
local w, d = G.size(catalog.sofa, 0)
check("size facing the door", w == 3 and d == 2)
w, d = G.size(catalog.sofa, 1)
check("size turned sideways", w == 2 and d == 3)
check("size turned around", select(1, G.size(catalog.sofa, 2)) == 3)
check("cells covered", #G.cellsOf(catalog.sofa, 5, 1, 0) == 6)
check("cells covered turned", #G.cellsOf(catalog.shelf, 5, 1, 1) == 2)

-- Centre in studs (room is 28 x 22 studs, 2-stud cells)
local x, z = G.centre(room, catalog.lamp, 1, 1, 0)
check("first cell centre", x == -13 and z == -10)
x, z = G.centre(room, catalog.sofa, 6, 1, 0)
check("sofa centre", x == -1 and z == -9)
x, z = G.centre(room, catalog.lamp, room.cols, room.rows, 0)
check("last cell centre", x == 13 and z == 10)

-- Built-in fittings
local blocked = G.blocked(room)
check("bed corner blocked", blocked[G.key(1, 1)] == true)
check("shower blocked", blocked[G.key(14, 1)] == true)
check("kitchen blocked", blocked[G.key(14, 8)] == true)
check("door path blocked", blocked[G.key(7, 11)] == true)
check("under the window free", blocked[G.key(7, 1)] == nil)
check("middle free", blocked[G.key(7, 6)] == nil)
check("same table twice", G.blocked(room) == blocked)

-- Placing
local placed = {}
local ok, why = G.check(room, catalog, placed, { f = "sofa", x = 6, z = 1, r = 0 })
check("sofa under the window", ok)
table.insert(placed, { f = "sofa", x = 6, z = 1, r = 0 })
ok = G.check(room, catalog, placed, { f = "lamp", x = 7, z = 2, r = 0 })
check("overlap refused", not ok)
ok = G.check(room, catalog, placed, { f = "lamp", x = 9, z = 1, r = 0 })
check("next to it fine", ok)
ok = G.check(room, catalog, placed, { f = "lamp", x = 1, z = 1, r = 0 })
check("on the bed refused", not ok)
ok, why = G.check(room, catalog, placed, { f = "sofa", x = 13, z = 6, r = 0 })
check("off the edge refused", not ok and why == "It doesn't fit there")
ok = G.check(room, catalog, placed, { f = "sofa", x = 7, z = 9, r = 0 })
check("in the doorway refused", not ok)
ok = G.check(room, catalog, placed, { f = "ghost", x = 6, z = 6, r = 0 })
check("unknown item refused", not ok)

-- Bad input
check("fractional column", not G.check(room, catalog, placed, { f = "lamp", x = 6.5, z = 6, r = 0 }))
check("column 0", not G.check(room, catalog, placed, { f = "lamp", x = 0, z = 6, r = 0 }))
check("row too big", not G.check(room, catalog, placed, { f = "lamp", x = 6, z = 12, r = 0 }))
check("bad turn", not G.check(room, catalog, placed, { f = "lamp", x = 6, z = 6, r = 4 }))
check("string column", not G.check(room, catalog, placed, { f = "lamp", x = "6", z = 6, r = 0 }))
check("NaN", not G.check(room, catalog, placed, { f = "lamp", x = 0 / 0, z = 6, r = 0 }))
check("huge", not G.check(room, catalog, placed, { f = "lamp", x = math.huge, z = 6, r = 0 }))

-- Moving: the piece being moved doesn't block itself
ok = G.check(room, catalog, placed, { f = "sofa", x = 7, z = 1, r = 0 }, 1)
check("nudge sofa over by one", ok)
ok = G.check(room, catalog, placed, { f = "sofa", x = 6, z = 1, r = 1 }, 1)
check("turn sofa where it stands", ok)

-- Rugs go under things but not on each other
ok = G.check(room, catalog, placed, { f = "rug", x = 6, z = 1, r = 0 })
check("rug under the sofa", ok)
table.insert(placed, { f = "rug", x = 6, z = 1, r = 0 })
ok = G.check(room, catalog, placed, { f = "runner", x = 7, z = 2, r = 0 })
check("rug on a rug refused", not ok)
ok = G.check(room, catalog, placed, { f = "runner", x = 9, z = 4, r = 0 })
check("second rug elsewhere", ok)
table.insert(placed, { f = "runner", x = 9, z = 4, r = 0 })
ok = G.check(room, catalog, placed, { f = "lamp", x = 10, z = 4, r = 0 })
check("lamp on a rug", ok)
ok = G.check(room, catalog, placed, { f = "rug", x = 1, z = 1, r = 0 })
check("rug on the bed refused", not ok)

-- Counts
local counts = G.counts({ { f = "lamp" }, { f = "lamp" }, { f = "sofa" } })
check("counts", counts.lamp == 2 and counts.sofa == 1 and counts.rug == nil)

-- Decorating requests (HomeGrid.checkStyle) against a stand-in catalog
local choices = {
	wall = { white = {}, sage = {} },
	floor = { oak = {} },
	bedding = { navy = {}, sage = {} },
	lights = { warm = {}, fairy = {} },
	accent = { white = {}, oak = {} },
	posters = { lakeshore = {}, skyline = {} },
	slots = 3,
}
local res, err = G.checkStyle({ bedding = "sage" }, choices)
check("bedding accepted", res and res.bedding == "sage")
res = G.checkStyle({ wall = "white", floor = "oak", lights = "fairy", accent = "oak" }, choices)
check("several at once", res and res.wall == "white" and res.floor == "oak" and res.lights == "fairy" and res.accent == "oak")
res, err = G.checkStyle({ bedding = "plaid" }, choices)
check("unknown bedding refused", res == nil and err == "Unknown bedding")
check("unknown light refused", G.checkStyle({ lights = "disco" }, choices) == nil)
check("unknown accent refused", G.checkStyle({ accent = "gold" }, choices) == nil)
check("unknown wall refused", G.checkStyle({ wall = "plaid" }, choices) == nil)
check("non-string id refused", G.checkStyle({ bedding = 1 }, choices) == nil)
check("table id refused", G.checkStyle({ accent = {} }, choices) == nil)
check("long id refused", G.checkStyle({ bedding = string.rep("n", 33) }, choices) == nil)
check("a field of another list refused", G.checkStyle({ bedding = "lakeshore" }, choices) == nil)
res, err = G.checkStyle({}, choices)
check("empty request refused", res == nil and err == "Nothing to change")
check("non-table refused", G.checkStyle("bedding", choices) == nil)
check("one bad field spoils the request", G.checkStyle({ bedding = "navy", lights = "disco" }, choices) == nil)
res = G.checkStyle({ slot = 2, poster = "skyline" }, choices)
check("poster accepted", res and res.slot == 2 and res.poster == "skyline")
res = G.checkStyle({ slot = 3, poster = "" }, choices)
check("poster taken down", res and res.slot == 3 and res.poster == "")
check("poster without slot refused", G.checkStyle({ poster = "skyline" }, choices) == nil)
check("slot without poster refused", G.checkStyle({ slot = 1 }, choices) == nil)
check("slot 0 refused", G.checkStyle({ slot = 0, poster = "skyline" }, choices) == nil)
check("slot 4 refused", G.checkStyle({ slot = 4, poster = "skyline" }, choices) == nil)
check("fractional slot refused", G.checkStyle({ slot = 1.5, poster = "skyline" }, choices) == nil)
check("NaN slot refused", G.checkStyle({ slot = 0 / 0, poster = "skyline" }, choices) == nil)
check("string slot refused", G.checkStyle({ slot = "1", poster = "skyline" }, choices) == nil)
check("unknown poster refused", G.checkStyle({ slot = 1, poster = "cola" }, choices) == nil)
check("non-string poster refused", G.checkStyle({ slot = 1, poster = false }, choices) == nil)

-- Saved posters are cleaned to exactly 3 strings
local list = G.posters({ "skyline", "junk", 7 }, choices.posters, 3)
check("posters cleaned", #list == 3 and list[1] == "skyline" and list[2] == "" and list[3] == "")
list = G.posters(nil, choices.posters, 3)
check("no saved posters", #list == 3 and list[1] == "" and list[3] == "")
list = G.posters({ [2] = "lakeshore", [9] = "skyline" }, choices.posters, 3)
check("holes filled, extras dropped", #list == 3 and list[1] == "" and list[2] == "lakeshore" and list[4] == nil)
check("non-table saved posters", G.posters("skyline", choices.posters, 3)[1] == "")

-- Suites: stable, in range, spread
check("hash is stable", G.hash("123:c1") == G.hash("123:c1"))
check("hash differs", G.hash("123:c1") ~= G.hash("123:c2"))
check("hash in 32 bits", G.hash(string.rep("z", 200)) < 4294967296 and G.hash("") == 5381)
local suitesList = G.sortSuites({ "1510", "1503", "903", "1504", "Lounge", "1506" })
check("suites sorted by number", suitesList[1] == "903" and suitesList[2] == "1503" and suitesList[5] == "1510" and suitesList[6] == "Lounge")
local suites8 = G.sortSuites({ "1508", "1501", "1502", "1503", "1504", "1505", "1506", "1507" })
local inRange, stable, seen = true, true, {}
for u = 1, 500 do
	local key = tostring(1000000 + u * 7919) .. ":c" .. (u % 3 + 1)
	local s1 = G.suiteFor(key, suites8)
	if not table.find(suites8, s1) then
		inRange = false
	end
	if G.suiteFor(key, suites8) ~= s1 then
		stable = false
	end
	seen[s1] = (seen[s1] or 0) + 1
end
check("suite always one of the doors", inRange)
check("suite stable for a character", stable)
local used = 0
for _, n in pairs(seen) do
	used += 1
	check("no suite gets almost everyone", n < 200)
end
check("characters spread over all suites", used == 8)
-- the order doors were found in doesn't matter
local shuffled = G.sortSuites({ "1505", "1508", "1501", "1507", "1503", "1502", "1506", "1504" })
check("same suite whatever the door order", G.suiteFor("42:c1", shuffled) == G.suiteFor("42:c1", suites8))
check("no doors, no suite", G.suiteFor("42:c1", {}) == nil)
check("bad key, no suite", G.suiteFor(nil, suites8) == nil)
check("one door", G.suiteFor("42:c1", { "1501" }) == "1501")

print(string.format("%d passed, %d failed", passed, failed))
if failed > 0 then
	error("homegrid tests failed")
end
