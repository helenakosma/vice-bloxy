-- Places gameplay refers to, by stable id. Data only: services and the phone use
-- these ids (a job's workplace, where new players arrive, where to navigate) and
-- never coordinates. The server's Locations service turns an id into a position.
--
-- Where a place is, in order of preference:
--   1. An anchor the map team tagged in the world: a part with the CollectionService
--      tag "Location" and a "LocationId" attribute equal to the id (optional
--      "Radius" attribute). This always wins, so the map can move a place without
--      any gameplay change.
--   2. Otherwise `source` below:
--        workplace = "<id>"  a workplace registered by World/Workplaces
--        landmark  = "<KEY>" a named point in TorontoLayout (a Vector2), with the
--                            way its front faces and how far in front to stand
--        station   = "<NAME>" a Line 1 station (TorontoLayout.STATIONS), at street
--                            level on Yonge St; optional `east` and `south`
--                            move it that many studs (east = +x, south = +z),
--                            e.g. onto a sidewalk beside the station
--        rect      = "<KEY>" a named area in TorontoLayout ({ minX, maxX, minZ,
--                            maxZ }): its centre, moved toward `facing` to `inset`
--                            studs from that edge
--        anchorOnly = true   only a tagged anchor places it (the builder of
--                            that area makes the anchor)
-- Every Line 1 station is also available as "station.<name>" (lower case) without
-- being listed here.
local Locations = {}

-- Ids that no longer exist, and the place that replaced each. Anything stored or
-- written with an old id still resolves (Services/Locations follows these).
-- Line 1 now ends at Union: the legacy south extension's stations (Harbour,
-- Central, Portlands) were in what is now Toronto Harbour (World/Layout:
-- LEGACY_SOUTH_ACTIVE). No saved profile field holds a station id (checked
-- 2026-12-06: Services/PlayerData template), so this is the whole migration.
Locations.ALIASES = {
	["station.harbour"] = "station.union",
	["station.central"] = "station.union",
	["station.portlands"] = "station.union",
}

-- Where Services/WaterSafety brings back someone who swam out too far or left
-- the map: the nearest of these. All on the mainland's water's edge.
Locations.RECOVERY = {
	"waterfront.queens_quay",
	"waterfront.york_quay",
	"ferry.jack_layton",
	"waterfront.sugar_beach",
	"waterfront.hto_park",
}

-- Where new players arrive. Decided 2026-11-25 as Union Station; moved to Yonge &
-- Dundas (Sankofa Square, facing the Eaton Centre) for now at the user's request.
Locations.ARRIVAL = "yonge.dundas"

Locations.list = {
	["union.station"] = {
		name = "Union Station",
		kind = "station",
		area = "Front St",
		source = { landmark = "UNION", facing = { 0, -1 }, forward = 28 },
	},
	["yonge.dundas"] = {
		name = "Yonge & Dundas",
		kind = "plaza",
		area = "Sankofa Square",
		source = { rect = "SANKOFA", facing = { -1, 0 }, inset = 18 },
	},
	["eaton.grind"] = {
		name = "Grind Coffee",
		kind = "workplace",
		area = "Eaton Centre",
		source = { workplace = "GRIND_EATON" },
	},
	-- Placed by the mall builder (EatonCentre/init: tagged Location anchors).
	["eaton.foodhall"] = {
		name = "Queen Street Market Hall",
		kind = "food",
		area = "Eaton Centre, Level 1",
		source = { anchorOnly = true },
	},
	["eaton.cafe"] = {
		name = "Café (Eaton Centre)",
		kind = "food",
		area = "Eaton Centre",
		source = { anchorOnly = true },
	},
	["eaton.eatery"] = {
		name = "Urban Eatery",
		kind = "food",
		area = "Eaton Centre, lower level",
		source = { anchorOnly = true },
	},
	["eaton.threads"] = {
		name = "Metro Threads",
		kind = "workplace",
		area = "Eaton Centre",
		source = { workplace = "THREADS_EATON" },
	},

	-- Campuses.
	-- The Student Learning Centre's Yonge St front (TMU_SLC's west edge, on the
	-- east sidewalk of Yonge).
	["tmu.campus"] = {
		name = "TMU Student Learning Centre",
		kind = "campus",
		area = "Yonge & Gould",
		source = { rect = "TMU_SLC", facing = { -1, 0 }, inset = -6 },
	},

	-- Homes' street doors (Catalog/Homes; Services/Housing puts the door here).
	-- PROVISIONAL placements, to check in Studio: the residence door is on the
	-- east sidewalk of Church St beside the TMU_KERR block (the real TMU
	-- residences are a little further east and north, on Church and Jarvis at
	-- Gerrard); the studio door is on the east sidewalk of Yonge, about 70 studs
	-- south of Finch station (Yonge in North York is 84 wide with 14-stud
	-- sidewalks, so 49 east of the centre line is mid-sidewalk).
	["home.tmu_residence"] = {
		name = "Church St Residence",
		kind = "home",
		area = "Garden District",
		source = { rect = "TMU_KERR", facing = { -1, 0 }, inset = -6 },
	},
	-- The downtown starter studio's door, on Front St East's north sidewalk
	-- (Front is 64 wide with 10-stud sidewalks, so 4 studs out from the lot is
	-- mid-sidewalk), facing St Lawrence Market.
	["home.market_square"] = {
		name = "Market Square Studios",
		kind = "home",
		area = "St Lawrence",
		source = { rect = "MARKET_SQUARE", facing = { 0, 1 }, inset = -4 },
	},
	-- No longer a starter home (2026-12-15): kept so existing leases still work.
	["home.finch_studio"] = {
		name = "Finch Studios",
		kind = "home",
		area = "North York",
		source = { station = "FINCH", east = 49, south = 70 },
	},

	-- The waterfront (anchors made by World/Waterfront on the promenade).
	["waterfront.queens_quay"] = {
		name = "Queens Quay at Yonge",
		kind = "waterfront",
		area = "Harbourfront",
		source = { anchorOnly = true },
	},
	["waterfront.york_quay"] = {
		name = "York Quay",
		kind = "waterfront",
		area = "Harbourfront",
		source = { anchorOnly = true },
	},
	["waterfront.sugar_beach"] = {
		name = "Sugar Beach",
		kind = "beach",
		area = "Harbourfront",
		source = { anchorOnly = true },
	},
	["waterfront.hto_park"] = {
		name = "HTO Park",
		kind = "beach",
		area = "Harbourfront",
		source = { anchorOnly = true },
	},
	-- Reserved for the island ferries (Phase 4): the dockwall in front of the
	-- terminal's site, between Bay St and Yonge St.
	["ferry.jack_layton"] = {
		name = "Jack Layton Ferry Terminal",
		kind = "ferry",
		area = "Harbourfront",
		source = { anchorOnly = true },
	},
}

return Locations
