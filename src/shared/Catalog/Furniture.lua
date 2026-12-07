-- Furniture you can order to your home (phone → Home → Furniture). Data only:
-- Services/Housing sells it, checks placement (Shared/HomeGrid) and builds it
-- inside your instanced home; the Home app draws the plan from it. Prices are
-- tiers in Shared/Economy.lua (Furniture.Prices).
--
--   id = {
--     name, tier, cells = { w, d }   footprint in 2-stud cells, facing the door
--     flat    true: a rug; other things can stand on it
--     use     "tv" | "music" | "read": a prompt that relaxes you (Needs.Home.Relax)
--     colour  for the room plan in the phone
--     parts   simple boxes, ≤ 6 each, from the footprint's centre on the floor
--             (x across, y up, z towards the door when r = 0):
--             { size, at, colour, material?, seat?, ball?, neon?, light?, clear? }
--   }
--
-- Original, unbranded designs. Each placed item adds its parts only to its
-- owner's interior copy, which exists only while they're home.
local C = Color3.fromRGB
local V = Vector3.new
local M = Enum.Material

local WOOD = C(150, 112, 80)
local DARK = C(48, 48, 54)

local Furniture = {}

Furniture.order = {
	"sofa", "armchair", "beanbag", "coffee_table", "side_table", "dining_table", "dining_chair",
	"bookshelf", "wardrobe", "tv", "record_player", "floor_lamp", "plant", "rug",
}

Furniture.items = {
	sofa = {
		name = "Sofa", tier = "large", cells = { 3, 2 }, colour = C(70, 90, 120),
		parts = {
			{ size = V(5.6, 1, 3.4), at = V(0, 0.5, 0), colour = C(60, 78, 104), material = M.Fabric },
			{ size = V(2.3, 0.8, 2.6), at = V(-1.2, 1.4, 0.3), colour = C(70, 90, 120), material = M.Fabric, seat = true },
			{ size = V(2.3, 0.8, 2.6), at = V(1.2, 1.4, 0.3), colour = C(70, 90, 120), material = M.Fabric, seat = true },
			{ size = V(5.6, 2.4, 0.8), at = V(0, 2.2, -1.3), colour = C(60, 78, 104), material = M.Fabric },
			{ size = V(0.6, 1.4, 3.4), at = V(-2.5, 1.7, 0), colour = C(60, 78, 104), material = M.Fabric },
			{ size = V(0.6, 1.4, 3.4), at = V(2.5, 1.7, 0), colour = C(60, 78, 104), material = M.Fabric },
		},
	},
	armchair = {
		name = "Armchair", tier = "medium", cells = { 2, 2 }, colour = C(120, 150, 110),
		parts = {
			{ size = V(3.4, 1, 3.4), at = V(0, 0.5, 0), colour = C(104, 132, 96), material = M.Fabric },
			{ size = V(2.4, 0.8, 2.6), at = V(0, 1.4, 0.3), colour = C(120, 150, 110), material = M.Fabric, seat = true },
			{ size = V(3.4, 2.4, 0.8), at = V(0, 2.2, -1.3), colour = C(104, 132, 96), material = M.Fabric },
			{ size = V(0.5, 1.4, 3.4), at = V(-1.45, 1.7, 0), colour = C(104, 132, 96), material = M.Fabric },
			{ size = V(0.5, 1.4, 3.4), at = V(1.45, 1.7, 0), colour = C(104, 132, 96), material = M.Fabric },
		},
	},
	beanbag = {
		name = "Beanbag", tier = "small", cells = { 2, 2 }, colour = C(230, 140, 70),
		parts = {
			{ size = V(3.2, 3.2, 3.2), at = V(0, 1.1, 0), colour = C(230, 140, 70), material = M.Fabric, ball = true },
			{ size = V(2.2, 0.4, 2.2), at = V(0, 2.2, 0), colour = C(230, 140, 70), seat = true, clear = true },
		},
	},
	coffee_table = {
		name = "Coffee table", tier = "small", cells = { 2, 1 }, colour = WOOD,
		parts = {
			{ size = V(3.6, 0.3, 1.8), at = V(0, 1.45, 0), colour = WOOD, material = M.Wood },
			{ size = V(3.2, 1.3, 1.4), at = V(0, 0.65, 0), colour = DARK, material = M.Metal, clear = 0.3 },
		},
	},
	side_table = {
		name = "Side table", tier = "small", cells = { 1, 1 }, colour = WOOD,
		parts = {
			{ size = V(1.6, 0.2, 1.6), at = V(0, 2.1, 0), colour = WOOD, material = M.Wood },
			{ size = V(0.4, 2, 0.4), at = V(0, 1, 0), colour = DARK, material = M.Metal },
		},
	},
	dining_table = {
		name = "Dining table", tier = "medium", cells = { 2, 2 }, colour = C(176, 132, 88),
		parts = {
			{ size = V(3.6, 0.3, 3.6), at = V(0, 3, 0), colour = C(176, 132, 88), material = M.Wood },
			{ size = V(0.6, 2.85, 0.6), at = V(0, 1.43, 0), colour = DARK, material = M.Metal },
			{ size = V(2, 0.2, 2), at = V(0, 0.1, 0), colour = DARK, material = M.Metal },
		},
	},
	dining_chair = {
		name = "Dining chair", tier = "small", cells = { 1, 1 }, colour = C(200, 170, 130),
		parts = {
			{ size = V(1.6, 0.3, 1.6), at = V(0, 1.75, 0), colour = C(200, 170, 130), material = M.Wood, seat = true },
			{ size = V(1.3, 1.6, 1.3), at = V(0, 0.8, 0), colour = DARK, material = M.Metal, clear = 0.4 },
			{ size = V(1.6, 2, 0.25), at = V(0, 2.9, -0.68), colour = C(200, 170, 130), material = M.Wood },
		},
	},
	bookshelf = {
		name = "Bookshelf", tier = "medium", cells = { 2, 1 }, colour = C(120, 84, 56), use = "read",
		parts = {
			{ size = V(3.8, 6, 1.4), at = V(0, 3, -0.2), colour = C(120, 84, 56), material = M.Wood },
			{ size = V(3.2, 1.1, 0.3), at = V(0, 1.3, 0.55), colour = C(170, 60, 60) },
			{ size = V(3.2, 1.1, 0.3), at = V(0, 3.1, 0.55), colour = C(60, 100, 160) },
			{ size = V(3.2, 1.1, 0.3), at = V(0, 4.9, 0.55), colour = C(220, 190, 90) },
		},
	},
	wardrobe = {
		name = "Wardrobe", tier = "large", cells = { 2, 1 }, colour = C(225, 225, 220),
		parts = {
			{ size = V(3.8, 7.5, 1.8), at = V(0, 3.75, 0), colour = C(225, 225, 220), material = M.Wood },
			{ size = V(0.08, 7, 0.06), at = V(0, 3.75, 0.92), colour = C(150, 150, 150) },
			{ size = V(0.2, 1.2, 0.2), at = V(-0.35, 4, 0.98), colour = C(180, 180, 186), material = M.Metal },
			{ size = V(0.2, 1.2, 0.2), at = V(0.35, 4, 0.98), colour = C(180, 180, 186), material = M.Metal },
		},
	},
	tv = {
		name = "TV and stand", tier = "premium", cells = { 3, 1 }, colour = C(90, 120, 170), use = "tv",
		parts = {
			{ size = V(5.4, 1.6, 1.6), at = V(0, 0.8, 0), colour = WOOD, material = M.Wood },
			{ size = V(5, 2.9, 0.25), at = V(0, 3.15, -0.3), colour = C(20, 20, 24) },
			{ size = V(4.7, 2.6, 0.05), at = V(0, 3.15, -0.15), colour = C(60, 110, 170), neon = true },
		},
	},
	record_player = {
		name = "Record player", tier = "medium", cells = { 2, 1 }, colour = C(90, 60, 40), use = "music",
		parts = {
			{ size = V(3.6, 2.4, 1.6), at = V(0, 1.2, 0), colour = C(90, 60, 40), material = M.Wood },
			{ size = V(1.8, 0.3, 1.3), at = V(0, 2.55, 0), colour = DARK },
			{ size = V(1.2, 0.08, 1.2), at = V(0, 2.74, 0), colour = C(15, 15, 15) },
		},
	},
	floor_lamp = {
		name = "Floor lamp", tier = "small", cells = { 1, 1 }, colour = C(255, 230, 170),
		parts = {
			{ size = V(1.2, 0.2, 1.2), at = V(0, 0.1, 0), colour = DARK, material = M.Metal },
			{ size = V(0.2, 5, 0.2), at = V(0, 2.6, 0), colour = DARK, material = M.Metal },
			{ size = V(1.4, 1.2, 1.4), at = V(0, 5.6, 0), colour = C(255, 236, 200), neon = true, light = true },
		},
	},
	plant = {
		name = "Potted plant", tier = "small", cells = { 1, 1 }, colour = C(80, 150, 90),
		parts = {
			{ size = V(1.4, 1.4, 1.4), at = V(0, 0.7, 0), colour = C(170, 100, 70) },
			{ size = V(2.2, 2.2, 2.2), at = V(0, 2.4, 0), colour = C(70, 140, 80), material = M.Grass, ball = true },
		},
	},
	rug = {
		name = "Rug", tier = "small", cells = { 3, 2 }, colour = C(200, 180, 140), flat = true,
		parts = {
			{ size = V(5.8, 0.08, 3.8), at = V(0, 0.04, 0), colour = C(200, 180, 140), material = M.Fabric },
		},
	},
}

-- What each use does (Services/Housing; gains in Shared/Needs Home.Relax).
Furniture.Uses = {
	tv = { action = "Watch TV", done = "📺 Watched a show" },
	music = { action = "Play a record", done = "🎵 Played a record" },
	read = { action = "Read", done = "📖 Read for a while" },
}

return Furniture
