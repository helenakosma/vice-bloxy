-- Toronto: the lake to Bloor St, Bathurst to Parliament, at true scale: every
-- named street at its real position (World/Streets, docs/TRUE_SCALE.md) and
-- Line 1 underneath Yonge. North of Bloor is off (TorontoLayout.NORTH_OF_BLOOR).
-- See World/TorontoLayout.lua for the scale and every position.
--
-- This is the Stage 2 skeleton: streets, landmark sites and the existing
-- landmarks moved into place. Buildings are placeholders sized by neighbourhood:
-- detailed Toronto styles around each station on Yonge and in the Financial
-- District, simple houses in the low-density areas (York Mills, Lawrence,
-- Summerhill, Rosedale), and plain massing blocks elsewhere. Stages 3-5 replace
-- them neighbourhood by neighbourhood.
local World = script.Parent.Parent
local Util = require(World.Util)
local Roads = require(World.Roads)
local Buildings = require(World.Buildings)
local Props = require(World.Props)
local TorontoStyles = require(World.TorontoStyles)
local TorontoLandmarks = require(World.TorontoLandmarks)
local TorontoLayout = require(World.TorontoLayout)
local Mall = require(World.Mall)
local DowntownLandmarks = require(World.DowntownLandmarks)
local YongeDundas = require(World.YongeDundas)
local EatonCentre = require(World.EatonCentre)
local RealBlocks = require(World.RealBlocks)
local Campus = require(World.Campus)
local UofT = require(World.UofT)

local T = TorontoLayout

local Toronto = {
	name = "Toronto",
	bounds = T.BOUNDS,
	budget = 90000,
}

local V3 = Vector3.new
local M = Enum.Material
local CONCRETE = Color3.fromRGB(206, 202, 194)

local NEEDLE_RADIUS = 110 -- the legs reach about 30 m (98 studs) at the ground
local DOME_RADIUS = 52
local MALL_SIZE = Vector2.new(190, 140)

-- Marks only cells that are still free (roads keep their cells).
local function claimFree(rect, value)
	for x = rect.minX, rect.maxX, 4 do
		for z = rect.minZ, rect.maxZ, 4 do
			if Util.get(x, z) == Util.FREE then
				Util.set(x, z, value)
			end
		end
	end
end

local function overlapsX(rect, z, pad)
	return z > rect.minZ - pad and z < rect.maxZ + pad
end

---------------------------------------------------------------------------
-- Layout
---------------------------------------------------------------------------
function Toronto.layout(ctx)
	local b = Toronto.bounds
	local rng = ctx.rng
	-- Land in tiles (a part can't be longer than 2048 studs).
	local tilesX = math.ceil((b.maxX - b.minX) / 2000)
	local tilesZ = math.ceil((b.maxZ - b.minZ) / 2000)
	local tw, td = (b.maxX - b.minX) / tilesX, (b.maxZ - b.minZ) / tilesZ
	for i = 0, tilesX - 1 do
		for j = 0, tilesZ - 1 do
			Util.land(ctx.folder, b.minX + i * tw, b.minX + (i + 1) * tw, b.minZ + j * td, b.minZ + (j + 1) * td, Color3.fromRGB(104, 102, 96))
		end
	end

	local roads = {}
	ctx.named = {}
	local function add(name, kind, points)
		local road = Roads.add(kind, points)
		road.name = name
		ctx.named[name] = ctx.named[name] or road -- a street's first (longest) run
		table.insert(roads, road)
		return road
	end

	-- Bridges from the other city's avenues across the harbour to Queens Quay
	-- (only while the legacy south is built: Layout.LEGACY_SOUTH_ACTIVE).
	for _, ending in ipairs(Roads.avenueEnds(ctx.shared.downtownRoads or {}, "north")) do
		local x = ending.point.X
		if ending.road.kind == "avenue" and x > b.minX + 80 and x < b.maxX - 80 then
			add("Harbour Bridge " .. math.floor(x), "bridge", { Vector2.new(x, Util.MIN_Z), Vector2.new(x, b.maxZ - 5) })
		end
	end

	-- Every named street at its real position (World/Streets, docs/TRUE_SCALE.md):
	-- { name, kind, { x1, z1, x2, z2, ... } }, big streets first.
	for _, s in ipairs(T.STREETS) do
		local pts = {}
		local flat = s[3]
		for i = 1, #flat - 1, 2 do
			table.insert(pts, Vector2.new(flat[i], flat[i + 1]))
		end
		add(s[1], s[2], pts)
	end
	-- The old hand-placed grid, only for the north of Bloor (not built now).
	if T.NORTH_OF_BLOOR then
		for _, s in ipairs(T.EAST_WEST) do
			if s[2] < T.BOUNDS.minZ then
				add(s[1], s[3], { Vector2.new(s[4], s[2]), Vector2.new(s[5], s[2]) })
			end
		end
	end

	-- Residential side streets in the north and midtown, between the named ones,
	-- from Bathurst to Bayview; they wind a little and stop short of the big sites.
	local zs = {}
	for _, s in ipairs(T.EAST_WEST) do
		table.insert(zs, s[2])
	end
	table.sort(zs)
	local avoid = { T.MOUNT_PLEASANT_CEMETERY, T.MEL_LASTMAN, {
		minX = T.YONGE_EGLINTON_CENTRE.X - MALL_SIZE.X / 2, maxX = T.YONGE_EGLINTON_CENTRE.X + MALL_SIZE.X / 2,
		minZ = T.YONGE_EGLINTON_CENTRE.Y - MALL_SIZE.Y / 2, maxZ = T.YONGE_EGLINTON_CENTRE.Y + MALL_SIZE.Y / 2,
	} }
	local sideCount = 0
	for i = 1, T.NORTH_OF_BLOOR and #zs - 1 or 0 do
		local z0, z1 = zs[i], zs[i + 1]
		if T.zoneAt((z0 + z1) / 2) ~= "downtown" and z1 - z0 > 300 then
			local n = math.floor((z1 - z0) / 175)
			for k = 1, n - 1 do
				local z = z0 + (z1 - z0) * k / n
				if math.abs(z - T.HWY401_Z) > 70 then
					local segments = { { T.BATHURST_X + 160, T.shiftX(830) } }
					for _, rect in ipairs(avoid) do
						if overlapsX(rect, z, 30) then
							local nextSegs = {}
							for _, seg in ipairs(segments) do
								if seg[1] < rect.minX - 20 then
									table.insert(nextSegs, { seg[1], math.min(seg[2], rect.minX - 20) })
								end
								if seg[2] > rect.maxX + 20 then
									table.insert(nextSegs, { math.max(seg[1], rect.maxX + 20), seg[2] })
								end
							end
							segments = nextSegs
						end
					end
					for _, seg in ipairs(segments) do
						if seg[2] - seg[1] > 120 then
							sideCount = sideCount + 1
							add("Side St " .. sideCount, "residential", Roads.path(rng, Vector2.new(seg[1], z), Vector2.new(seg[2], z), 130, 3))
						end
					end
				end
			end
		end
	end

	Roads.rasterize(roads)
	ctx.roads = roads

	-- Reserve the landmark sites so nothing else is built on them.
	local function reserveCircle(c, r)
		Util.markRect(c.X - r, c.X + r, c.Y - r, c.Y + r, Util.BUILT)
	end
	reserveCircle(T.NEEDLE, NEEDLE_RADIUS)
	reserveCircle(T.DOME, DOME_RADIUS + 6)
	Util.markRect(T.UNION.X - 52, T.UNION.X + 52, T.UNION.Y - 30, T.UNION.Y + 34, Util.BUILT)
	claimFree(T.CITY_HALL, Util.BUILT)
	Util.markRect(T.ROM.X - 34, T.ROM.X + 34, T.ROM.Y - 44, T.ROM.Y + 44, Util.BUILT)
	if T.NORTH_OF_BLOOR then
		for _, t in ipairs(T.NY_TOWERS) do
			reserveCircle(t, 26)
		end
		local m = T.YONGE_EGLINTON_CENTRE
		Util.markRect(m.X - MALL_SIZE.X / 2, m.X + MALL_SIZE.X / 2, m.Y - MALL_SIZE.Y / 2, m.Y + MALL_SIZE.Y / 2, Util.BUILT)
	end
	claimFree(T.EATON, Util.BUILT)
	EatonCentre.layout(T.EATON) -- dig out the concourse before the ground is built
	claimFree(T.SANKOFA, Util.PARK)
	for _, rect in ipairs({ T.DUNDAS_NE, T.DUNDAS_NW }) do
		claimFree(rect, Util.BUILT)
	end
	Campus.claim(claimFree)
	UofT.claim()
	if T.NORTH_OF_BLOOR then
		claimFree(T.MEL_LASTMAN, Util.PARK)
		claimFree(T.MOUNT_PLEASANT_CEMETERY, Util.PARK)
	end
end

---------------------------------------------------------------------------
-- Landmarks
---------------------------------------------------------------------------
-- The Needle: tapering concrete shaft with three fins, a wide observation pod,
-- a small sky pod and a red-and-white antenna mast.
local function needle(folder, c)
	-- True scale (1 stud per foot, docs/TRUE_SCALE.md): 553 m to the tip, the main
	-- pod's floors at about 335-360 m, the upper pod at 447 m, the mast from 457 m.
	-- Proportions from published figures; the leg spread and pod diameters are
	-- approximate (not surveyed).
	local K = 3.2808
	local x, z = c.X, c.Y
	local base = CFrame.new(x, 0.3, z)
	Util.cylinder(folder, 0.4, NEEDLE_RADIUS * 2, base * CFrame.new(0, 0.2, 0), Color3.fromRGB(170, 166, 158), M.Pavement, true)
	local podY = math.floor(335 * K) -- 1099
	local sections = 16
	-- The hexagonal core, about 11 m across at the base, 7 m under the pod.
	for i = 0, sections - 1 do
		local y0, y1 = podY * i / sections, podY * (i + 1) / sections
		local dia = (11 - 4 * (i / sections)) * K
		Util.cylinder(folder, y1 - y0 + 0.2, dia, base * CFrame.new(0, (y0 + y1) / 2, 0), CONCRETE, M.Concrete, true)
	end
	-- Three tapering legs (the Y plan), out about 30 m at the ground.
	for k = 0, 2 do
		local yaw = CFrame.Angles(0, k * math.pi * 2 / 3, 0)
		for i = 0, sections - 1 do
			local y0, y1 = podY * i / sections, podY * (i + 1) / sections
			local reach = (30 - 26 * (i / sections)) * K
			Util.solid(folder, V3(5 * K, y1 - y0 + 0.2, reach), base * yaw * CFrame.new(0, (y0 + y1) / 2, -reach / 2), CONCRETE, M.Concrete)
		end
	end
	-- The main pod: about 36 m across, seven storeys, a glass band of windows.
	local P = 36 * K
	Util.cylinder(folder, 4 * K, P * 0.8, base * CFrame.new(0, podY + 2 * K, 0), CONCRETE, M.Concrete, true)
	Util.cylinder(folder, 6 * K, P, base * CFrame.new(0, podY + 7 * K, 0), Color3.fromRGB(190, 188, 182), M.Concrete, true)
	local windows = Util.cylinder(folder, 7 * K, P + 2, base * CFrame.new(0, podY + 13.5 * K, 0), Color3.fromRGB(40, 50, 60), M.Glass, true)
	windows.Reflectance = 0.35
	Util.cylinder(folder, 0.5, P + 2.4, base * CFrame.new(0, podY + 10 * K, 0), Color3.fromRGB(255, 220, 160), M.Neon, false)
	Util.cylinder(folder, 5 * K, P * 0.95, base * CFrame.new(0, podY + 19.5 * K, 0), CONCRETE, M.Concrete, true)
	Util.cylinder(folder, 4 * K, P * 0.7, base * CFrame.new(0, podY + 24 * K, 0), CONCRETE, M.Concrete, true)
	-- The shaft on up to the upper pod (447 m) and the mast's base (457 m).
	local upper, mastBase = math.floor(447 * K), math.floor(457 * K)
	local shaft0 = podY + 26 * K
	Util.cylinder(folder, mastBase - shaft0, 8 * K, base * CFrame.new(0, (shaft0 + mastBase) / 2, 0), CONCRETE, M.Concrete, true)
	Util.cylinder(folder, 6 * K, 13 * K, base * CFrame.new(0, upper, 0), CONCRETE, M.Concrete, true)
	Util.cylinder(folder, 2 * K, 13 * K + 0.4, base * CFrame.new(0, upper, 0), Color3.fromRGB(40, 50, 60), M.Glass, true)
	-- The antenna mast, red and white, to 553 m.
	local top = math.floor(553 * K)
	local bands = 10
	for i = 0, bands - 1 do
		local y0 = mastBase + (top - mastBase) * i / bands
		local y1 = mastBase + (top - mastBase) * (i + 1) / bands
		local color = (i % 2 == 0) and Color3.fromRGB(196, 40, 36) or Color3.fromRGB(236, 236, 232)
		Util.cylinder(folder, y1 - y0, (5 - 4 * i / bands) * K, base * CFrame.new(0, (y0 + y1) / 2, 0), color, M.Metal, false)
	end
	Util.deco(folder, V3(4, 4, 4), base * CFrame.new(0, top + 2, 0), Color3.fromRGB(255, 40, 40), M.Neon, Enum.PartType.Ball)
	local sign = Util.deco(folder, V3(16, 3, 0.4), base * CFrame.new(0, 6, -NEEDLE_RADIUS + 6), Color3.fromRGB(30, 34, 40), M.SmoothPlastic)
	Util.sign(sign, Enum.NormalId.Front, "THE NEEDLE", Color3.fromRGB(240, 236, 228), Enum.Font.GothamBold)
end

-- The Dome: round stadium with panelled walls and a stepped domed roof.
local function dome(folder, c)
	local x, z = c.X, c.Y
	local r = DOME_RADIUS
	local wallH = 34
	local panels = 36
	local white = Color3.fromRGB(226, 226, 222)
	local panelW = 2 * math.pi * r / panels + 0.6
	for k = 0, panels - 1 do
		local a = k / panels * math.pi * 2
		local pos = V3(x + math.cos(a) * r, wallH / 2, z + math.sin(a) * r)
		local cf = CFrame.lookAt(pos, V3(x, wallH / 2, z))
		local isGate = k % 9 == 0
		Util.solid(folder, V3(panelW, wallH, 3), cf, isGate and Color3.fromRGB(40, 44, 52) or white, isGate and M.Glass or M.Concrete)
		if k % 2 == 0 and not isGate then
			Util.deco(folder, V3(1.2, wallH + 2, 4), cf * CFrame.new(-panelW / 2, 1, 0), Color3.fromRGB(150, 150, 150), M.Metal)
		end
	end
	local rings = { { r + 2, wallH }, { r * 0.86, wallH + 7 }, { r * 0.68, wallH + 12.5 }, { r * 0.47, wallH + 16 }, { r * 0.24, wallH + 18 } }
	for i, ring in ipairs(rings) do
		local color = (i % 2 == 1) and Color3.fromRGB(200, 204, 210) or Color3.fromRGB(176, 180, 186)
		Util.cylinder(folder, 3, ring[1] * 2, CFrame.new(x, ring[2] + 1.5, z), color, M.Metal, true)
	end
	Util.cylinder(folder, 1.2, r * 2 + 4.4, CFrame.new(x, wallH - 2, z), Color3.fromRGB(30, 90, 170), M.Neon, false)
	local sign = Util.deco(folder, V3(36, 6, 0.4), CFrame.lookAt(V3(x, wallH - 9, z - r - 1.8), V3(x, wallH - 9, z - r - 10)), Color3.fromRGB(20, 40, 90), M.SmoothPlastic)
	Util.sign(sign, Enum.NormalId.Front, "THE DOME", Color3.fromRGB(240, 240, 240), Enum.Font.GothamBlack)
end

-- Yonge-Eglinton Centre: the walkable mall (World/Mall.lua) with parking in front.
local function mall(folder, c, rng, Cars)
	local w, d = MALL_SIZE.X, MALL_SIZE.Y
	local info = Mall.build(folder, c, rng)
	local lotFrom = info.southWallZ + 2
	local lotTo = c.Y + d / 2 - 2
	local lotZ = (lotFrom + lotTo) / 2
	Util.deco(folder, V3(w, 0.06, lotTo - lotFrom), CFrame.new(c.X, 0.32, lotZ), Color3.fromRGB(56, 56, 58), M.Asphalt)
	for px = c.X - w / 2 + 8, c.X + w / 2 - 8, 13 do
		Util.deco(folder, V3(0.3, 0.05, 12), CFrame.new(px - 6.5, 0.36, lotZ + 8), Color3.fromRGB(220, 220, 214), M.SmoothPlastic)
		if math.abs(px - c.X) > 10 and rng:NextNumber() < 0.5 then
			local car = Cars.spawnParked(CFrame.new(px, 0.3, lotZ + 8) * CFrame.Angles(0, math.rad(180), 0), folder, rng)
			Util.tick(#car:GetChildren())
		end
	end
	local sign = Util.deco(folder, V3(60, 5, 0.4), CFrame.lookAt(V3(c.X, 28, info.southWallZ - 0.6), V3(c.X, 28, info.southWallZ + 10)), Color3.fromRGB(20, 30, 60), M.SmoothPlastic)
	Util.sign(sign, Enum.NormalId.Front, "YONGE EGLINTON CENTRE", Color3.fromRGB(240, 240, 240), Enum.Font.GothamBlack).LightInfluence = 0
end

-- Grass with paths and trees (parks, the cemetery, civic squares). The ground
-- and path are laid on the park's own cells, so a road crossing the park keeps
-- its asphalt, paint and sidewalks. Sidewalk cells clear of the asphalt count
-- as park too: the raised sidewalk hides them, and no strip of bare land is
-- left between the sidewalk and the grass.
local function park(folder, rect, rng, trees, paving)
	local cz = (rect.minZ + rect.maxZ) / 2
	local G, CELL = Util.GRID, Util.CELL
	local function isLawn(ix, iz)
		local x, z = G.minX + (ix + 0.5) * CELL, G.minZ + (iz + 0.5) * CELL
		local v = Util.get(x, z)
		if v == Util.PARK then
			return true
		elseif v ~= Util.WALK then
			return false
		end
		for dx = -1, 1 do
			for dz = -1, 1 do
				if Util.get(x + dx * CELL, z + dz * CELL) == Util.ROAD then
					return false
				end
			end
		end
		return true
	end
	local ix0, ix1 = math.floor((rect.minX - G.minX) / CELL), math.ceil((rect.maxX - G.minX) / CELL) - 1
	local iz0, iz1 = math.floor((rect.minZ - G.minZ) / CELL), math.ceil((rect.maxZ - G.minZ) / CELL) - 1
	-- Runs of lawn cells along x in row iz: { [key] = { first, last } }.
	local function runsIn(iz, rowOk)
		local runs, start = {}, nil
		for ix = ix0, ix1 + 1 do
			local ok = ix <= ix1 and rowOk(ix)
			if ok and not start then
				start = ix
			elseif not ok and start then
				runs[start .. ":" .. (ix - 1)] = { start, ix - 1 }
				start = nil
			end
		end
		return runs
	end
	-- A box from cell (ixA, izA) to cell (ixB, izB), clipped to the park.
	local function box(ixA, ixB, zFrom, zTo, y, thick, color, material, solid)
		local x0, x1 = math.max(rect.minX, G.minX + ixA * CELL), math.min(rect.maxX, G.minX + (ixB + 1) * CELL)
		local z0, z1 = math.max(rect.minZ, zFrom), math.min(rect.maxZ, zTo)
		if x1 - x0 > 0.05 and z1 - z0 > 0.05 then
			local make = solid and Util.solid or Util.deco
			return make(folder, V3(x1 - x0, thick, z1 - z0), CFrame.new((x0 + x1) / 2, y, (z0 + z1) / 2), color, material)
		end
		return nil
	end
	-- Ground: rows of runs, merged down while the next row has the same run.
	local groundColor = paving and Color3.fromRGB(170, 166, 158) or Color3.fromRGB(86, 110, 64)
	local open = {}
	for iz = iz0, iz1 + 1 do
		local runs = iz <= iz1 and runsIn(iz, function(ix)
			return isLawn(ix, iz)
		end) or {}
		for key, r in pairs(open) do
			if not runs[key] then
				local ground = box(r[1], r[2], G.minZ + r[3] * CELL, G.minZ + iz * CELL, -0.15, 1, groundColor, paving and M.Pavement or M.Grass, true)
				if ground then
					ground.CastShadow = false
				end
				open[key] = nil
			end
		end
		for key, r in pairs(runs) do
			if not open[key] then
				open[key] = { r[1], r[2], iz }
			end
		end
	end
	-- The path across the middle, wherever every row under it is lawn.
	local pz0, pz1 = math.floor((cz - 4 - G.minZ) / CELL), math.ceil((cz + 4 - G.minZ) / CELL) - 1
	for _, r in pairs(runsIn(pz0, function(ix)
		for iz = pz0, pz1 do
			if not isLawn(ix, iz) then
				return false
			end
		end
		return true
	end)) do
		box(r[1], r[2], cz - 4, cz + 4, 0.4, 0.2, Color3.fromRGB(160, 150, 136), M.Pavement, false)
	end
	-- Trees on the grass. The random draws are the same as before (the rest of
	-- the district shares this stream); a tree that lands on a sidewalk moves to
	-- the nearest park cell instead.
	local function nearestPark(p)
		local cix, ciz = math.floor((p.X - G.minX) / CELL), math.floor((p.Y - G.minZ) / CELL)
		for ring = 1, 4 do
			local best, bestD = nil, math.huge
			for dx = -ring, ring do
				for dz = -ring, ring do
					if math.max(math.abs(dx), math.abs(dz)) == ring then
						local q = Vector2.new(G.minX + (cix + dx + 0.5) * CELL, G.minZ + (ciz + dz + 0.5) * CELL)
						local inside = q.X > rect.minX + 4 and q.X < rect.maxX - 4 and q.Y > rect.minZ + 4 and q.Y < rect.maxZ - 4
						if inside and math.abs(q.Y - cz) > 8 and Util.get(q.X, q.Y) == Util.PARK and (q - p).Magnitude < bestD then
							best, bestD = q, (q - p).Magnitude
						end
					end
				end
			end
			if best then
				return best
			end
		end
		return nil
	end
	for _ = 1, trees do
		local p = Vector2.new(rng:NextNumber(rect.minX + 8, rect.maxX - 8), rng:NextNumber(rect.minZ + 8, rect.maxZ - 8))
		if math.abs(p.Y - cz) > 8 and Util.get(p.X, p.Y) ~= Util.ROAD then
			local scale = rng:NextNumber(1, 1.4)
			local spot = Util.get(p.X, p.Y) == Util.PARK and p or nearestPark(p) or p
			Props.tree(folder, spot, rng, scale)
		end
	end
end

---------------------------------------------------------------------------
-- Buildings: what goes on each lot
---------------------------------------------------------------------------
local function chooseStyle(rng, road, center)
	local r = rng:NextNumber()
	local hf = T.heightFactor(center)
	if road.main and (center - T.FINANCIAL).Magnitude < 260 and r < 0.6 then
		return "bankTower"
	end
	if T.nearStation(center, 150) then
		if hf < 0.7 then
			return r < 0.55 and "torontoMidrise" or "stripPlaza"
		end
		return TorontoStyles.choose(rng, road, center, T.heightFactor)
	end
	if hf < 0.6 then
		if road.main then
			return r < 0.5 and "stripPlaza" or "massing"
		end
		return "torontoHouse"
	end
	return "massing"
end

---------------------------------------------------------------------------
-- Build
---------------------------------------------------------------------------
function Toronto.build(ctx)
	local rng = ctx.rng
	local folder = ctx.folder
	local roads = ctx.roads

	Roads.render(ctx.makeFolder(folder, "Roads"), roads)
	-- The south edge's sea wall; without the legacy south, World/Waterfront builds
	-- the promenade and dockwall in front of it instead.
	Util.seawall(ctx.makeFolder(folder, "Seawall"), Toronto.bounds, { north = true, west = true, east = true, south = ctx.shared.downtownRoads == nil })

	local landmarks = ctx.makeFolder(folder, "Landmarks")
	needle(landmarks, T.NEEDLE)
	dome(landmarks, T.DOME)
	if T.NORTH_OF_BLOOR then
		mall(landmarks, T.YONGE_EGLINTON_CENTRE, rng, ctx.Cars)
		TorontoLandmarks.twistingTower(landmarks, T.NY_TOWERS[1], 30, 0)
		TorontoLandmarks.twistingTower(landmarks, T.NY_TOWERS[2], 34, 1.3)
	end
	TorontoLandmarks.cityHall(landmarks, T.CITY_HALL)
	TorontoLandmarks.union(landmarks, T.UNION, Vector2.new(0, -1))
	TorontoLandmarks.museum(landmarks, T.ROM)
	TorontoLandmarks.streetcarLine(landmarks, ctx.named["King St"])
	-- The Eaton Centre, rebuilt from its leasing plans (World/EatonCentre).
	local okEaton, errEaton = pcall(EatonCentre.build, folder, T.EATON)
	if not okEaton then
		warn("[EatonCentre] failed to build: " .. tostring(errEaton))
	end
	-- Its north edge is Dundas St's south sidewalk, which bends south-east to Victoria St.
	local dundasHalf = Roads.KINDS.major.width / 2 + Roads.KINDS.major.walk
	DowntownLandmarks.sankofaSquare(ctx.makeFolder(folder, "SankofaSquare"), T.SANKOFA, rng, function(x)
		local z = T.streetZ("Dundas St", x)
		return z and z + dundasHalf or T.SANKOFA.minZ
	end)
	-- The north corners at their real footprints and heights (TorontoLayout.DUNDAS_*_BOXES),
	-- dressed on the corner box; without the data, the old single blocks.
	-- Both are built from Street View (World/YongeDundas), each with its own random
	-- stream so they draw nothing from the district's.
	if T.DUNDAS_NE_BOXES then
		YongeDundas.northEast(ctx.makeFolder(folder, "TenDundasEast"), T.DUNDAS_NE_BOXES, Random.new(1986 + 10))
	else
		DowntownLandmarks.screenBuilding(ctx.makeFolder(folder, "TenDundasEast"), T.DUNDAS_NE, 74, { "south", "west" }, "10 DUNDAS EAST", rng, { name = "PATTY JUNCTION", side = "sw" })
	end
	if T.DUNDAS_NW_BOXES then
		YongeDundas.northWest(ctx.makeFolder(folder, "YongeDundasNW"), Random.new(1986 + 335))
	else
		DowntownLandmarks.screenBuilding(ctx.makeFolder(folder, "YongeDundasNW"), T.DUNDAS_NW, 58, { "south", "east" }, nil, rng)
	end
	-- The TMU campus block, Dundas to Gerrard (World/Campus, docs/TMU_CAMPUS.md).
	-- Its own random stream, so it draws nothing from the district's.
	local okCampus, errCampus = pcall(Campus.build, ctx.makeFolder(folder, "TMU"), Random.new(1986 + 303))
	if not okCampus then
		warn("[Campus] failed to build: " .. tostring(errCampus))
	end
	-- The University of Toronto at true scale, College to Bloor, Spadina to
	-- University Ave (World/UofT, docs/UOFT_CAMPUS.md). Its own random stream.
	local okUofT, errUofT = pcall(UofT.build, ctx.makeFolder(folder, "UofT"), Random.new(1986 + 404))
	if not okUofT then
		warn("[UofT] failed to build: " .. tostring(errUofT))
	end
	if T.NORTH_OF_BLOOR then
		park(ctx.makeFolder(folder, "MelLastmanSquare"), T.MEL_LASTMAN, rng, 10, false)
		park(ctx.makeFolder(folder, "MountPleasantCemetery"), T.MOUNT_PLEASANT_CEMETERY, rng, 70, false)
	end

	-- Real buildings from OpenStreetMap where an area has data (World/RealBlocks,
	-- docs/TORONTO_BLOCKS.md). They claim their lots first; the random frontage
	-- and filler buildings below skip whatever they took.
	-- Its own random stream (shopfront signs), so it draws nothing from the district's.
	local okReal, errReal = pcall(RealBlocks.build, ctx.makeFolder(folder, "RealBlocks"), Random.new(1986 + 101))
	if not okReal then
		warn("[RealBlocks] failed to build: " .. tostring(errReal))
	end

	local buildings = ctx.makeFolder(folder, "Buildings")
	local placed = Buildings.placeFrontage(buildings, roads, rng, {
		chooseStyle = chooseStyle,
		heightFactor = T.heightFactor,
		interiorChance = 0.04,
		facadeChance = 0.6,
		ads = true,
	})
	-- Fill the inside of downtown blocks so the core reads as solid city.
	-- The whole map is downtown now (lake to Bloor).
	local filled = Buildings.fillGaps(buildings, rng, { minX = T.BOUNDS.minX, maxX = T.BOUNDS.maxX, minZ = T.BOUNDS.minZ, maxZ = -900 })

	-- Street furniture on Yonge, the downtown streets and the main cross streets.
	local furnished = {}
	for _, road in ipairs(roads) do
		if road.main and road.kind ~= "bridge" and not (road.name or ""):find("Edge") then
			table.insert(furnished, road)
		end
	end
	Props.placeStreetFurniture(ctx.makeFolder(folder, "Street"), rng, furnished)
	print(string.format("[Toronto] %d roads, %d buildings, %d downtown fillers", #roads, placed, filled))

	-- Two cars on Yonge near Union.
	local yonge = ctx.named["Yonge St"]
	local carSpawns = {}
	for i = 1, 2 do
		local p = Vector2.new(T.YONGE_X + yonge.width / 2 - 6, T.FRONT_Z - 80 - i * 40)
		table.insert(carSpawns, { cframe = Util.groundCF(p, Vector2.new(0, -1), 0.3) })
	end

	-- Cars along the kerbs everywhere: drivable ones first (clustered round Yonge &
	-- Dundas, where players arrive, then across the city), then parked ones.
	local taken = {}
	local dundasZ = T.FRONT_Z
	for _, s in ipairs(T.STATIONS) do
		if s.name == "DUNDAS" then
			dundasZ = s.z
		end
	end
	local yd = Vector2.new(T.YONGE_X, dundasZ)
	-- Drivable cars: a cluster where players arrive, then one in every CAR_CELL
	-- square of the city that has a kerb, so there is always one a short walk away.
	-- Idle cars sleep (Cars.sleep), so they cost parts but no physics.
	local CLOSE_RADIUS, CLOSE_CARS = 420, 24
	local CAR_CELL, MAX_CARS = 280, 260
	local near = Props.kerbSpots(rng, roads, { kinds = { street = true, avenue = true, arterial = true, yonge = true, major = true, wide = true, grand = true, residential = true }, cap = 2400, chance = 0.9, gap = { 16, 28 }, avoid = taken })
	table.sort(near, function(a, b)
		return (a.p - yd).Magnitude < (b.p - yd).Magnitude
	end)
	local driveable, close = 0, 0
	local cellsUsed = {}
	for _, spot in ipairs(near) do
		if driveable >= MAX_CARS then
			break
		end
		local key = math.floor(spot.p.X / CAR_CELL) .. ":" .. math.floor(spot.p.Y / CAR_CELL)
		local take = false
		if (spot.p - yd).Magnitude < CLOSE_RADIUS and close < CLOSE_CARS then
			close += 1
			take = true
		elseif not cellsUsed[key] then
			take = true
		end
		if take then
			cellsUsed[key] = true
			table.insert(carSpawns, { cframe = Util.groundCF(spot.p, spot.facing, 0.3), taxi = rng:NextNumber() < 0.25 })
			driveable += 1
		end
	end
	taken = {}
	for _, c in ipairs(carSpawns) do
		table.insert(taken, Vector2.new(c.cframe.X, c.cframe.Z))
	end
	local parked = Props.placeParkedCars(ctx.makeFolder(folder, "ParkedCars"), rng, ctx.Cars, roads, { kinds = { street = true, avenue = true, arterial = true, major = true, wide = true, residential = true }, cap = 600, chance = 0.55, avoid = taken })
	print(string.format("[Toronto] %d driveable cars, %d parked cars", #carSpawns, parked))
	return { carSpawns = carSpawns }
end

return Toronto
