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
--     style     default wall and floor ids (Homes.Walls / Homes.Floors);
--               bedding, lights and accent are optional (Homes.DecorDefaults)
--     suiteDoors true: the building tags each suite door (CollectionService
--               "HomeDoor", attributes HomeId, Suite, FloorY) and residents go
--               in through their own suite's door instead of a street intercom
--   }
local C = Color3.fromRGB

local Homes = {}

Homes.list = {
	["home.tmu_residence"] = {
		name = "Residence room, Church St",
		kind = "starter",
		area = "TMU campus, Church St",
		entrance = "home.tmu_residence",
		interior = "studio",
		rent = 0,
		style = { wall = "cream", floor = "carpet" },
		suiteDoors = true,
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

-- Decorating (Router "housing.style"): the choices players have. Saved per
-- home in housing.layouts[home] as ids (wall, floor, bedding, lights, accent)
-- and posters = { id or "", ... } (one per slot). Every field is optional:
-- a missing or unknown one falls back to the default.
Homes.Walls = {
	{ id = "white", name = "White", colour = C(236, 236, 232) },
	{ id = "cream", name = "Cream", colour = C(238, 226, 200) },
	{ id = "sage", name = "Sage", colour = C(168, 186, 160) },
	{ id = "sky", name = "Sky", colour = C(170, 198, 226) },
	{ id = "blush", name = "Blush", colour = C(232, 190, 186) },
	{ id = "slate", name = "Slate", colour = C(92, 102, 116) },
}
-- texture: a Shared/Assets texture laid over it (tinted), if imported.
Homes.Floors = {
	{ id = "oak", name = "Oak", colour = C(176, 132, 88), material = Enum.Material.WoodPlanks, texture = "mall_wood" },
	{ id = "walnut", name = "Walnut", colour = C(96, 66, 46), material = Enum.Material.WoodPlanks, texture = "mall_wood" },
	{ id = "carpet", name = "Carpet", colour = C(120, 122, 132), material = Enum.Material.Fabric, texture = "mall_carpet" },
	{ id = "tile", name = "Tile", colour = C(214, 214, 210), material = Enum.Material.Marble, texture = "mall_floor_tile" },
}

-- Duvet colour.
Homes.Bedding = {
	{ id = "navy", name = "Navy", colour = C(52, 72, 120) },
	{ id = "sage", name = "Sage", colour = C(128, 156, 122) },
	{ id = "blush", name = "Blush", colour = C(226, 156, 160) },
	{ id = "mustard", name = "Mustard", colour = C(214, 164, 56) },
	{ id = "charcoal", name = "Charcoal", colour = C(66, 68, 74) },
	{ id = "lavender", name = "Lavender", colour = C(160, 140, 200) },
}

-- Ceiling light presets. fairy: the ceiling light is off and a strand of small
-- lit beads runs along the walls instead.
Homes.Lights = {
	{ id = "warm", name = "Warm", colour = C(255, 214, 160), light = { colour = C(255, 222, 180), brightness = 1.4, range = 32 } },
	{ id = "cool", name = "Cool", colour = C(200, 226, 255), light = { colour = C(222, 236, 255), brightness = 1.6, range = 32 } },
	{ id = "dim", name = "Dim", colour = C(170, 120, 80), light = { colour = C(255, 190, 140), brightness = 0.55, range = 24 } },
	{ id = "fairy", name = "Fairy", colour = C(240, 150, 190), fairy = true, light = { colour = C(255, 196, 160), brightness = 0.8, range = 20 } },
}

-- Trim colour: baseboards, crown, window and door frames, headboard.
Homes.Accents = {
	{ id = "white", name = "White", colour = C(246, 246, 242) },
	{ id = "oak", name = "Oak", colour = C(186, 142, 96) },
	{ id = "charcoal", name = "Charcoal", colour = C(58, 60, 66) },
	{ id = "navy", name = "Navy", colour = C(44, 62, 104) },
	{ id = "forest", name = "Forest", colour = C(52, 96, 70) },
	{ id = "terracotta", name = "Terracotta", colour = C(196, 104, 74) },
}

-- Wall posters: original text-and-colour designs (no real brands), drawn with
-- a SurfaceGui. Up to #PosterSlots on the walls.
Homes.Posters = {
	{ id = "night_market", name = "Market", colour = C(64, 34, 96), ink = C(255, 206, 96), band = C(255, 120, 96), title = "NIGHT MARKET", sub = "fridays after dark" },
	{ id = "lakeshore", name = "Lakeshore", colour = C(246, 150, 92), ink = C(255, 255, 255), band = C(56, 92, 160), title = "LAKESHORE", sub = "sunset swim club" },
	{ id = "trash_panda", name = "Raccoon", colour = C(72, 76, 84), ink = C(242, 242, 242), band = C(250, 200, 64), title = "TRASH PANDA", sub = "est. downtown" },
	{ id = "stay_curious", name = "Curious", colour = C(30, 84, 72), ink = C(242, 232, 204), band = C(232, 124, 84), title = "STAY CURIOUS", sub = "library open late" },
	{ id = "the_streetcars", name = "Band", colour = C(196, 40, 52), ink = C(255, 255, 255), band = C(24, 24, 28), title = "THE STREETCARS", sub = "live · basement show" },
	{ id = "city_lights", name = "Skyline", colour = C(22, 32, 64), ink = C(140, 206, 255), band = C(255, 216, 120), title = "CITY LIGHTS", sub = "a skyline print" },
}

-- Poster spots in the "studio" interior (Services/HomeRoom places them).
Homes.PosterSlots = {
	{ name = "Over the bed" },
	{ name = "By the door" },
	{ name = "Kitchen wall" },
}

-- What a room has when its layout says nothing (old saves, new homes).
Homes.DecorDefaults = { bedding = "navy", lights = "warm", accent = "white" }

local function index(list)
	local out = {}
	for _, v in ipairs(list) do
		out[v.id] = v
	end
	return out
end
Homes.WallById = index(Homes.Walls)
Homes.FloorById = index(Homes.Floors)
Homes.BeddingById = index(Homes.Bedding)
Homes.LightsById = index(Homes.Lights)
Homes.AccentById = index(Homes.Accents)
Homes.PosterById = index(Homes.Posters)

-- Choices for HomeGrid.checkStyle (the server's request check).
Homes.StyleChoices = {
	wall = Homes.WallById,
	floor = Homes.FloorById,
	bedding = Homes.BeddingById,
	lights = Homes.LightsById,
	accent = Homes.AccentById,
	posters = Homes.PosterById,
	slots = #Homes.PosterSlots,
}

return Homes
