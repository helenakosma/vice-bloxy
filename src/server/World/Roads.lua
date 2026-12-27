-- Road network: wandering avenues, irregular cross streets (some ending at T-junctions),
-- a diagonal Broadway-style boulevard, a waterfront drive, alleys and crooked lanes.
local Util = require(script.Parent.Util)

local Roads = {}

-- Lanes are about 15 studs (roughly twice a car's width).
Roads.KINDS = {
	avenue = { width = 60, walk = 10, main = true }, -- 4 lanes
	broadway = { width = 56, walk = 10, main = true },
	waterfront = { width = 56, walk = 10, main = true },
	street = { width = 32, walk = 8 }, -- 2 lanes
	lane = { width = 22, walk = 5 },
	alley = { width = 14, walk = 0 },
	-- Outer districts
	arterial = { width = 64, walk = 10, main = true },
	yonge = { width = 56, walk = 12, main = true }, -- Yonge St, downtown and midtown (4 lanes)
	yongeNorth = { width = 84, walk = 14, main = true }, -- Yonge St in North York (6 lanes and a median)
	boulevard = { width = 44, walk = 14, main = true },
	bridge = { width = 60, walk = 6, main = true },
	residential = { width = 30, walk = 7 },
	-- True-scale Toronto (World/Streets): real widths.
	major = { width = 42, walk = 12, main = true }, -- 4 lanes, 20 m wall to wall (Queen, King, College, Bloor)
	wide = { width = 96, walk = 14, main = true }, -- Spadina Ave, with its streetcar
	grand = { width = 130, walk = 14, main = true }, -- University Ave, both carriageways and the median
	industrial = { width = 36, walk = 4 },
}

Roads.list = {} -- every road in the world
Roads.byId = {} -- road id -> road (highways take ids too but aren't listed)
Roads.intersections = {}

local nextId = 0
function Roads.allocateId()
	nextId = nextId + 1
	return nextId
end

-- Registers a road and returns it. points = Vector2 polyline (x, z).
function Roads.add(kind, points)
	local spec = Roads.KINDS[kind]
	local road = {
		id = Roads.allocateId(),
		kind = kind,
		width = spec.width,
		walk = spec.walk,
		main = spec.main == true,
		points = points,
	}
	table.insert(Roads.list, road)
	Roads.byId[road.id] = road
	return road
end

-- Park: no roads cross it.
Roads.PARK = { minX = -650, maxX = -430, minZ = 300, maxZ = 600 }

local ASPHALT = Color3.fromRGB(62, 62, 64)
local ALLEY_ASPHALT = Color3.fromRGB(52, 50, 48)
local SIDEWALK = Color3.fromRGB(158, 154, 146)
local YELLOW = Color3.fromRGB(214, 170, 40)
local WHITE = Color3.fromRGB(222, 222, 218)

local function inPark(p, margin)
	margin = margin or 0
	local r = Roads.PARK
	return p.X > r.minX - margin and p.X < r.maxX + margin and p.Y > r.minZ - margin and p.Y < r.maxZ + margin
end

-- X position (and direction) of a north-south road at a given z.
local function xAt(road, z)
	local pts = road.points
	for i = 1, #pts - 1 do
		local a, b = pts[i], pts[i + 1]
		if z >= a.Y and z <= b.Y then
			local t = (z - a.Y) / (b.Y - a.Y)
			return a.X + (b.X - a.X) * t, (b - a).Unit
		end
	end
	local n = #pts
	return pts[n].X, (pts[n] - pts[n - 1]).Unit
end

-- Splits a polyline wherever a segment enters the park.
local function clipToPark(points)
	local pieces, current = {}, {}
	for i = 1, #points - 1 do
		local a, b = points[i], points[i + 1]
		local blocked = inPark(a) or inPark(b) or inPark((a + b) / 2)
		if blocked then
			if #current >= 2 then
				table.insert(pieces, current)
			end
			current = {}
		else
			if #current == 0 then
				table.insert(current, a)
			end
			table.insert(current, b)
		end
	end
	if #current >= 2 then
		table.insert(pieces, current)
	end
	return pieces
end

function Roads.generate(rng)
	local raw = {} -- { kind, points, clip }
	local function add(kind, points, clip)
		local entry = { kind = kind, points = points, clip = clip }
		table.insert(raw, entry)
		return entry
	end

	-- Avenues run north-south and wander a little.
	local avenueX = { -560, -360, -170, 20, 210, 400 }
	local verticals = {}
	for _, ax in ipairs(avenueX) do
		local pts = {}
		local x = ax + rng:NextNumber(-12, 12)
		for z = Util.MIN_Z, Util.MAX_Z, 70 do
			x = math.clamp(x + rng:NextNumber(-5, 5), ax - 26, ax + 26)
			table.insert(pts, Vector2.new(x, z))
		end
		table.insert(verticals, add("avenue", pts, true))
	end

	local waterfrontPts = {}
	for z = Util.MIN_Z, Util.MAX_Z, 100 do
		table.insert(waterfrontPts, Vector2.new(558 + rng:NextNumber(-5, 5), z))
	end
	table.insert(verticals, add("waterfront", waterfrontPts, false))

	-- Cross streets: irregular spacing, small bends, some stop at an avenue.
	local streetZs = {}
	local z = Util.MIN_Z + 55
	while z < Util.MAX_Z - 45 do
		table.insert(streetZs, z)
		local first, last = 0, #verticals -- 0 = start at the west edge of the map
		if rng:NextNumber() < 0.3 then
			first = rng:NextInteger(1, #verticals - 2)
			last = rng:NextInteger(first + 1, #verticals)
		end
		local pts = {}
		if first == 0 then
			table.insert(pts, Vector2.new(Util.MIN_X, z + rng:NextNumber(-4, 4)))
			first = 1
		end
		for vi = first, last do
			local zz = z + rng:NextNumber(-7, 7)
			local x, dir = xAt(verticals[vi], zz)
			local p = Vector2.new(x, zz)
			table.insert(pts, p)
			if not inPark(p, 20) then
				table.insert(Roads.intersections, {
					position = p,
					mainDir = dir,
					mainWidth = Roads.KINDS[verticals[vi].kind].width,
					crossWidth = Roads.KINDS.street.width,
				})
			end
		end
		add("street", pts, true)
		z = z + rng:NextNumber(130, 170)
	end

	-- Alleys halfway between some pairs of streets, from one avenue to the next.
	for s = 1, #streetZs - 1 do
		local zm = (streetZs[s] + streetZs[s + 1]) / 2
		for vi = 1, #verticals - 1 do
			if rng:NextNumber() < 0.45 then
				local xa = xAt(verticals[vi], zm)
				local xb = xAt(verticals[vi + 1], zm)
				add("alley", { Vector2.new(xa, zm), Vector2.new(xb, zm + rng:NextNumber(-3, 3)) }, true)
			end
		end
	end

	-- Crooked lanes linking neighbouring streets mid-block.
	for _ = 1, 9 do
		local s = rng:NextInteger(1, #streetZs - 1)
		local vi = rng:NextInteger(1, #verticals - 1)
		local x0 = (xAt(verticals[vi], streetZs[s]) + xAt(verticals[vi + 1], streetZs[s])) / 2 + rng:NextNumber(-30, 30)
		local x1 = x0 + rng:NextNumber(-28, 28)
		local zA, zB = streetZs[s], streetZs[s + 1]
		add("lane", { Vector2.new(x0, zA), Vector2.new((x0 + x1) / 2 + rng:NextNumber(-8, 8), (zA + zB) / 2), Vector2.new(x1, zB) }, true)
	end

	-- A long diagonal boulevard that cuts across the grid.
	local bw = {}
	local from, to = Vector2.new(-330, Util.MAX_Z), Vector2.new(360, Util.MIN_Z)
	local perp = Vector2.new(-(to - from).Y, (to - from).X).Unit
	for i = 0, 14 do
		local t = i / 14
		table.insert(bw, from:Lerp(to, t) + perp * math.sin(t * math.pi * 1.4) * 38)
	end
	add("broadway", bw, false)

	-- Register roads (clipped around the park) with ids.
	local created = {}
	for _, entry in ipairs(raw) do
		local pieces = { entry.points }
		if entry.clip then
			pieces = clipToPark(entry.points)
		end
		for _, pts in ipairs(pieces) do
			table.insert(created, Roads.add(entry.kind, pts))
		end
	end
	return created
end

-- Polyline from a to b with a point every `step` studs, drifting sideways by up to
-- `wobble` per point (capped at 3x), so long roads are never perfectly straight.
function Roads.path(rng, a, b, step, wobble)
	local points = { a }
	local delta = b - a
	local length = delta.Magnitude
	local dir = delta.Unit
	local normal = Vector2.new(-dir.Y, dir.X)
	local n = math.max(1, math.floor(length / step))
	local offset = 0
	for i = 1, n - 1 do
		offset = math.clamp(offset + rng:NextNumber(-wobble, wobble), -wobble * 3, wobble * 3)
		table.insert(points, a + dir * (length * i / n) + normal * offset)
	end
	table.insert(points, b)
	return points
end

-- Downtown avenue pieces that reach an edge of downtown: "north" or "south".
function Roads.avenueEnds(roads, edge)
	local found = {}
	for _, road in ipairs(roads) do
		if road.kind == "avenue" or road.kind == "waterfront" then
			local pts = road.points
			if edge == "north" and math.abs(pts[1].Y - Util.MIN_Z) < 1 then
				table.insert(found, { road = road, point = pts[1] })
			elseif edge == "south" and math.abs(pts[#pts].Y - Util.MAX_Z) < 1 then
				table.insert(found, { road = road, point = pts[#pts] })
			end
		end
	end
	return found
end

---------------------------------------------------------------------------
-- Segment geometry, shared by the surface heights and the sidewalk cuts.
-- Along a segment, t runs from a towards b and s runs along its normal
-- (-dir.Y, dir.X); a point is a + dir * t + normal * s.
---------------------------------------------------------------------------
local MAX_MITRE = math.rad(60) -- sharper bends just stop square at the joint
local SEG_BUCKET = 128
local segBuckets = {} -- bucket key -> { seg } (segments of rasterized roads)

-- The road's segments (longer than 0.5) with their sidewalk ends: the sidewalk
-- strip runs from t = t0 + k0 * s to t = t1 + k1 * s. Road ends run width/4
-- past the end point like the asphalt; at a bend both pieces stop on the
-- bisector (a mitre), so neighbouring sidewalk slabs meet without overlapping.
local function segmentsOf(road)
	if road.segs then
		return road.segs
	end
	local segs = {}
	local pts = road.points
	for i = 1, #pts - 1 do
		local a, b = pts[i], pts[i + 1]
		local delta = b - a
		local length = delta.Magnitude
		if length > 0.5 then
			local dir = delta.Unit
			local extra = road.width * 0.5 -- the asphalt overlaps at joints so bends have no gaps
			table.insert(segs, {
				road = road,
				index = i,
				a = a,
				dir = dir,
				normal = Vector2.new(-dir.Y, dir.X),
				length = length,
				extra = extra,
				t0 = -extra / 2,
				k0 = 0,
				t1 = length + extra / 2,
				k1 = 0,
			})
		end
	end
	for j = 1, #segs - 1 do
		local s1, s2 = segs[j], segs[j + 1]
		if s2.index == s1.index + 1 then
			local turn = math.atan2(s1.dir.X * s2.dir.Y - s1.dir.Y * s2.dir.X, s1.dir.X * s2.dir.X + s1.dir.Y * s2.dir.Y)
			local k = math.abs(turn) <= MAX_MITRE and math.tan(turn / 2) or 0
			s1.t1, s1.k1 = s1.length, -k
			s2.t0, s2.k0 = 0, k
		end
	end
	road.segs = segs
	return segs
end

local function bucketRange(minX, maxX, minZ, maxZ, fn)
	for bx = math.floor(minX / SEG_BUCKET), math.floor(maxX / SEG_BUCKET) do
		for bz = math.floor(minZ / SEG_BUCKET), math.floor(maxZ / SEG_BUCKET) do
			fn(bx * 65536 + bz)
		end
	end
end

-- World-space bounds of everything a segment lays (asphalt and sidewalks).
local function segBounds(seg)
	local r = seg.road.width / 2 + seg.road.walk + seg.extra / 2
	local b = seg.a + seg.dir * seg.length
	return math.min(seg.a.X, b.X) - r, math.max(seg.a.X, b.X) + r, math.min(seg.a.Y, b.Y) - r, math.max(seg.a.Y, b.Y) + r
end

-- Segments of rasterized roads near the box (each once).
local function nearbySegments(minX, maxX, minZ, maxZ)
	local found, seen = {}, {}
	bucketRange(minX, maxX, minZ, maxZ, function(key)
		for _, seg in ipairs(segBuckets[key] or {}) do
			if not seen[seg] then
				seen[seg] = true
				table.insert(found, seg)
			end
		end
	end)
	return found
end

-- Records road and sidewalk cells in the occupancy grid.
function Roads.rasterize(list)
	for _, road in ipairs(list) do
		if not road.rasterized then
			road.rasterized = true
			for _, seg in ipairs(segmentsOf(road)) do
				local minX, maxX, minZ, maxZ = segBounds(seg)
				bucketRange(minX, maxX, minZ, maxZ, function(key)
					segBuckets[key] = segBuckets[key] or {}
					table.insert(segBuckets[key], seg)
				end)
			end
		end
	end
	for _, road in ipairs(list) do
		for i = 1, #road.points - 1 do
			Util.markSegment(road.points[i], road.points[i + 1], road.width / 2, Util.ROAD, road.id, false)
		end
	end
	for _, road in ipairs(list) do
		if road.walk > 0 then
			for i = 1, #road.points - 1 do
				Util.markSegment(road.points[i], road.points[i + 1], road.width / 2 + road.walk, Util.WALK, nil, true)
			end
		end
	end
end

-- Iterates every segment of `list` (default: all roads): fn(road, a, b, dir, normal, length).
function Roads.eachSegment(fn, list)
	for _, road in ipairs(list or Roads.list) do
		for i = 1, #road.points - 1 do
			local a, b = road.points[i], road.points[i + 1]
			local delta = b - a
			local length = delta.Magnitude
			if length > 0.5 then
				local dir = delta.Unit
				fn(road, a, b, dir, Vector2.new(-dir.Y, dir.X), length)
			end
		end
	end
end

-- Draws a painted line along a segment, broken wherever it crosses another road.
local function paintLine(folder, a, dir, length, offset, normal, width, color, dashLength, gap)
	local step = 2
	local runStart = nil
	local function flush(endT)
		if runStart and endT - runStart > 1 then
			local midT = (runStart + endT) / 2
			local p = a + dir * midT + normal * offset
			Util.deco(folder, Vector3.new(width, 0.04, endT - runStart), Util.groundCF(p, dir, 0.33), color, Enum.Material.SmoothPlastic)
		end
		runStart = nil
	end
	local t = 0
	while t <= length do
		local p = a + dir * t + normal * offset
		local ok = not Util.isJunction(p.X, p.Y)
			and not Util.isJunction(p.X + dir.X * 5, p.Y + dir.Y * 5)
			and not Util.isJunction(p.X - dir.X * 5, p.Y - dir.Y * 5)
		if dashLength then
			local phase = t % (dashLength + gap)
			ok = ok and phase < dashLength
		end
		if ok then
			runStart = runStart or t
		else
			flush(t)
		end
		t = t + step
	end
	flush(length)
end

local function bridgeDetails(folder, road, mid, dir, length)
	-- Railings on both edges and a steel girder under the deck.
	local normal = Vector2.new(-dir.Y, dir.X)
	local edge = road.width / 2 + road.walk - 0.4
	for _, side in ipairs({ -1, 1 }) do
		local p = mid + normal * side * edge
		Util.solid(folder, Vector3.new(0.8, 3.4, length), Util.groundCF(p, dir, 0.25 + 1.7), Color3.fromRGB(70, 74, 72), Enum.Material.Metal)
	end
	Util.deco(folder, Vector3.new(road.width + road.walk * 2, 4, length), Util.groundCF(mid, dir, -2.6), Color3.fromRGB(58, 64, 62), Enum.Material.Metal)
	-- Piers down to the riverbed wherever the bridge is over water.
	local start = mid - dir * (length / 2)
	for t = 30, length - 30, 60 do
		local p = start + dir * t
		if Util.get(p.X, p.Y) == Util.WATER or Util.get(p.X, p.Y) == Util.ROAD then
			for _, side in ipairs({ -1, 1 }) do
				local q = p + normal * side * road.width * 0.3
				Util.solid(folder, Vector3.new(6, 12, 6), CFrame.new(q.X, -9, q.Y), Color3.fromRGB(120, 116, 108), Enum.Material.Concrete)
			end
		end
	end
end

---------------------------------------------------------------------------
-- Sidewalks
---------------------------------------------------------------------------
-- Every spot of pavement belongs to exactly one slab (coplanar slabs flicker):
--  * a sidewalk stops at the kerb of every other road it meets;
--  * where two roads' sidewalks share a corner, the higher-ranked road's
--    sidewalk keeps it and the other one stops at its edge;
--  * the pieces of one road meet on a mitre at each bend.
-- A slanted end is a slab up to its nearest point plus a flat wedge for the
-- rest. Slants under WEDGE_MIN are left as a hairline gap, never an overlap.
local WEDGE_MIN = 0.1
local RAMP_LEN = 3
local EPS = 1e-4

-- True when road b's sidewalk keeps the corners it shares with road a.
local function outranks(b, a)
	if b.main ~= a.main then
		return b.main
	end
	if b.width ~= a.width then
		return b.width > a.width
	end
	return b.id < a.id
end

-- Clips a convex polygon of { t, s } points to the strip s0 <= s <= s1.
local function clipToStrip(poly, s0, s1)
	local function half(input, keep, at)
		local out = {}
		local n = #input
		for k = 1, n do
			local p, q = input[k], input[k % n + 1]
			local pIn, qIn = keep(p[2]), keep(q[2])
			if pIn then
				table.insert(out, p)
			end
			if pIn ~= qIn then
				local f = (at - p[2]) / (q[2] - p[2])
				table.insert(out, { p[1] + (q[1] - p[1]) * f, at })
			end
		end
		return out
	end
	local out = half(poly, function(s)
		return s >= s0
	end, s0)
	if #out == 0 then
		return out
	end
	return half(out, function(s)
		return s <= s1
	end, s1)
end

-- A cut across the strip: t = line[1] at s0 and line[2] at s1. line.road marks
-- a kerb (where a ramp may go).
local function lineMin(l)
	return math.min(l[1], l[2])
end
local function lineMax(l)
	return math.max(l[1], l[2])
end
local function flat(t, road)
	return { t, t, road = road }
end
-- The earlier / later of two cuts at every point (square if they cross).
local function earlier(a, b)
	if a[1] <= b[1] and a[2] <= b[2] then
		return a
	elseif b[1] <= a[1] and b[2] <= a[2] then
		return b
	end
	return flat(math.min(lineMin(a), lineMin(b)), a.road and b.road)
end
local function later(a, b)
	if a[1] >= b[1] and a[2] >= b[2] then
		return a
	elseif b[1] >= a[1] and b[2] >= a[2] then
		return b
	end
	return flat(math.max(lineMax(a), lineMax(b)), a.road and b.road)
end

-- How a convex blocker (corners in the segment's t, s) cuts the strip s0..s1:
-- { left = where it starts, right = where it ends }, or nil. A road that only
-- reaches part of the width is ignored, and a road's cut may run on over the
-- asphalt but never stops short of it (the sidewalk is higher, so that can't
-- flicker). Another sidewalk cuts wherever it overlaps, never into it.
local function cutBy(poly, s0, s1, isRoad)
	local p = clipToStrip(poly, s0, s1)
	if #p < 3 then
		return nil
	end
	local tMin, tMax, sMin, sMax = math.huge, -math.huge, math.huge, -math.huge
	for _, v in ipairs(p) do
		tMin, tMax = math.min(tMin, v[1]), math.max(tMax, v[1])
		sMin, sMax = math.min(sMin, v[2]), math.max(sMax, v[2])
	end
	if tMax - tMin < EPS or sMax - sMin < EPS then
		return nil
	end
	local full = sMin <= s0 + EPS and sMax >= s1 - EPS
	if isRoad and not full then
		return nil
	end
	local left, right = flat(tMin), flat(tMax)
	if full then
		local l0, l1, r0, r1 = math.huge, math.huge, -math.huge, -math.huge
		for _, v in ipairs(p) do
			if math.abs(v[2] - s0) <= EPS then
				l0, r0 = math.min(l0, v[1]), math.max(r0, v[1])
			end
			if math.abs(v[2] - s1) <= EPS then
				l1, r1 = math.min(l1, v[1]), math.max(r1, v[1])
			end
		end
		-- Straight when no corner of the blocker sits inside the strip.
		local leftStraight, rightStraight = true, true
		for _, v in ipairs(p) do
			local f = (v[2] - s0) / (s1 - s0)
			if v[1] < l0 + (l1 - l0) * f - 1e-3 then
				leftStraight = false
			end
			if v[1] > r0 + (r1 - r0) * f + 1e-3 then
				rightStraight = false
			end
		end
		if isRoad then
			left = (leftStraight and math.abs(l0 - l1) >= WEDGE_MIN) and { l0, l1 } or flat(math.max(l0, l1))
			right = (rightStraight and math.abs(r0 - r1) >= WEDGE_MIN) and { r0, r1 } or flat(math.min(r0, r1))
		else
			left = leftStraight and { l0, l1 } or left
			right = rightStraight and { r0, r1 } or right
		end
	end
	left.road, right.road = isRoad, isRoad
	return { left = left, right = right }
end

-- A sidewalk slab, minus any opening in Util.walkHoles (world rects, such as a
-- subway stairwell; Transit registers them during layout). An opening is cut as
-- its bounding box in the slab's own frame, so the pieces keep the kerb line.
local function slab(folder, centre, dir, walk, length)
	local cf = Util.groundCF(centre, dir, Util.WALK_TOP - 0.6)
	local pieces = { { -walk / 2, walk / 2, -length / 2, length / 2 } } -- local x0, x1, z0, z1
	for _, h in ipairs(Util.walkHoles or {}) do
		local lx0, lx1, lz0, lz1 = math.huge, -math.huge, math.huge, -math.huge
		for _, p in ipairs({ { h.minX, h.minZ }, { h.maxX, h.minZ }, { h.minX, h.maxZ }, { h.maxX, h.maxZ } }) do
			local l = cf:PointToObjectSpace(Vector3.new(p[1], cf.Y, p[2]))
			lx0, lx1, lz0, lz1 = math.min(lx0, l.X), math.max(lx1, l.X), math.min(lz0, l.Z), math.max(lz1, l.Z)
		end
		local kept = {}
		for _, r in ipairs(pieces) do
			if lx0 >= r[2] or lx1 <= r[1] or lz0 >= r[4] or lz1 <= r[3] then
				table.insert(kept, r)
			else
				local a, b = math.max(lz0, r[3]), math.min(lz1, r[4])
				table.insert(kept, { r[1], r[2], r[3], a })
				table.insert(kept, { r[1], r[2], b, r[4] })
				table.insert(kept, { r[1], math.max(lx0, r[1]), a, b })
				table.insert(kept, { math.min(lx1, r[2]), r[2], a, b })
			end
		end
		pieces = kept
	end
	for _, r in ipairs(pieces) do
		if r[2] - r[1] > 0.05 and r[4] - r[3] > 0.05 then
			local part = Util.solid(folder, Vector3.new(r[2] - r[1], 1.2, r[4] - r[3]), cf * CFrame.new((r[1] + r[2]) / 2, 0, (r[3] + r[4]) / 2), SIDEWALK, Enum.Material.Pavement)
			Util.texture(part, Enum.NormalId.Top, "sidewalk_slabs", 10, 10)
		end
	end
end

-- A flat right-angled triangle of sidewalk: the right angle at `corner`, legs
-- along the perpendicular unit vectors e1 and e2.
local function wedge(folder, corner, e1, len1, e2, len2)
	if e2.X * -e1.Y + e2.Y * e1.X < 0 then
		e1, len1, e2, len2 = e2, len2, e1, len1
	end
	local c = corner + e1 * (len1 / 2) + e2 * (len2 / 2)
	local part = Instance.new("WedgePart")
	part.Anchored = true
	part.Size = Vector3.new(1.2, len1, len2)
	-- The wedge's X axis points up, so its triangular faces lie flat.
	part.CFrame = CFrame.fromMatrix(Vector3.new(c.X, Util.WALK_TOP - 0.6, c.Y), Vector3.yAxis, Vector3.new(e1.X, 0, e1.Y), Vector3.new(-e2.X, 0, -e2.Y))
	part.Color = SIDEWALK
	part.Material = Enum.Material.Pavement
	part.TopSurface = Enum.SurfaceType.Smooth
	part.BottomSurface = Enum.SurfaceType.Smooth
	part.Parent = folder
	Util.tick()
	Util.texture(part, Enum.NormalId.Right, "sidewalk_slabs", 10, 10)
end

-- Raised sidewalks along both sides of a segment, cut wherever another road
-- crosses (so kerbs are real and intersections stay at road level).
-- opts.ramps(point) -> true adds kerb ramps at the cut ends near that point.
local function sidewalks(folder, seg, opts)
	local road = seg.road
	local walk, half = road.walk, road.width / 2
	local a, dir, normal = seg.a, seg.dir, seg.normal
	local function toLocal(p)
		local d = p - a
		return { d.X * dir.X + d.Y * dir.Y, d.X * normal.X + d.Y * normal.Y }
	end
	-- Corners of part of another segment o: t from ta to tb at s0 and s1.
	local function quad(o, s0, s1, ta0, tb0, ta1, tb1)
		local function at(t, s)
			return toLocal(o.a + o.dir * t + o.normal * s)
		end
		return { at(ta0, s0), at(tb0, s0), at(tb1, s1), at(ta1, s1) }
	end
	local others = {}
	for _, o in ipairs(nearbySegments(segBounds(seg))) do
		if o.road ~= road then
			table.insert(others, o)
		end
	end
	for _, side in ipairs({ -1, 1 }) do
		local s0, s1 = half, half + walk
		if side < 0 then
			s0, s1 = -half - walk, -half
		end
		local offset = (s0 + s1) / 2
		local cuts = {}
		local function addCut(c)
			if c then
				table.insert(cuts, c)
			end
		end
		for _, o in ipairs(others) do
			local oh = o.road.width / 2
			local ta, tb = -o.extra / 2, o.length + o.extra / 2
			addCut(cutBy(quad(o, -oh, oh, ta, tb, ta, tb), s0, s1, true))
			if o.road.walk > 0 and outranks(o.road, road) then
				for _, band in ipairs({ { oh, oh + o.road.walk }, { -oh - o.road.walk, -oh } }) do
					local q0, q1 = band[1], band[2]
					addCut(cutBy(quad(o, q0, q1, o.t0 + o.k0 * q0, o.t1 + o.k1 * q0, o.t0 + o.k0 * q1, o.t1 + o.k1 * q1), s0, s1, false))
				end
			end
		end
		local startLine = { seg.t0 + seg.k0 * s0, seg.t0 + seg.k0 * s1 }
		local endLine = { seg.t1 + seg.k1 * s0, seg.t1 + seg.k1 * s1 }
		-- Roads that are only in the grid (ground-level highways) cut where their cells are.
		local tTo = lineMax(endLine)
		local blockedAt = nil
		local t = lineMin(startLine)
		while t <= tTo do
			local p = a + dir * t + normal * offset
			local blocked = false
			if Util.get(p.X, p.Y) == Util.ROAD then
				local owner = Util.ownerAt(p.X, p.Y)
				local other = Roads.byId[owner]
				blocked = owner ~= road.id and not (other and other.rasterized)
			end
			if blocked and not blockedAt then
				blockedAt = t
			elseif not blocked and blockedAt then
				table.insert(cuts, { left = flat(blockedAt, true), right = flat(t, true) })
				blockedAt = nil
			end
			t = t + 1
		end
		if blockedAt then
			table.insert(cuts, { left = flat(blockedAt, true), right = flat(tTo + 1, true) })
		end

		table.sort(cuts, function(x, y)
			return lineMin(x.left) < lineMin(y.left)
		end)
		local merged = {}
		for _, c in ipairs(cuts) do
			local last = merged[#merged]
			if last and lineMin(c.left) <= lineMax(last.right) + 0.05 then
				last.left = earlier(last.left, c.left)
				last.right = later(last.right, c.right)
			else
				table.insert(merged, { left = c.left, right = c.right })
			end
		end

		local function at(t, s)
			return a + dir * t + normal * s
		end
		local function run(from, to)
			local tA, tB = lineMax(from), lineMin(to)
			if tB - tA <= 0.2 then
				return
			end
			local ramps = opts and opts.ramps and opts.ramps(a + dir * ((tA + tB) / 2))
			local rampStart, rampEnd = ramps and from.road, ramps and to.road
			local r0 = tA + (rampStart and RAMP_LEN or 0)
			local r1 = tB - (rampEnd and RAMP_LEN or 0)
			if r1 - r0 > 0.5 then
				slab(folder, at((r0 + r1) / 2, offset), dir, walk, r1 - r0)
			end
			if not rampStart and math.abs(from[1] - from[2]) >= WEDGE_MIN then
				if from[1] < from[2] then
					wedge(folder, at(tA, s0), -dir, tA - from[1], normal, walk)
				else
					wedge(folder, at(tA, s1), -dir, tA - from[2], -normal, walk)
				end
			end
			if not rampEnd and math.abs(to[1] - to[2]) >= WEDGE_MIN then
				if to[1] > to[2] then
					wedge(folder, at(tB, s0), dir, to[1] - tB, normal, walk)
				else
					wedge(folder, at(tB, s1), dir, to[2] - tB, -normal, walk)
				end
			end
			if ramps then
				local kerbTop = Util.WALK_TOP
				local drop = kerbTop - Util.ROAD_TOP
				local angle = math.atan(drop / RAMP_LEN)
				for _, info in ipairs({ { rampStart, tA, -1 }, { rampEnd, tB, 1 } }) do
					if info[1] then
						local edge = at(info[2], offset)
						local toward = dir * info[3]
						local centre = edge - toward * (RAMP_LEN / 2)
						local pos = Vector3.new(centre.X, (kerbTop + Util.ROAD_TOP) / 2 - 0.15, centre.Y)
						local cf = CFrame.lookAt(pos, pos + Vector3.new(toward.X, 0, toward.Y)) * CFrame.Angles(-angle, 0, 0)
						Util.solid(folder, Vector3.new(walk, 0.3, RAMP_LEN / math.cos(angle)), cf, SIDEWALK, Enum.Material.Pavement)
					end
				end
			end
		end
		local from = startLine
		for _, c in ipairs(merged) do
			if lineMin(c.left) >= lineMax(endLine) then
				break
			end
			if lineMax(c.right) > lineMin(from) then
				run(from, earlier(c.left, endLine))
				from = later(c.right, from)
			end
		end
		run(from, endLine)
	end
end

-- Road surface heights: slabs that overlap (crossing roads, and the overlap
-- where one road's pieces meet at a bend) never share a height, so they can't
-- flicker. Steps are 0.02 studs and stay under the lane paint (0.31 to 0.35).
local LEVEL_DROP = { 0, -0.02, -0.04, -0.06, -0.08, -0.1 }

-- True when two segments' asphalt slabs overlap (separating axis test).
local function asphaltOverlaps(p, q)
	local function span(seg, ax, az)
		local cx = seg.a.X + seg.dir.X * seg.length / 2
		local cz = seg.a.Y + seg.dir.Y * seg.length / 2
		local c = cx * ax + cz * az
		local r = (seg.length + seg.extra) / 2 * math.abs(seg.dir.X * ax + seg.dir.Y * az) + seg.road.width / 2 * math.abs(seg.normal.X * ax + seg.normal.Y * az)
		return c - r, c + r
	end
	for _, axis in ipairs({ p.dir, p.normal, q.dir, q.normal }) do
		local a0, a1 = span(p, axis.X, axis.Y)
		local b0, b1 = span(q, axis.X, axis.Y)
		if math.min(a1, b1) - math.max(a0, b0) <= 0.01 then
			return false
		end
	end
	return true
end

-- Gives each segment the first height no overlapping segment uses yet.
local function assignLevels(list)
	for _, road in ipairs(list) do
		local own = segmentsOf(road)
		for _, seg in ipairs(own) do
			if not seg.level then
				local used = {}
				local near = nearbySegments(segBounds(seg))
				for _, o in ipairs(own) do
					table.insert(near, o)
				end
				for _, o in ipairs(near) do
					if o ~= seg and o.level and asphaltOverlaps(seg, o) then
						used[o.level] = true
					end
				end
				local level = 1
				while used[level] and level < #LEVEL_DROP do
					level += 1
				end
				seg.level = level
			end
		end
	end
end

-- Draws road surfaces, sidewalks and markings for the given roads.
-- opts.ramps(point) -> true: add kerb ramps at intersections near that point.
function Roads.render(folder, list, opts)
	assignLevels(list)
	for _, road in ipairs(list) do
		local color = road.kind == "alley" and ALLEY_ASPHALT or ASPHALT
		for _, seg in ipairs(segmentsOf(road)) do
			local yTop = Util.ROAD_TOP + LEVEL_DROP[seg.level]
			local mid = seg.a + seg.dir * (seg.length / 2)
			Util.solid(folder, Vector3.new(road.width, 1, seg.length + seg.extra), Util.groundCF(mid, seg.dir, yTop - 0.5), color, Enum.Material.Asphalt)
			if road.walk > 0 then
				sidewalks(folder, seg, opts)
			end
			if road.kind == "bridge" then
				bridgeDetails(folder, road, mid, seg.dir, seg.length)
			end
		end
	end

	-- Lane markings on the big roads.
	Roads.eachSegment(function(road, a, _, dir, normal, length)
		if road.main then
			paintLine(folder, a, dir, length, 0.35, normal, 0.3, YELLOW)
			paintLine(folder, a, dir, length, -0.35, normal, 0.3, YELLOW)
			for _, side in ipairs({ -1, 1 }) do
				paintLine(folder, a, dir, length, side * road.width / 4, normal, 0.35, WHITE, 8, 22)
			end
		end
	end, list)
end

return Roads
