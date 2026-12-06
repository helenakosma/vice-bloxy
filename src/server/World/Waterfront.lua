-- Waterfront (Phase 2 of the Toronto restructuring; docs/WATERFRONT_DESIGN.md):
-- the promenade in front of Queens Quay, the dockwall and the urban beaches, Lake
-- Ontario as terrain water over a lakebed with depth zones, and plain ground past
-- the mainland's west, east and north edges. The lake past the terrain is drawn
-- by each client (client/LakeHorizon), so no far-away parts exist on the server.
--
-- Runs as a district (World/init), after Toronto, only while the legacy south is
-- off (Layout.LEGACY_SOUTH_ACTIVE): that content sat exactly here.
--
-- Every position and depth comes from Shared/Regions. The shoreline is a
-- provisional straight line at Regions.PROMENADE_Z until the real dockwall
-- profile is approved (docs/WORLD_GEOGRAPHY.md).
local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local World = script.Parent
local Util = require(World.Util)
local Roads = require(World.Roads)
local TorontoLayout = require(World.TorontoLayout)
local Regions = require(ReplicatedStorage.Shared.Regions)
local Config = require(ReplicatedStorage.Shared.Config)

local V3 = Vector3.new
local M = Enum.Material
local C = Color3.fromRGB

local MAX_PART = 2048
local WATER_Y = Regions.WATER_Y
local SHORE_Z = Regions.SHORE_Z -- the mainland's land slab ends here
local EDGE_Z = Regions.PROMENADE_Z -- the dockwall face (the provisional shoreline)
local MAIN = Regions.get("mainland").bounds
local LAKE = Regions.LAKE_TERRAIN
local G = Util.GRID

local PAVERS = C(168, 160, 150)
local GRANITE = C(132, 128, 122)
local BOARDWALK = C(150, 112, 78)
local DOCKWALL = C(108, 104, 98)
local SKIRT = C(92, 100, 82)

local Waterfront = {
	name = "Waterfront",
	bounds = { minX = LAKE.minX, maxX = LAKE.maxX, minZ = SHORE_Z, maxZ = EDGE_Z },
	budget = 1500,
}

-- Splits [a, b] into pieces no longer than a part can be.
local function pieces(a, b)
	local out = {}
	local n = math.max(1, math.ceil((b - a) / MAX_PART))
	for i = 0, n - 1 do
		table.insert(out, { a + (b - a) * i / n, a + (b - a) * (i + 1) / n })
	end
	return out
end

-- The x spans of the mainland promenade, with the beaches left out.
local function promenadeSpans()
	local spans = { { MAIN.minX, MAIN.maxX } }
	for _, beach in ipairs(Regions.BEACHES) do
		local nextSpans = {}
		for _, s in ipairs(spans) do
			if beach.maxX <= s[1] or beach.minX >= s[2] then
				table.insert(nextSpans, s)
			else
				if beach.minX > s[1] then
					table.insert(nextSpans, { s[1], beach.minX })
				end
				if beach.maxX < s[2] then
					table.insert(nextSpans, { beach.maxX, s[2] })
				end
			end
		end
		spans = nextSpans
	end
	return spans
end

-- Land tiles over a rectangle (Util.land slabs, built with the rest of the ground).
local function landTiles(folder, minX, maxX, minZ, maxZ, color, material, cell)
	for _, px in ipairs(pieces(minX, maxX)) do
		for _, pz in ipairs(pieces(minZ, maxZ)) do
			Util.land(folder, px[1], px[2], pz[1], pz[2], color, material)
		end
	end
	if cell then
		Util.markRect(minX, maxX, minZ, maxZ, cell)
	end
end

---------------------------------------------------------------------------
-- Layout: land (the promenade and the ground past the map edges)
---------------------------------------------------------------------------
function Waterfront.layout(ctx)
	local folder = ctx.folder
	-- The promenade between the mainland's edge and the dockwall. Kept clear of
	-- buildings (PARK cells), except where a beach slopes down instead.
	for _, span in ipairs(promenadeSpans()) do
		landTiles(folder, span[1], span[2], SHORE_Z, EDGE_Z, PAVERS, M.Concrete, Util.PARK)
	end
	-- Plain ground past the west, east and north edges, out to the occupancy
	-- grid's limits, so the mainland doesn't end at a cliff. Nobody builds there
	-- (RESERVED), and Services/WaterSafety brings players back who wander onto it.
	local skirtCell = Util.RESERVED
	landTiles(folder, G.minX, MAIN.minX, G.minZ, EDGE_Z, SKIRT, M.Grass, skirtCell)
	landTiles(folder, MAIN.maxX, G.maxX, G.minZ, EDGE_Z, SKIRT, M.Grass, skirtCell)
	landTiles(folder, MAIN.minX, MAIN.maxX, G.minZ, MAIN.minZ, SKIRT, M.Grass, skirtCell)
end

---------------------------------------------------------------------------
-- Terrain: lake water, lakebed, beaches
---------------------------------------------------------------------------
-- The depth zone covering (x, z): the last listed zone that contains it.
local function zoneAt(x, z)
	local found = nil
	for _, zone in ipairs(Regions.DEPTH_ZONES) do
		if Regions.inside(zone.bounds, x, z) then
			found = zone
		end
	end
	return found
end

-- Cells of the lake rectangle with one zone each: every zone edge splits it.
local function zoneCells()
	local xs, zs = { LAKE.minX, LAKE.maxX }, { EDGE_Z, LAKE.maxZ }
	for _, zone in ipairs(Regions.DEPTH_ZONES) do
		local b = zone.bounds
		for _, x in ipairs({ b.minX, b.maxX }) do
			if x > LAKE.minX and x < LAKE.maxX then
				table.insert(xs, x)
			end
		end
		for _, z in ipairs({ b.minZ, b.maxZ }) do
			if z > EDGE_Z and z < LAKE.maxZ then
				table.insert(zs, z)
			end
		end
	end
	table.sort(xs)
	table.sort(zs)
	local cells = {}
	for i = 1, #xs - 1 do
		for j = 1, #zs - 1 do
			local x0, x1, z0, z1 = xs[i], xs[i + 1], zs[j], zs[j + 1]
			if x1 - x0 > 0.5 and z1 - z0 > 0.5 then
				local zone = zoneAt((x0 + x1) / 2, (z0 + z1) / 2)
				if zone then
					table.insert(cells, { x0 = x0, x1 = x1, z0 = z0, z1 = z1, zone = zone })
				end
			end
		end
	end
	return cells
end

local lastYield = os.clock()
local function fillBox(terrain, x0, x1, y0, y1, z0, z1, material)
	if x1 - x0 < 0.5 or y1 - y0 < 0.5 or z1 - z0 < 0.5 then
		return 0
	end
	local count = 0
	-- Chunks of at most 1024 studs across, with a breather between them so the
	-- server stays responsive while the lake fills.
	for _, px in ipairs(pieces(x0, x1)) do
		for _, pz in ipairs(pieces(z0, z1)) do
			for _, qx in ipairs({ { px[1], (px[1] + px[2]) / 2 }, { (px[1] + px[2]) / 2, px[2] } }) do
				for _, qz in ipairs({ { pz[1], (pz[1] + pz[2]) / 2 }, { (pz[1] + pz[2]) / 2, pz[2] } }) do
					local size = V3(qx[2] - qx[1], y1 - y0, qz[2] - qz[1])
					terrain:FillBlock(CFrame.new((qx[1] + qx[2]) / 2, (y0 + y1) / 2, (qz[1] + qz[2]) / 2), size, material)
					count += 1
					if os.clock() - lastYield > 0.05 then
						task.wait()
						lastYield = os.clock()
					end
				end
			end
		end
	end
	return count
end

-- A beach: water over the strip in front of the mainland, then sand stepping
-- down from the promenade's level into the lake (terrain smooths the steps).
local function buildBeach(terrain, beach, bedY)
	fillBox(terrain, beach.minX, beach.maxX, bedY, WATER_Y, SHORE_Z, EDGE_Z, M.Water)
	local dry, wet, toe = SHORE_Z + 14, SHORE_Z, EDGE_Z + 40 -- dry sand ends at dry, slope reaches the bed at toe
	local z = wet
	while z < toe do
		local top
		if z < dry then
			top = 0.3 - (0.3 - WATER_Y) * (z - wet) / (dry - wet)
		else
			top = WATER_Y - (WATER_Y - bedY) * (z - dry) / (toe - dry)
		end
		terrain:FillBlock(CFrame.new((beach.minX + beach.maxX) / 2, (bedY - 4 + top) / 2, z + 2), V3(beach.maxX - beach.minX, top - bedY + 4, 4), M.Sand)
		z += 4
	end
end

local function buildLake()
	local terrain = Workspace.Terrain
	local look = Config.Water
	terrain.WaterColor = look.Color
	terrain.WaterTransparency = look.Transparency
	terrain.WaterReflectance = look.Reflectance
	terrain.WaterWaveSize = look.WaveSize
	terrain.WaterWaveSpeed = look.WaveSpeed

	local started = os.clock()
	local fills = 0
	for _, cell in ipairs(zoneCells()) do
		local bedY = WATER_Y - cell.zone.depth
		local bed = M[cell.zone.bed] or M.Mud
		fills += fillBox(terrain, cell.x0, cell.x1, bedY - 4, bedY, cell.z0, cell.z1, bed)
		fills += fillBox(terrain, cell.x0, cell.x1, bedY, WATER_Y, cell.z0, cell.z1, M.Water)
	end
	for _, beach in ipairs(Regions.BEACHES) do
		local zone = zoneAt((beach.minX + beach.maxX) / 2, EDGE_Z + 1)
		buildBeach(terrain, beach, WATER_Y - (zone and zone.depth or 24))
	end
	print(string.format("[Waterfront] lake terrain: %d fills in %.1fs", fills, os.clock() - started))
end

---------------------------------------------------------------------------
-- Dockwall, promenade surface, ladders, bollards, place anchors
---------------------------------------------------------------------------
local function anchor(folder, id, x, z, radius)
	local a = Instance.new("Part")
	a.Name = "Location_" .. id
	a.Anchored = true
	a.CanCollide = false
	a.CanQuery = false
	a.CanTouch = false
	a.Transparency = 1
	a.Size = V3(1, 1, 1)
	-- Facing the water (+z), standing on the promenade.
	a.CFrame = CFrame.lookAt(V3(x, Util.WALK_TOP + 0.5, z), V3(x, Util.WALK_TOP + 0.5, z + 10))
	a:SetAttribute("LocationId", id)
	a:SetAttribute("Radius", radius)
	CollectionService:AddTag(a, "Location")
	a.Parent = folder
end

function Waterfront.build(ctx)
	local folder = ctx.folder
	local deepest = 0
	for _, zone in ipairs(Regions.DEPTH_ZONES) do
		deepest = math.max(deepest, zone.depth)
	end
	local wallBottom = WATER_Y - deepest - 4

	-- The dockwall face along the whole shoreline (promenade and the ground past
	-- the edges), down to below the deepest bed, with a granite coping on top.
	local walls = ctx.makeFolder(folder, "Dockwall")
	local wallSpans = {}
	for _, span in ipairs(promenadeSpans()) do
		table.insert(wallSpans, span)
	end
	table.insert(wallSpans, { LAKE.minX, MAIN.minX })
	table.insert(wallSpans, { MAIN.maxX, LAKE.maxX })
	for _, span in ipairs(wallSpans) do
		for _, p in ipairs(pieces(span[1], span[2])) do
			local w = p[2] - p[1]
			Util.solid(walls, V3(w, 0 - wallBottom, 2), CFrame.new((p[1] + p[2]) / 2, (wallBottom + 0) / 2, EDGE_Z - 1), DOCKWALL, M.Concrete)
			Util.solid(walls, V3(w, 0.95, 3), CFrame.new((p[1] + p[2]) / 2, Util.WALK_TOP - 0.475 + 0.2, EDGE_Z - 1.5), GRANITE, M.Granite)
		end
	end

	-- Promenade surface (pavers level with the Queens Quay sidewalk) and a
	-- boardwalk strip along the water, on the mainland spans only.
	local prom = ctx.makeFolder(folder, "Promenade")
	-- Queens Quay's south sidewalk reaches past the mainland's edge; the pavers
	-- start where it stops, so the two surfaces don't overlap (and flicker).
	local qq = Roads.KINDS.arterial
	local pavedFrom = math.max(SHORE_Z, TorontoLayout.WATERFRONT_Z + qq.width / 2 + qq.walk)
	for _, span in ipairs(promenadeSpans()) do
		local w = span[2] - span[1]
		local cx = (span[1] + span[2]) / 2
		local depth = (EDGE_Z - 3) - pavedFrom
		Util.solid(prom, V3(w, Util.WALK_TOP, depth), CFrame.new(cx, Util.WALK_TOP / 2, pavedFrom + depth / 2), PAVERS, M.Pavement)
		local deck = Util.solid(prom, V3(w, 0.1, 9), CFrame.new(cx, Util.WALK_TOP + 0.05, EDGE_Z - 9), BOARDWALK, M.WoodPlanks)
		deck.CastShadow = false
	end

	-- Bollards along the edge, and ladders down the dockwall so swimmers can
	-- climb out (Services/WaterSafety points people to them).
	local fittings = ctx.makeFolder(folder, "Fittings")
	local spacing = Config.Water.LadderSpacing
	for _, span in ipairs(wallSpans) do
		local onMainland = span[1] >= MAIN.minX and span[2] <= MAIN.maxX
		local x = span[1] + 20
		local i = 0
		while x < span[2] - 10 do
			if onMainland then
				local b = Util.cylinder(fittings, 2.4, 1.4, CFrame.new(x, Util.WALK_TOP + 1.2, EDGE_Z - 4), C(40, 40, 44), M.Metal, true)
				b.Name = "Bollard"
			end
			if i % math.max(1, math.floor(spacing / 40)) == 0 then
				local truss = Instance.new("TrussPart")
				truss.Name = "Ladder"
				truss.Anchored = true
				truss.Size = V3(2, 2 * math.floor((Util.WALK_TOP - (WATER_Y - 8)) / 2 + 0.5), 2)
				truss.CFrame = CFrame.new(x + 4, Util.WALK_TOP - truss.Size.Y / 2 + 0.5, EDGE_Z + 1)
				truss.Color = C(70, 70, 74)
				truss.Material = M.Metal
				truss.Parent = fittings
				Util.tick(1)
			end
			x += 40
			i += 1
		end
	end

	-- Places on the water's edge, for gameplay and Services/WaterSafety (ids in
	-- Catalog/Locations). x follows the in-game street grid: York St is about
	-- x = -465, the ferry terminal between Bay and Yonge (x = -67), Yonge at 100.
	local places = ctx.makeFolder(folder, "Places")
	anchor(places, "waterfront.queens_quay", TorontoLayout.YONGE_X, EDGE_Z - 14, 30)
	anchor(places, "waterfront.york_quay", -465, EDGE_Z - 14, 30)
	anchor(places, "ferry.jack_layton", -67, EDGE_Z - 14, 40)
	for _, beach in ipairs(Regions.BEACHES) do
		anchor(places, beach.id, (beach.minX + beach.maxX) / 2, SHORE_Z + 6, (beach.maxX - beach.minX) / 2)
	end

	local ok, err = pcall(buildLake)
	if not ok then
		warn("[Waterfront] lake terrain failed: " .. tostring(err))
	end
	return {}
end

return Waterfront
