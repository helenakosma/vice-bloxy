-- Homes players can live in. Data only: Services/Housing runs them.
--
-- Ordinary homes are instanced (decided 2026-11-25): any number of characters
-- can live in "the same" studio, each in their own copy of the interior, so
-- these never run out. Scarce prestige homes come later and will need a
-- game-wide ownership record (docs/SOCIETY_ARCHITECTURE.md §3.4).
--
--   id = {
--     name, kind ("starter" for now), area,
--     entrance  location id of the door in the city (Catalog/Locations)
--     interior  which interior layout Services/Housing builds ("studio")
--     rent      per in-game week; starter homes are rent-free (the safety net:
--               nobody loses their starter home)
--     style     default wall and floor ids (Homes.Walls / Homes.Floors)
--   }
local C = Color3.fromRGB

local Homes = {}

Homes.list = {
	["home.tmu_residence"] = {
		name = "Residence room, Church St",
		kind = "starter",
		area = "Garden District, near TMU",
		entrance = "home.tmu_residence",
		interior = "studio",
		rent = 0,
		style = { wall = "cream", floor = "carpet" },
		about = "A furnished room in a student residence: bed, desk, kitchenette and your own shower.",
	},
	["home.market_square"] = {
		name = "Studio apartment, Front St East",
		kind = "starter",
		area = "St Lawrence",
		entrance = "home.market_square",
		interior = "studio",
		rent = 0,
		style = { wall = "white", floor = "oak" },
		about = "A small furnished studio across from St Lawrence Market: bed, desk, kitchenette and a shower.",
	},
	-- Given to new characters until 2026-12-15, when the starter studio moved
	-- downtown so new players start near everyone else. Kept for existing leases.
	["home.finch_studio"] = {
		name = "Studio apartment, Yonge & Finch",
		kind = "starter",
		area = "North York",
		entrance = "home.finch_studio",
		interior = "studio",
		rent = 0,
		style = { wall = "white", floor = "oak" },
		about = "A small furnished studio by Finch station: bed, desk, kitchenette and a shower.",
	},
}

-- Decorating (Router "housing.style"): the choices players have now. Furniture
-- placement comes next and stores its layout in housing.layouts[home].
Homes.Walls = {
	{ id = "white", name = "White", colour = C(236, 236, 232) },
	{ id = "cream", name = "Cream", colour = C(238, 226, 200) },
	{ id = "sage", name = "Sage", colour = C(168, 186, 160) },
	{ id = "sky", name = "Sky", colour = C(170, 198, 226) },
	{ id = "blush", name = "Blush", colour = C(232, 190, 186) },
	{ id = "slate", name = "Slate", colour = C(92, 102, 116) },
}
Homes.Floors = {
	{ id = "oak", name = "Oak", colour = C(176, 132, 88), material = Enum.Material.WoodPlanks },
	{ id = "walnut", name = "Walnut", colour = C(96, 66, 46), material = Enum.Material.WoodPlanks },
	{ id = "carpet", name = "Carpet", colour = C(120, 122, 132), material = Enum.Material.Fabric },
	{ id = "tile", name = "Tile", colour = C(214, 214, 210), material = Enum.Material.Marble },
}

local function index(list)
	local out = {}
	for _, v in ipairs(list) do
		out[v.id] = v
	end
	return out
end
Homes.WallById = index(Homes.Walls)
Homes.FloorById = index(Homes.Floors)

return Homes
