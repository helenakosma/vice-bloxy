-- Region registry: the named parts of the world, their status and their bounds
-- (studs; X west->east, north is -Z, like the rest of the map). Shared, so the
-- server (world build, water safety) and clients (phone, minimap) agree on what
-- a place is called and where the water starts. See docs/REGION_BOUNDARIES.md.
--
-- Gameplay never stores coordinates: it uses location ids (Catalog/Locations).
-- These regions describe the map itself: what is built, what is reserved and
-- what is switched off.
--
--   Regions.list                      every region, in lookup order (first match wins)
--   Regions.get(id)                   one region
--   Regions.at(x, z)                  the first active region containing (x, z), or nil
--   Regions.isWater(x, z)             true over the lake or harbour
--   Regions.inSwimBounds(x, z)        true where swimming is allowed (soft boundary)
--   Regions.inPlayBounds(x, z)        true anywhere a player may be (land or water)
--
-- status: "active" (built and playable), "reserved" (space kept, nothing built
-- yet), "inactive" (source kept, not generated). Changing a region's status here
-- doesn't build or remove anything by itself: the world modules read the
-- switches in World/Layout.lua. This file records the result.
local Regions = {}

---------------------------------------------------------------------------
-- Water and shoreline (Phase 2: provisional; see docs/WATERFRONT_DESIGN.md)
---------------------------------------------------------------------------
-- Lake Ontario's surface. The mainland's land slab tops out at y = 0 and the
-- sidewalks at 0.75, so a dock edge stands about 3.75 studs (about 1.1 m at the
-- human scale of 0.3 m per stud) above the water.
Regions.WATER_Y = -3

-- The mainland's south edge (TorontoLayout.BOUNDS.maxZ) and the promenade that
-- the waterfront builder adds in front of it. Queens Quay is at z = -836 and its
-- south sidewalk reaches z = -794, so the promenade starts under that sidewalk.
-- PROVISIONAL: the real dockwall is 100-250 m south of Queens Quay (quays and
-- slips); following it needs the projection decision in docs/WORLD_GEOGRAPHY.md.
Regions.SHORE_Z = -800
Regions.PROMENADE_Z = -770 -- the dockwall face: the shoreline, all the way along

-- Terrain water is filled over this rectangle (the harbour and the near lake,
-- where the islands will go). Past it, a flat visual plane carries the water to
-- the horizon. Changing it changes the terrain fill time and memory; measure.
Regions.LAKE_TERRAIN = { minX = -7800, maxX = 5800, minZ = Regions.PROMENADE_Z, maxZ = 1700 }
Regions.HORIZON = 24000 -- how far (studs) the visual water plane reaches from the map centre

-- Depth zones, in studs below WATER_Y (0.3 m per stud vertically). Later zones
-- override earlier ones where they overlap. bed is the terrain material of the
-- lakebed. These are GAMEPLAY values, not survey depths: no bathymetry has been
-- collected yet (docs/GEOGRAPHICAL_SOURCES.md lists the source to use).
Regions.DEPTH_ZONES = {
	{ id = "lake", depth = 36, bed = "Mud", bounds = Regions.LAKE_TERRAIN },
	{ id = "harbour", depth = 27, bed = "Mud", bounds = { minX = -7400, maxX = 5000, minZ = Regions.PROMENADE_Z, maxZ = 300 } },
	-- Along the dockwall: dredged for the ferries and tour boats.
	{ id = "dockwall", depth = 30, bed = "Mud", bounds = { minX = -7050, maxX = 4550, minZ = Regions.PROMENADE_Z, maxZ = Regions.PROMENADE_Z + 60 } },
}

-- Urban beaches on the mainland shore: sand sloping from the promenade into the
-- water instead of a dockwall. x positions are the real ones (true scale,
-- docs/TRUE_SCALE.md: TorontoLayout.SUGAR_BEACH_X 2297 and HTO_PARK_X -3939 are
-- their centres); the shoreline itself is not real yet (it stays at PROMENADE_Z).
Regions.BEACHES = {
	{ id = "waterfront.sugar_beach", name = "Sugar Beach", minX = 2147, maxX = 2447 },
	{ id = "waterfront.hto_park", name = "HTO Park", minX = -4139, maxX = -3739 },
}

-- Swimming is allowed inside this rectangle; past it a warning, then a return to
-- the nearest shore point (Services/WaterSafety). Widen it as the islands open.
Regions.SWIM_BOUNDS = { minX = -7400, maxX = 5000, minZ = Regions.SHORE_Z, maxZ = 600 }

---------------------------------------------------------------------------
-- The registry
---------------------------------------------------------------------------
-- kind: "land" or "water". bounds: { minX, maxX, minZ, maxZ }.
-- Sub-areas come before the areas that contain them (lookup is first match).
Regions.list = {
	-- Mainland Toronto, Bloor to the harbour. Must match TorontoLayout.BOUNDS
	-- (World/init checks it at startup and warns on a mismatch).
	{
		id = "harbourfront",
		name = "Harbourfront",
		kind = "land",
		status = "active",
		bounds = { minX = -7050, maxX = 4550, minZ = -1421, maxZ = Regions.PROMENADE_Z },
	},
	-- The University of Toronto's campus lots, College to Bloor, Spadina to
	-- University Ave (TorontoLayout.UOFT, World/UofT/Data campus).
	{
		id = "uoft",
		name = "University of Toronto",
		kind = "land",
		status = "active",
		bounds = { minX = -3071, maxX = -562, minZ = -11545, maxZ = -8302 },
	},
	{
		id = "mainland",
		name = "Toronto",
		kind = "land",
		status = "active",
		bounds = { minX = -7050, maxX = 4550, minZ = -12000, maxZ = Regions.SHORE_Z },
	},

	-- Reserved: nothing is built here yet. Bounds are placeholders inside the
	-- lake until the island projection is approved (docs/WORLD_GEOGRAPHY.md).
	{ id = "island.hanlans", name = "Hanlan's Point", kind = "land", status = "reserved", bounds = nil },
	{ id = "island.centre", name = "Centre Island", kind = "land", status = "reserved", bounds = nil },
	{ id = "island.wards", name = "Ward's Island", kind = "land", status = "reserved", bounds = nil },
	{ id = "airport.billy_bishop", name = "Billy Bishop Airport", kind = "land", status = "reserved", bounds = nil },

	-- Water.
	{
		id = "toronto_harbour",
		name = "Toronto Harbour",
		kind = "water",
		status = "active",
		bounds = { minX = -7400, maxX = 5000, minZ = Regions.PROMENADE_Z, maxZ = 300 },
	},
	{
		id = "lake_ontario",
		name = "Lake Ontario",
		kind = "water",
		status = "active",
		bounds = { minX = -Regions.HORIZON, maxX = Regions.HORIZON, minZ = Regions.PROMENADE_Z, maxZ = Regions.HORIZON },
	},

	-- Legacy content, kept in source but not generated (World/Layout.lua:
	-- LEGACY_SOUTH_ACTIVE, VICE_BEACH_ACTIVE). They sat where the lake is.
	{ id = "legacy.downtown", name = "Downtown (legacy)", kind = "land", status = "inactive", bounds = { minX = -700, maxX = 594, minZ = -730, maxZ = 700 } },
	{ id = "legacy.industrial", name = "Port Lands (legacy)", kind = "land", status = "inactive", bounds = { minX = -700, maxX = 594, minZ = 700, maxZ = 1200 } },
	{ id = "legacy.suburbs", name = "Suburbs (legacy)", kind = "land", status = "inactive", bounds = { minX = -1800, maxX = -700, minZ = -730, maxZ = 1200 } },
	{ id = "legacy.vice_beach", name = "Vice Beach (legacy)", kind = "land", status = "inactive", bounds = { minX = 1100, maxX = 2300, minZ = -300, maxZ = 1300 } },
}

local byId = {}
for _, region in ipairs(Regions.list) do
	byId[region.id] = region
end

local function inside(b, x, z)
	return b ~= nil and x >= b.minX and x <= b.maxX and z >= b.minZ and z <= b.maxZ
end
Regions.inside = inside

function Regions.get(id)
	return byId[id]
end

function Regions.at(x, z)
	for _, region in ipairs(Regions.list) do
		if region.status == "active" and inside(region.bounds, x, z) then
			return region
		end
	end
	return nil
end

-- Over the lake or harbour (south of the dockwall). The beaches' shallows,
-- between the mainland and the dockwall line, count too.
function Regions.isWater(x, z)
	local region = Regions.at(x, z)
	if region and region.kind == "water" then
		return true
	end
	if z > Regions.SHORE_Z then
		for _, beach in ipairs(Regions.BEACHES) do
			if x >= beach.minX and x <= beach.maxX then
				return true
			end
		end
	end
	return false
end

function Regions.inSwimBounds(x, z)
	return inside(Regions.SWIM_BOUNDS, x, z)
end

function Regions.inPlayBounds(x, z)
	if Regions.inSwimBounds(x, z) then
		return true
	end
	local region = Regions.at(x, z)
	return region ~= nil and region.kind == "land"
end

return Regions
