-- Tests for src/shared/HomeGrid.lua (furniture placement in homes).
-- Run from the repo root:  luau tools/tests/homegrid_test.luau
-- Pure Luau: the catalog here is a stand-in with only footprints.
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

print(string.format("%d passed, %d failed", passed, failed))
if failed > 0 then
	error("homegrid tests failed")
end
