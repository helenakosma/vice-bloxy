-- Transit: subway Line 1 and the King St streetcar.
--
-- Line 1 runs straight under Yonge Street (x = LINE_X) through the 17 Toronto
-- stations from Finch to Union (positions in TorontoLayout). Union is the southern
-- terminal. (While the legacy south is built, World/Layout.LEGACY_SOUTH_ACTIVE,
-- the line carries on under the harbour to Harbour and Central in the other city,
-- then climbs out through an open cut onto a viaduct to the elevated Portlands
-- terminal in the industrial district.) Underground stations have street entrance buildings, passages to a
-- ticket hall just under the street, and stairs to an island platform between
-- the two tracks (see StationKit).
--
-- The server builds the structure and the vehicle models (parked out of sight) and
-- publishes each route (path, stops, timing) as JSON in ReplicatedStorage. Every
-- client moves the vehicles from the shared server clock, so they are smooth and
-- in the same place for everyone (see client/Transit.client.lua).
local HttpService = game:GetService("HttpService")
local Workspace = game:GetService("Workspace")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Util = require(script.Parent.Util)
local Roads = require(script.Parent.Roads)
local Layout = require(script.Parent.Layout)
local TorontoLayout = require(script.Parent.TorontoLayout)
local Kit = require(script.Parent.StationKit)
local Billboards = require(script.Parent.Billboards)
local Config = require(ReplicatedStorage.Shared.Config)


local Transit = {}

local V3 = Vector3.new
local M = Enum.Material
local Front = Enum.NormalId.Front

local LINE_X = 100
local RAIL = -36 -- track bed underground
local FLOOR_UP = 5 -- train floor above the track bed (= platform height)
local TRACK = 20.5 -- track centres at LINE_X +- TRACK
local HALF = 31 -- tunnel and station half-width
local PLAT_HALF = 14 -- island platform half-width
local TUNNEL_TOP = 16 -- tunnel ceiling above the track bed
local STATION_TOP = -18 -- station ceiling
local STATION_HALF = 105 -- underground station half-length
local CONCOURSE = -17 -- ticket hall, passages and entrance lobbies: floor
local CONCOURSE_TOP = -1.5 -- ticket hall ceiling
local PASSAGE_TOP = -2.5 -- passage and lobby ceiling
local ELEVATED = 16 -- track bed on the viaduct
local PORT_HALF = 100 -- elevated station half-length
local PARK_Y = -300 -- where vehicle models wait on the server

-- Line 1: the 17 Toronto stations from Finch to Union (TorontoLayout). The legacy
-- extension under the harbour to the other cities is only built with the legacy
-- south (its stations were in what is now Toronto Harbour; their location ids
-- resolve to Union: Catalog/Locations.ALIASES).
local LEGACY = Layout.LEGACY_SOUTH_ACTIVE
local STATIONS = {}
for _, st in ipairs(TorontoLayout.STATIONS) do
	-- half, rail, street: a station's own length, track depth and street line (TMU).
	table.insert(STATIONS, { name = st.name, z = st.z, tile = st.tile, tier = st.tier, half = st.half, rail = st.rail, street = st.street })
end
if LEGACY then
	table.insert(STATIONS, { name = "HARBOUR", z = -560, tile = Color3.fromRGB(110, 170, 150), tier = "major" })
	table.insert(STATIONS, { name = "CENTRAL", z = 0, tile = Color3.fromRGB(190, 160, 200), tier = "major" })
	table.insert(STATIONS, { name = "PORTLANDS", z = 962, elevated = true })
end
local SOUTH_TERMINUS = STATIONS[#STATIONS].name
Kit.SOUTH_TERMINUS = SOUTH_TERMINUS
local STATION_NAMES = {}
for _, st in ipairs(STATIONS) do
	table.insert(STATION_NAMES, st.name)
end
local LINE_START = STATIONS[1].z - STATION_HALF - 30 -- tail tunnel past Finch
-- Past the last station: the elevated terminal's buffer, or a short tail tunnel
-- like Finch's.
local LINE_END = STATIONS[#STATIONS].elevated and STATIONS[#STATIONS].z + PORT_HALF + 4 or STATIONS[#STATIONS].z + STATION_HALF + 30

-- A station's half-length (TorontoLayout can set its own: TMU's platforms
-- are their real length).
local function halfOf(s)
	return s.half or (s.elevated and PORT_HALF or STATION_HALF)
end

-- TMU (Dundas) station, side platforms with a concourse beside each
-- (docs/TMU_STATION_PLAN.md). Offsets from LINE_X: the platforms run from the
-- track's edge (TRACK + 6.5) to their outer wall (centre at WALL); each
-- concourse is a corridor centred at CONC, CONC_HALF wide either side of it,
-- whose inner wall is the platform's outer wall. ROOF: the ceiling over the
-- tracks and platforms (the street's slab above it).
local TMU_G = { WALL = 45.5, CONC = 53, CONC_HALF = 7, ROOF = -4 }

local TTC_RED = Color3.fromRGB(206, 30, 40)
local CONCRETE = Color3.fromRGB(150, 148, 142)
local DARK = Color3.fromRGB(40, 40, 44)

local state = {} -- filled by layout, used by build

-- x of a train using a crossover { zA, xA, zB, xB }: xA on the zA side, xB past zB,
-- an S-curve between.
local function crossoverX(z, cross)
	local t = math.clamp((z - cross[1]) / (cross[3] - cross[1]), 0, 1)
	t = t * t * (3 - 2 * t)
	return cross[2] + (cross[4] - cross[2]) * t
end


---------------------------------------------------------------------------
-- Track profile
---------------------------------------------------------------------------
-- Monotone cubic through (xs, ys): smooth and never overshoots.
local function monotone(xs, ys)
	local n = #xs
	local d, m = {}, {}
	for i = 1, n - 1 do
		d[i] = (ys[i + 1] - ys[i]) / (xs[i + 1] - xs[i])
	end
	m[1], m[n] = d[1], d[n - 1]
	for i = 2, n - 1 do
		m[i] = (d[i - 1] * d[i] <= 0) and 0 or (d[i - 1] + d[i]) / 2
	end
	for i = 1, n - 1 do
		if d[i] == 0 then
			m[i], m[i + 1] = 0, 0
		else
			local a, b = m[i] / d[i], m[i + 1] / d[i]
			local h = a * a + b * b
			if h > 9 then
				local t = 3 / math.sqrt(h)
				m[i], m[i + 1] = t * a * d[i], t * b * d[i]
			end
		end
	end
	return function(x)
		if x <= xs[1] then
			return ys[1]
		elseif x >= xs[n] then
			return ys[n]
		end
		local i = 1
		while xs[i + 1] < x do
			i = i + 1
		end
		local h = xs[i + 1] - xs[i]
		local t = (x - xs[i]) / h
		local t2, t3 = t * t, t * t * t
		return (2 * t3 - 3 * t2 + 1) * ys[i] + (t3 - 2 * t2 + t) * h * m[i] + (-2 * t3 + 3 * t2) * ys[i + 1] + (t3 - t2) * h * m[i + 1]
	end
end

-- z of every road crossing the line's corridor between z0 and z1, padded by the
-- road's half-width plus sidewalk.
local function crossings(z0, z1)
	local found = {}
	for _, road in ipairs(Roads.list) do
		for i = 1, #road.points - 1 do
			local a, b = road.points[i], road.points[i + 1]
			if (a.X - LINE_X) * (b.X - LINE_X) <= 0 and math.abs(b.X - a.X) > 0.01 then
				local t = (LINE_X - a.X) / (b.X - a.X)
				local z = a.Y + (b.Y - a.Y) * t
				if z > z0 and z < z1 then
					table.insert(found, { z = z, pad = road.width / 2 + road.walk })
				end
			end
		end
	end
	return found
end

---------------------------------------------------------------------------
-- Layout: profile, holes in the ground, reserved land
---------------------------------------------------------------------------
-- Street entrances (see StationKit.entrance): a glass-and-steel entrance building
-- on a lot right behind a sidewalk, with stairs, an up escalator and an elevator
-- down to a lobby, then a passage to the ticket hall. sz = +1: you walk in from
-- the -z side and go down toward +z; sz = -1 is the mirror image.
-- In entrance coordinates the whole thing covers dz -26..41.5, x -23..23.
local ENTRANCE_W, ENTRANCE_D, ENTRANCE_MID = 46, 68, 7.75
local LOBBY_MID = 30 -- the passage leaves the lobby here (dz)
local HALL_HALF, HALL_LEN, FARE_AT = 36, 90, 36 -- ticket hall: half-width, length, fare line
local SPINE_OFF = HALL_HALF + 12 -- side passage runs alongside the hall at LINE_X +- this
local HALL_DOOR = 18 -- side doorways into the hall are this far in from its north end

-- When the side you walk in from touches a sidewalk across the full width, returns
-- how far out the sidewalk starts; otherwise nil.
local function frontsSidewalk(c, sz)
	local reach = 0
	for _, dx in ipairs({ -16, -6, 6, 16 }) do
		local found = nil
		for d = 27, 37, 2 do
			local cell = Util.get(c.X + dx, c.Y - sz * d)
			if cell == Util.WALK then
				found = d
				break
			elseif cell ~= Util.FREE then
				return nil
			end
		end
		if not found then
			return nil
		end
		reach = math.max(reach, found)
	end
	return reach
end

-- Keeps the ground between the entrance and the sidewalk clear of buildings.
local function claimApron(c, sz)
	for dx = -22, 22, 2 do
		for d = 25, 37, 2 do
			if Util.get(c.X + dx, c.Y - sz * d) == Util.FREE then
				Util.set(c.X + dx, c.Y - sz * d, Util.BUILT)
			end
		end
	end
end

-- The lobby behind an entrance's stairs house (dz 10.5..41.5) is underground, so
-- it may run on under a sidewalk or road when the block is too shallow for the
-- whole 68-stud lot (downtown blocks are 41-62 deep). Only reserved land (Eaton
-- Centre, highway decks) and other entrances' lots are refused. Returns true if
-- that part is clear.
local HOUSE_D = 36.5 -- dz -26..10.5: canopy, landing and the stairs house
local underClaims = {} -- full 68-stud rectangles of entrances placed so far
local function lotRect(c, sz)
	local a, b = c.Y - 26 * sz, c.Y + 42 * sz
	return { c.X - 23, c.X + 23, math.min(a, b), math.max(a, b) }
end
local function lobbyClear(c, sz)
	local r = lotRect(c, sz)
	for _, o in ipairs(underClaims) do
		if r[1] < o[2] and r[2] > o[1] and r[3] < o[4] and r[4] > o[3] then
			return false
		end
	end
	for dx = -22, 22, 4 do
		for d = 12, 40, 4 do
			if Util.get(c.X + dx, c.Y + sz * d) == Util.RESERVED then
				return false
			end
		end
	end
	return true
end

-- Up to two entrances per station (one each side of the line where possible),
-- close to the ticket hall at the station's north end. A side with no lot deep
-- enough for the whole entrance takes one whose stairs house fits, with the
-- lobby running on underground (lobbyClear); only then, so stations with room
-- keep their spots. A passage either comes in
-- through the hall's side wall (before the fare line) or, for an entrance further
-- north, along the line into the hall's north wall.
local function findEntrances(station)
	local cz0 = station.z - STATION_HALF
	local target = Vector2.new(LINE_X, cz0 + 15)
	local fwd, right = Vector2.new(0, -1), Vector2.new(1, 0)
	local best = {} -- side -> { c, sz, dist, reach }
	-- How a passage from a lobby at passZ reaches the hall: straight into its side
	-- wall, along the line into its north wall, or (from anywhere else) along a
	-- side passage that runs beside the hall to a side doorway.
	local function routeFor(x, passZ)
		if passZ >= cz0 + 11 and passZ <= cz0 + FARE_AT - 11 then
			return "inside", 0
		elseif passZ <= cz0 - 14 then
			return "north", 0
		elseif math.abs(x - LINE_X) >= SPINE_OFF + 11 + 23 + 4 then
			return "spine", 30
		end
		return nil, 0
	end
	local function search(shallow)
		for x = target.X - 360, target.X + 360, 4 do
			if math.abs(x - LINE_X) >= HALL_HALF + 28 then
				local side = x < LINE_X and -1 or 1
				if not (shallow and best[side]) then
					for z = target.Y - 300, target.Y + 320, 4 do
						for _, sz in ipairs({ 1, -1 }) do
							local route, penalty = routeFor(x, z + LOBBY_MID * sz)
							if route then
								local c = Vector2.new(x, z)
								local dist = (c - target).Magnitude + penalty
								local current = best[side]
								if not current or (current.shallow == shallow and dist < current.dist) then
									local reach = frontsSidewalk(c, sz)
									local ok
									if not reach then
										ok = false
									elseif shallow then
										ok = Util.rectFree(c + Vector2.new(0, -7.75 * sz), fwd, right, ENTRANCE_W, HOUSE_D) and lobbyClear(c, sz)
									else
										ok = Util.rectFree(c + Vector2.new(0, ENTRANCE_MID * sz), fwd, right, ENTRANCE_W, ENTRANCE_D) and lobbyClear(c, sz)
									end
									if ok then
										best[side] = { c = c, sz = sz, dist = dist, reach = reach, route = route, shallow = shallow }
									end
								end
							end
						end
					end
				end
			end
		end
	end
	search(false)
	if not (best[-1] and best[1]) then
		search(true)
	end
	local found = {}
	local northTaken = false -- only one passage can come in along the line from the north
	for _, side in ipairs({ -1, 1 }) do
		local b = best[side]
		local north = b and b.route == "north"
		local enough = station.tier == "minor" and #found >= 1
		if b and b.dist < 480 and not (north and northTaken) and not enough then
			local centre = b.c + Vector2.new(0, ENTRANCE_MID * b.sz)
			local house = b.c + Vector2.new(0, -7.75 * b.sz)
			-- The other side's pick may overlap this one: check again before claiming.
			local free
			if b.shallow then
				free = Util.rectFree(house, fwd, right, ENTRANCE_W, HOUSE_D) and lobbyClear(b.c, b.sz)
			else
				free = Util.rectFree(centre, fwd, right, ENTRANCE_W, ENTRANCE_D) and lobbyClear(b.c, b.sz)
			end
			if free then
				northTaken = northTaken or north
				if b.shallow then
					-- The stairs house's lot; over the lobby, only open ground is
					-- kept clear (sidewalks and roads stay as they are).
					Util.rectMark(house, fwd, right, ENTRANCE_W, HOUSE_D, Util.BUILT)
					for dx = -22, 22, 2 do
						for d = 11, 41, 2 do
							if Util.get(b.c.X + dx, b.c.Y + b.sz * d) == Util.FREE then
								Util.set(b.c.X + dx, b.c.Y + b.sz * d, Util.BUILT)
							end
						end
					end
				else
					Util.rectMark(centre, fwd, right, ENTRANCE_W, ENTRANCE_D, Util.BUILT)
				end
				claimApron(b.c, b.sz)
				table.insert(underClaims, lotRect(b.c, b.sz))
				table.insert(found, b)
			end
		end
	end
	return found
end

-- Stations whose street entrances are placed where the real ones are
-- (TorontoLayout.FIXED_ENTRANCES) instead of searched for. A "direct" entrance's
-- lobby lies on the line of the station's side passage, which carries on from
-- the far end of the lobby to the hall's side doorway.
local function fixedEntrances(station, list)
	local fwd, right = Vector2.new(0, -1), Vector2.new(1, 0)
	local found = {}
	for _, f in ipairs(list) do
		local c = Vector2.new(f.x, f.z)
		local house = c + Vector2.new(0, -7.75 * f.sz)
		Util.rectMark(house, fwd, right, ENTRANCE_W, HOUSE_D, Util.BUILT)
		claimApron(c, f.sz)
		table.insert(underClaims, lotRect(c, f.sz))
		table.insert(found, {
			c = c, sz = f.sz, reach = 27, route = "spine", shallow = true,
			direct = f.direct, style = f.style, name = f.name,
		})
	end
	return found
end

-- Line 1 ending underground at Union: level all the way, and the southbound trains
-- cross to the east track in the gap between King's and Union's platforms (only
-- about 80 studs, so this crossover is shorter and sharper than Finch's).
local function layoutUnionTerminal()
	-- Level, except where a station sets its own depth (TMU, one level under
	-- the street): the track ramps up to it between the stations either side
	-- (from 20 past the one before to 10 short of its platforms) and back down.
	local xs, ys = { LINE_START }, { RAIL }
	for i, s in ipairs(STATIONS) do
		if s.rail and i > 1 and i < #STATIONS then
			local prev, nxt = STATIONS[i - 1], STATIONS[i + 1]
			for _, pt in ipairs({
				{ prev.z + halfOf(prev) + 20, RAIL }, { s.z - halfOf(s) - 10, s.rail },
				{ s.z + halfOf(s) + 10, s.rail }, { nxt.z - halfOf(nxt) - 20, RAIL },
			}) do
				table.insert(xs, pt[1])
				table.insert(ys, pt[2])
			end
			print(string.format("[Transit] %s: track at y %.0f, ramps of %.0f and %.0f studs (%.1f%% and %.1f%% average)", s.name, s.rail,
				xs[#xs - 2] - xs[#xs - 3], xs[#xs] - xs[#xs - 1],
				100 * (s.rail - RAIL) / (xs[#xs - 2] - xs[#xs - 3]), 100 * (s.rail - RAIL) / (xs[#xs] - xs[#xs - 1])))
		end
	end
	table.insert(xs, LINE_END)
	table.insert(ys, RAIL)
	state.railAt = monotone(xs, ys)
	local finchSouth = STATIONS[1].z + STATION_HALF + 20
	state.finchCross = { finchSouth + 160, LINE_X + TRACK, finchSouth, LINE_X - TRACK }
	local last, prev = STATIONS[#STATIONS], STATIONS[#STATIONS - 1]
	local zB = last.z - STATION_HALF - 4
	local zA = math.max(prev.z + STATION_HALF + 4, zB - 160)
	state.portCross = { zA, LINE_X - TRACK, zB, LINE_X + TRACK }
	if zB - zA < 120 then
		print(string.format("[Transit] %s crossover is %d studs long (between the %s and %s platforms)", last.name, zB - zA, prev.name, last.name))
	end
	state.lastUnder = LINE_END + 125 -- no climb: the tunnel runs to the end
	state.surfaceZ = LINE_END
end

-- TMU (Dundas): the room for its platforms and both concourses, the Sankofa
-- Square stairs (its fixed entrance), the north-west corner's stairwell and
-- the Eaton Centre passage. Levels, routes and sources: docs/TMU_STATION_PLAN.md.
--   Concourses (unpaid): corridors beside the platforms' outer walls, from the
--   north sidewalk's building line (street - 32) to the Eaton Centre's wall
--   line (street + 31.5). Each has its fare line in the platform wall at
--   street + 10 (OSM's links to the platforms at z -6301).
--   The side passages (Eaton Centre on the west, Sankofa Square on the east)
--   come in through the concourses' outer walls at street + 12 .. + 31.5.
local function layoutTMU(station, hole)
	local G = TMU_G
	local zc, half = station.z, halfOf(station)
	local rail = state.railAt(zc)
	local D = station.street or (zc + 81) -- Dundas St's centre line at Yonge
	local z0, z1 = zc - half, zc + half
	hole(V3(LINE_X - G.WALL - 0.5, rail - 2, z0 - 1), V3(LINE_X + G.WALL + 0.5, G.ROOF + 1, z1 + 1))
	local T = {
		rail = rail, platform = rail + FLOOR_UP, street = D,
		cN = D - 32, cS = D + 31.5, fareZ = D + 10, link = { D + 12, D + 31.5 },
		westWall = LINE_X - G.CONC - G.CONC_HALF - 0.5, eastWall = LINE_X + G.CONC + G.CONC_HALF + 0.5,
	}
	state.tmu = T
	for _, side in ipairs({ -1, 1 }) do
		local cx = LINE_X + side * G.CONC
		hole(V3(cx - G.CONC_HALF - 1.5, CONCOURSE - 1, T.cN - 1.5), V3(cx + G.CONC_HALF + 1.5, PASSAGE_TOP + 1, T.cS + 1.5))
	end
	print(string.format("[Transit] %s: platforms z=%.0f..%.0f at y %.0f (track %.0f), concourses z=%.0f..%.0f, fare lines at z=%.0f",
		station.name, z0, z1, T.platform, rail, T.cN, T.cS, T.fareZ))

	-- Sankofa Square: its lobby's side wall toward the line opens onto a short
	-- passage to the northbound concourse.
	local list = {}
	local fixed = TorontoLayout.FIXED_ENTRANCES and TorontoLayout.FIXED_ENTRANCES[station.name]
	for _, e in ipairs(fixed and fixedEntrances(station, fixed) or {}) do
		local spot, sz = e.c, e.sz
		local function zr(a, b)
			local p, q = spot.Y + a * sz, spot.Y + b * sz
			return math.min(p, q), math.max(p, q)
		end
		local a0, a1 = zr(-21.5, 11)
		hole(V3(spot.X - 23.5, CONCOURSE - 1, a0), V3(spot.X + 23.5, 2, a1))
		local b0, b1 = zr(10.5, 42.5)
		hole(V3(spot.X - 23.5, CONCOURSE - 1, b0), V3(spot.X + 23.5, -1.5, b1))
		local toward = LINE_X > spot.X and 1 or -1
		local sd = -toward
		local wallX = sd > 0 and T.eastWall or T.westWall
		local lobbyX = spot.X + toward * (Kit.ENTRANCE.HALF_W + 0.5)
		local l0, l1 = zr(19, 41.5)
		if T.link[1] < l0 or T.link[2] > l1 then
			warn(string.format("[Transit] %s: the %s lobby (z %.0f..%.0f) misses the concourse passage", station.name, e.name or "?", l0, l1))
		end
		hole(V3(math.min(wallX, lobbyX) - 1, CONCOURSE - 1, T.link[1] - 1), V3(math.max(wallX, lobbyX) + 1, PASSAGE_TOP + 1, T.link[2] + 1))
		table.insert(list, {
			spot = spot, sz = sz, reach = e.reach, toward = toward, sd = sd, route = "tmu", direct = true,
			style = e.style, name = e.name, sideGap = { T.link[1], T.link[2] }, passZ = (T.link[1] + T.link[2]) / 2,
			linkA = math.min(wallX, lobbyX), linkB = math.max(wallX, lobbyX),
		})
		print(string.format("[Transit] %s station entrance at x=%.0f, z=%.0f (%s, into the %s concourse)", station.name, spot.X, spot.Y, e.name or "fixed", sd > 0 and "northbound" or "southbound"))
	end
	state.entrances[station] = list

	-- The north-west corner's stairwell in Dundas's north sidewalk
	-- (TorontoLayout.DUNDAS_NW_STAIR): its flight comes down east into the
	-- southbound concourse's north end, through the concourse's west wall.
	local st = TorontoLayout.DUNDAS_NW_STAIR
	if st and st.z0 - 1 > T.cN and st.z1 + 1 < T.link[1] then
		st.xEnd = T.westWall
		st.xFoot = st.xEnd - 2.5
		hole(V3(st.xTop - 1, CONCOURSE - 1, st.z0 - 1.5), V3(st.xEnd + 0.5, 2, st.z1 + 1.5))
		-- No street furniture on the parapet or in the well (and a clear
		-- approach), and the sidewalk slab leaves the opening (Roads reads
		-- Util.walkHoles).
		Util.markRect(st.xTop - 8, st.xEnd + 2, st.z0 - 1, st.z1 + 0.8, Util.RESERVED)
		table.insert(Util.walkHoles, { minX = st.xTop - 0.6, maxX = st.xEnd + 0.8, minZ = st.z0 - 0.8, maxZ = st.z1 + 0.8 })
		print(string.format("[Transit] %s: north-west corner stairwell in the Dundas sidewalk, x=%.0f..%.0f, z=%.0f..%.0f", station.name, st.xTop, st.xEnd, st.z0, st.z1))
	elseif st then
		warn("[Transit] the north-west corner stairwell doesn't fit the southbound concourse; left out")
		st = nil
	end

	-- The Eaton Centre passage: north from the mall's Level 2 corner doors
	-- (TorontoLayout.EATON_LINK) under Dundas's south sidewalk, then east into
	-- the southbound concourse's south end.
	local eat = TorontoLayout.EATON_LINK
	if eat and eat.station == station.name then
		local sc = TorontoLayout.EATON_SCALE
		local L = { mallZ = TorontoLayout.EATON.maxZ - eat.u * sc, x = TorontoLayout.EATON.maxX - eat.v * sc, kind = "tmu", stair = st }
		L.northZ = T.link[1] - 0.5
		if L.mallZ < T.link[2] + 1 then
			warn(string.format("[Transit] %s: the Eaton Centre doors (z %.0f) are north of the concourse passage", station.name, L.mallZ))
		end
		hole(V3(L.x - 11, CONCOURSE - 1, T.link[1] - 1.5), V3(L.x + 11, PASSAGE_TOP + 1, L.mallZ + 1))
		hole(V3(L.x + 9, CONCOURSE - 1, T.link[1] - 1), V3(T.westWall + 1, PASSAGE_TOP + 1, T.link[2] + 1))
		eat.x = L.x -- the mall leaves its concourse wall open here
		state.links = state.links or {}
		state.links[station] = L
		print(string.format("[Transit] %s: passage to the Eaton Centre concourse at x=%.0f, doors at z=%.0f", station.name, L.x, L.mallZ))
	end
end

function Transit.layout(shared)
	if not LEGACY then
		layoutUnionTerminal()
	end
	-- 1. Vertical profile: deep until the last road it passes under, then up to the
	--    viaduct, high enough to clear the industrial north road.
	if LEGACY then
		local southZ = STATIONS[#STATIONS - 1].z + STATION_HALF -- south end of the last underground station
		local northRoadZ = Layout.INDUSTRIAL_NORTH_Z
		local lastUnder = southZ + 125
		for _, c in ipairs(crossings(southZ, northRoadZ - 30)) do
			lastUnder = math.max(lastUnder, c.z + c.pad + 2)
		end
		local clearZ = northRoadZ - 26 -- must be up at viaduct height by here
		local grade = (13 + 17) / math.max(clearZ - lastUnder, 1)
		if grade > 0.2 then
			warn(string.format("[Transit] steep climb to the viaduct: %.0f%%", grade * 100))
		end
		-- A midpoint on the straight climb keeps the grade even (no hump in the middle).
		local xs = { LINE_START, lastUnder - 120, lastUnder, (lastUnder + clearZ) / 2, clearZ, clearZ + 26, LINE_END }
		local ys = { RAIL, RAIL, -17, -2, 13, ELEVATED, ELEVATED }
		state.railAt = monotone(xs, ys)
		-- Crossovers { zA, xA, zB, xB }: northbound trains move from the east to the west
		-- track just south of Finch; southbound from west to east just before Portlands.
		local finchSouth = STATIONS[1].z + STATION_HALF + 20
		state.finchCross = { finchSouth + 160, LINE_X + TRACK, finchSouth, LINE_X - TRACK }
		local portNorth = STATIONS[#STATIONS].z - PORT_HALF - 15
		state.portCross = { portNorth - 160, LINE_X - TRACK, portNorth, LINE_X + TRACK }
		local railAt = state.railAt

		-- Where the track comes out of the ground.
		local surfaceZ = clearZ
		for z = lastUnder, clearZ, 2 do
			if railAt(z) >= 0 then
				surfaceZ = z
				break
			end
		end
		state.surfaceZ = surfaceZ
		state.lastUnder = lastUnder
	end
	local railAt = state.railAt
	local lastUnder, surfaceZ = state.lastUnder, state.surfaceZ

	local holes = {}
	local function hole(min, max)
		Util.carve(min, max)
		table.insert(holes, { min = min, max = max })
	end

	-- 2. Tunnel corridor (deep part), stations, concourses, stairwells.
	hole(V3(LINE_X - HALF - 1, RAIL - 2, LINE_START - 5), V3(LINE_X + HALF + 1, RAIL + TUNNEL_TOP + 1, LEGACY and lastUnder - 120 or LINE_END + 2))
	-- Where the track rises above its usual depth (TMU's ramps), the tunnel's
	-- room follows it, 60 studs at a time.
	if not LEGACY then
		for z = LINE_START, LINE_END, 60 do
			local lo, hi = math.huge, -math.huge
			for dz = 0, 60, 10 do
				local y = railAt(z + dz)
				lo, hi = math.min(lo, y), math.max(hi, y)
			end
			if hi > RAIL + 0.05 then
				hole(V3(LINE_X - HALF - 1, lo - 2, z), V3(LINE_X + HALF + 1, hi + TUNNEL_TOP + 1, z + 60))
			end
		end
	end
	for z = lastUnder - 120, LEGACY and surfaceZ or lastUnder - 130, 10 do
		local top = math.max(railAt(z), railAt(z + 10)) + TUNNEL_TOP + 1
		if railAt(z + 10) + TUNNEL_TOP > -1 then
			top = 2 -- open cut: through to the surface
		end
		hole(V3(LINE_X - HALF - 1, math.min(railAt(z), railAt(z + 10)) - 2, z), V3(LINE_X + HALF + 1, top, z + 10))
	end

	state.entrances = {}
	for _, station in ipairs(STATIONS) do
		if station.name == "DUNDAS" then
			layoutTMU(station, hole)
		elseif not station.elevated then
			local zc = station.z
			hole(V3(LINE_X - HALF - 1, RAIL - 2, zc - STATION_HALF - 1), V3(LINE_X + HALF + 1, STATION_TOP + 1, zc + STATION_HALF + 1))
			-- Ticket hall over the north end of the platform.
			local cz0, cz1 = zc - STATION_HALF, zc - STATION_HALF + HALL_LEN
			hole(V3(LINE_X - HALL_HALF - 1.5, CONCOURSE - 1, cz0 - 1.5), V3(LINE_X + HALL_HALF + 1.5, CONCOURSE_TOP + 0.5, cz1 + 1.5))
			-- Street entrances, and the passages from their lobbies to the hall.
			local list = {}
			local fixed = TorontoLayout.FIXED_ENTRANCES and TorontoLayout.FIXED_ENTRANCES[station.name]
			for _, e in ipairs(fixed and fixedEntrances(station, fixed) or findEntrances(station)) do
				local spot, sz = e.c, e.sz
				local function zr(a, b)
					local p, q = spot.Y + a * sz, spot.Y + b * sz
					return math.min(p, q), math.max(p, q)
				end
				local toward = LINE_X > spot.X and 1 or -1
				local passZ = spot.Y + LOBBY_MID * sz
				local route = e.route
				local inside = route == "inside"
				local sd = -toward -- which side of the line the entrance is on
				local spineX = LINE_X + sd * SPINE_OFF
				local hallZ = cz0 + HALL_DOOR
				if e.direct then
					-- The side passage leaves through the lobby's far wall, and comes
					-- in at the hall's north end (south of it at Dundas are the lifts).
					spineX, passZ, hallZ = spot.X, spot.Y + 42 * sz, cz0 + 10
				end
				-- Entrance: open down to the stairs under the building, roofed beyond.
				local a0, a1 = zr(-21.5, 11)
				hole(V3(spot.X - 23.5, CONCOURSE - 1, a0), V3(spot.X + 23.5, 2, a1))
				local b0, b1 = zr(10.5, 42.5)
				hole(V3(spot.X - 23.5, CONCOURSE - 1, b0), V3(spot.X + 23.5, -1.5, b1))
				-- Passage along x from the lobby wall.
				local xa = spot.X + toward * 23
				local xb
				if e.direct then
					xa, xb = spot.X, spot.X
				elseif route == "inside" then
					xb = LINE_X - toward * (HALL_HALF + 1)
				elseif route == "north" then
					xb = LINE_X + toward * 11
				else
					xb = spineX + sd * 11
				end
				if not e.direct then
					hole(V3(math.min(xa, xb), CONCOURSE - 1, passZ - 11), V3(math.max(xa, xb), PASSAGE_TOP + 1, passZ + 11))
				end
				if route == "north" then
					hole(V3(LINE_X - 11, CONCOURSE - 1, passZ), V3(LINE_X + 11, PASSAGE_TOP + 1, cz0))
				elseif route == "spine" then
					hole(V3(spineX - 11, CONCOURSE - 1, math.min(passZ, hallZ) - 11), V3(spineX + 11, PASSAGE_TOP + 1, math.max(passZ, hallZ) + 11))
				end
				table.insert(list, { spot = spot, sz = sz, reach = e.reach, passZ = passZ, toward = toward, inside = inside, route = route, xa = xa, xb = xb, sd = sd, spineX = spineX, hallZ = hallZ, direct = e.direct, style = e.style, endGap = e.direct and { spot.X - 10, spot.X + 10 } or nil })
				print(string.format("[Transit] %s station entrance at x=%.0f, z=%.0f (%s%s%s)", station.name, spot.X, spot.Y, route, e.shallow and ", lobby under the street" or "", e.name and (", " .. e.name) or ""))
			end
			if #list == 0 then
				warn("[Transit] no space for a street entrance at " .. station.name)
			end
			state.entrances[station] = list
		end
	end
	state.holes = holes

	-- 3. Keep buildings off the open cut, viaduct and the elevated station.
	if LEGACY then
		Util.markSegment(Vector2.new(LINE_X, state.lastUnder - 10), Vector2.new(LINE_X, LINE_END + 30), HALF + 4, Util.RESERVED, nil, true)
		local port = STATIONS[#STATIONS]
		Util.markSegment(Vector2.new(LINE_X, port.z + PORT_HALF), Vector2.new(LINE_X, port.z + PORT_HALF + 26), 8, Util.RESERVED, nil, true)
	end
end

---------------------------------------------------------------------------
-- Building helpers
---------------------------------------------------------------------------
local span, stairs, light, nameSign, marker = Kit.span, Kit.stairs, Kit.light, Kit.nameSign, Kit.marker

---------------------------------------------------------------------------
-- Tunnel, open cut and viaduct
---------------------------------------------------------------------------
local function inStation(z)
	for _, s in ipairs(STATIONS) do
		if math.abs(z - s.z) < halfOf(s) then
			return s
		end
	end
	return nil
end

-- True inside either crossover (no centre columns there: trains pass through).
local function inCrossover(z)
	for _, c in ipairs({ state.finchCross, state.portCross }) do
		if z > math.min(c[1], c[3]) - 12 and z < math.max(c[1], c[3]) + 12 then
			return true
		end
	end
	return false
end

-- Diagonal track for a crossover (ballast and rails along the S-curve).
local function buildCrossover(folder, cross)
	local railAt = state.railAt
	local z0, z1 = math.min(cross[1], cross[3]), math.max(cross[1], cross[3])
	local z = z0
	while z < z1 do
		local z2 = math.min(z + 8, z1)
		local a = V3(crossoverX(z, cross), railAt(z), z)
		local b = V3(crossoverX(z2, cross), railAt(z2), z2)
		span(folder, a, b, 8.4, 0.3, 0.17, Color3.fromRGB(70, 64, 58), M.Slate, false)
		for _, r in ipairs({ -3, 3 }) do
			span(folder, a + V3(r, 0, 0), b + V3(r, 0, 0), 0.35, 0.4, 0.77, Color3.fromRGB(150, 150, 156), M.Metal, false)
		end
		z = z2
	end
end

-- Joined runs. Lengthwise pieces (track bed, ballast, rails, tunnel walls,
-- walkways, roof) come one 20-stud step at a time. A piece that carries straight
-- on from the last one in its lane, with the same cross-section, colour and
-- material, is joined to it, so a straight stretch is one part, not one per
-- step. Each piece is `pad` longer than its segment (pad / 2 past each end), and
-- so is the joined part, so it fills exactly the space the pieces did. Bends,
-- changes of slope and gaps start a new part, and no part grows past Roblox's
-- 2048-stud limit on any axis.
local MAX_PART = 2048
local JOIN_EPS = 1e-3

local function newRuns(pad)
	local open, order = {}, {}
	local function emit(run)
		local length = (run.b - run.a).Magnitude
		local cf = CFrame.lookAt((run.a + run.b) / 2, run.b) * run.offset
		local size = V3(run.sx, run.sy, length + pad)
		local p
		if run.solid then
			p = Util.solid(run.folder, size, cf, run.colour, run.material)
		else
			p = Util.deco(run.folder, size, cf, run.colour, run.material)
		end
		if run.finish then
			run.finish(p)
		end
	end
	local runs = {}
	-- A box along a -> b (its centre line), sx wide and sy thick, placed at
	-- lookAt(mid, b) * offset. `finish` (optional) is called on the finished part.
	function runs.add(key, folder, a, b, sx, sy, offset, colour, material, solid, finish)
		local length = (b - a).Magnitude
		if length < 0.05 then
			return
		end
		local run = open[key]
		if run then
			if run.folder == folder and run.sx == sx and run.sy == sy and run.offset == offset and run.colour == colour and run.material == material and run.solid == solid then
				local t0 = (a - run.a):Dot(run.dir)
				local t1 = (b - run.a):Dot(run.dir)
				if t0 > -JOIN_EPS and t0 < run.len + JOIN_EPS and t1 > run.len and t1 + pad <= MAX_PART
					and (run.a + run.dir * t0 - a).Magnitude < JOIN_EPS
					and (run.a + run.dir * t1 - b).Magnitude < JOIN_EPS then
					run.b, run.len = b, t1
					return
				end
			end
			emit(run)
		else
			table.insert(order, key)
		end
		open[key] = { folder = folder, a = a, b = b, dir = (b - a) / length, len = length, sx = sx, sy = sy, offset = offset, colour = colour, material = material, solid = solid, finish = finish }
	end
	-- Makes the parts still open (call once the pieces are all added).
	function runs.flush()
		for _, key in ipairs(order) do
			emit(open[key])
		end
		table.clear(open)
		table.clear(order)
	end
	return runs
end

local function buildLine(folder)
	local railAt = state.railAt
	local step = 20
	local z = LINE_START
	local n = 0
	local BALLAST = Color3.fromRGB(70, 64, 58)
	local SLEEPER = Color3.fromRGB(96, 92, 86)
	local RAIL_STEEL = Color3.fromRGB(150, 150, 156)
	local BED = Color3.fromRGB(90, 88, 84)
	local POWER_RAIL = Color3.fromRGB(110, 110, 114)
	local COVER_BOARD = Color3.fromRGB(214, 176, 60)
	local WALKWAY = Color3.fromRGB(120, 118, 112)
	local HANDRAIL = Color3.fromRGB(230, 190, 40)
	local TRAY = Color3.fromRGB(46, 46, 50)
	-- Lengthwise pieces go through `runs` (joined along straight stretches; same
	-- 0.2 overlap as Kit.span). Offsets are made once so equal pieces compare equal.
	local runs = newRuns(0.2)
	local lifts = {}
	local function lift(h)
		local cf = lifts[h]
		if not cf then
			cf = CFrame.new(0, h, 0)
			lifts[h] = cf
		end
		return cf
	end
	local chamfer = {}
	local wallTexture = {}
	for _, side in ipairs({ -1, 1 }) do
		chamfer[side] = CFrame.new(side * (HALF - 2), TUNNEL_TOP - 2, 0) * CFrame.Angles(0, 0, side * math.rad(45))
		local face = side < 0 and Enum.NormalId.Right or Enum.NormalId.Left
		wallTexture[side] = function(w)
			Util.texture(w, face, "concrete_stained", 14, 14)
		end
	end
	local zone = nil
	while z < LINE_END - 0.1 do
		local z2 = math.min(z + step, LINE_END)
		local ya, yb = railAt(z), railAt(z2)
		local a, b = V3(LINE_X, ya, z), V3(LINE_X, yb, z2)
		local dir = (b - a).Unit
		local midZ = (z + z2) / 2
		local midY = (ya + yb) / 2
		local station = inStation(midZ)
		local elevated = math.min(ya, yb) >= 0
		n = n + 1
		-- Runs stop at every station box, crossover, portal and change of section,
		-- so pieces stay split where the structure around them changes.
		local here = (station and station.name or "")
			.. (inCrossover(midZ) and "|x" or "|")
			.. (elevated and "|e" or (math.max(ya, yb) + TUNNEL_TOP <= -1 and "|c" or "|o"))
		if here ~= zone then
			runs.flush()
			zone = here
		end

		-- Track bed (viaduct deck with parapets and columns when elevated).
		if elevated then
			runs.add("deck", folder, a, b, HALF * 2 + 2, 1.6, lift(-0.8), CONCRETE, M.Concrete, true)
			for _, side in ipairs({ -1, 1 }) do
				runs.add("parapet" .. side, folder, a + V3(side * (HALF + 0.4), 0, 0), b + V3(side * (HALF + 0.4), 0, 0), 0.8, 3.6, lift(1.8), CONCRETE, M.Concrete, true)
			end
			if n % 2 == 0 then
				for _, side in ipairs({ -1, 1 }) do
					local cx = LINE_X + side * (HALF - 4)
					local cell = Util.get(cx, midZ)
					if cell ~= Util.ROAD and cell ~= Util.WALK and midY > 3 then
						Util.solid(folder, V3(4, midY - 1.6, 4), CFrame.new(cx, (midY - 1.6) / 2, midZ), CONCRETE, M.Concrete)
					end
				end
				if midY > 3 then
					Util.deco(folder, V3(HALF * 2, 2.5, 4), CFrame.new(LINE_X, midY - 2.8, midZ), CONCRETE, M.Concrete)
				end
			end
		else
			runs.add("bed", folder, a, b, HALF * 2, 1, lift(-0.5), BED, M.Concrete, true)
		end

		-- Each track: ballast, sleepers, two running rails and the power rail on
		-- the outer side (with its yellow cover board).
		local sleeperEvery = station and 4 or 20 / 3
		for _, t in ipairs({ -TRACK, TRACK }) do
			runs.add("ballast" .. t, folder, a + V3(t, 0, 0), b + V3(t, 0, 0), 8.4, 0.3, lift(0.15), BALLAST, M.Slate, false)
			for _, r in ipairs({ -3, 3 }) do
				runs.add("rail" .. t .. ":" .. r, folder, a + V3(t + r, 0, 0), b + V3(t + r, 0, 0), 0.35, 0.4, lift(0.75), RAIL_STEEL, M.Metal, false)
			end
			local outer = t > 0 and 1 or -1
			runs.add("power" .. t, folder, a + V3(t + outer * 5, 0, 0), b + V3(t + outer * 5, 0, 0), 0.5, 0.5, lift(0.65), POWER_RAIL, M.Metal, false)
			runs.add("cover" .. t, folder, a + V3(t + outer * 5, 0, 0), b + V3(t + outer * 5, 0, 0), 1.1, 0.12, lift(1.0), COVER_BOARD, M.SmoothPlastic, false)
			local s = sleeperEvery / 2
			while s < step do
				local p = a + dir * s + V3(t, 0, 0)
				local sleeper = Util.deco(folder, V3(8.4, 0.4, 1.1), CFrame.lookAt(p, p + dir) * CFrame.new(0, 0.45, 0), SLEEPER, M.Concrete)
				sleeper.CastShadow = false
				s = s + sleeperEvery
			end
		end

		if not elevated and not station then
			local covered = math.max(ya, yb) + TUNNEL_TOP <= -1
			if covered then
				for _, side in ipairs({ -1, 1 }) do
					-- Walls (textured once joined), chamfered top corners, wall lamps.
					runs.add("wall" .. side, folder, a + V3(side * (HALF + 0.5), 0, 0), b + V3(side * (HALF + 0.5), 0, 0), 1, TUNNEL_TOP, lift(TUNNEL_TOP / 2), CONCRETE, M.Concrete, true, wallTexture[side])
					runs.add("chamfer" .. side, folder, a, b, 6, 1, chamfer[side], CONCRETE, M.Concrete, false)
					if n % 2 == 0 then
						local lamp = Util.deco(folder, V3(0.4, 0.6, 1.6), CFrame.new(LINE_X + side * (HALF - 0.1), midY + 12, midZ), Color3.fromRGB(255, 236, 200), M.Neon)
						lamp.CastShadow = false
					end
					-- Maintenance walkway along the wall, with a handrail.
					runs.add("walkway" .. side, folder, a + V3(side * (HALF - 2.25), 0, 0), b + V3(side * (HALF - 2.25), 0, 0), 4.5, 1.6, lift(0.8), WALKWAY, M.Concrete, true)
					runs.add("handrail" .. side, folder, a + V3(side * (HALF - 4.4), 0, 0), b + V3(side * (HALF - 4.4), 0, 0), 0.2, 0.2, lift(5.6), HANDRAIL, M.Metal, false)
					if n % 2 == 1 then
						local post = a + dir * 2 + V3(side * (HALF - 4.4), 0, 0)
						Util.deco(folder, V3(0.2, 4, 0.2), CFrame.new(post + V3(0, 3.6, 0)), HANDRAIL, M.Metal)
					end
					-- Cable trays.
					for _, h in ipairs({ 10, 11.2 }) do
						runs.add("tray" .. side .. ":" .. h, folder, a + V3(side * (HALF - 0.35), 0, 0), b + V3(side * (HALF - 0.35), 0, 0), 0.6, 0.25, lift(h), TRAY, M.Metal, false)
					end
				end
				runs.add("roof", folder, a, b, HALF * 2 + 2, 1, lift(TUNNEL_TOP + 0.5), CONCRETE, M.Concrete, true)
				-- Columns between the tracks.
				if n % 2 == 1 and not inCrossover(midZ) then
					Util.solid(folder, V3(2, TUNNEL_TOP, 2), CFrame.new(LINE_X, midY + TUNNEL_TOP / 2, midZ), CONCRETE, M.Concrete)
				end
			else
				-- Open cut: retaining walls up to street level with a fence on top.
				for _, side in ipairs({ -1, 1 }) do
					local h = 1.2 - math.min(ya, yb)
					local cx = LINE_X + side * (HALF + 0.5)
					Util.solid(folder, V3(1, h, step + 0.2), CFrame.new(cx, 1.2 - h / 2, midZ), CONCRETE, M.Concrete)
					local fence = Util.solid(folder, V3(0.2, 4, step + 0.2), CFrame.new(cx, 3.2, midZ), Color3.fromRGB(90, 96, 92), M.DiamondPlate)
					fence.Transparency = 0.4
				end
			end
		end
		z = z2
	end
	runs.flush()
	-- Buffer stops at both ends.
	for _, t in ipairs({ -TRACK, TRACK }) do
		for _, info in ipairs({ { LINE_START + 2, railAt(LINE_START) }, { LINE_END - 2, railAt(LINE_END) } }) do
			Util.solid(folder, V3(5, 3, 1.5), CFrame.new(LINE_X + t, info[2] + 1.5, info[1]), Color3.fromRGB(230, 190, 30), M.Metal)
			local lamp = Util.deco(folder, V3(0.8, 0.8, 0.2), CFrame.new(LINE_X + t, info[2] + 3.4, info[1] + (info[1] < 0 and 0.85 or -0.85)), Color3.fromRGB(255, 40, 30), M.Neon)
			lamp.CastShadow = false
		end
	end
	buildCrossover(folder, state.finchCross)
	buildCrossover(folder, state.portCross)
	-- End walls of the tunnel (and of the tail past Union, when the line ends there).
	Util.solid(folder, V3(HALF * 2 + 2, TUNNEL_TOP + 2, 1), CFrame.new(LINE_X, RAIL + TUNNEL_TOP / 2, LINE_START - 1), CONCRETE, M.Concrete)
	if not STATIONS[#STATIONS].elevated then
		Util.solid(folder, V3(HALF * 2 + 2, TUNNEL_TOP + 2, 1), CFrame.new(LINE_X, RAIL + TUNNEL_TOP / 2, LINE_END + 1), CONCRETE, M.Concrete)
	end
end

---------------------------------------------------------------------------
-- Underground stations
---------------------------------------------------------------------------
local function buildIslandPlatform(folder, station, rng)
	local zc = station.z
	local platformTop = RAIL + FLOOR_UP
	local z0, z1 = zc - STATION_HALF, zc + STATION_HALF
	local L = STATION_HALF * 2
	local tile = station.tile
	local cz0, cz1 = z0, z0 + HALL_LEN
	local stairZ0, stairZ1 = z0 + 50, z0 + 76
	local function inStairs(z, pad)
		return z > stairZ0 - pad and z < stairZ1 + pad
	end
	local PAINT = Color3.fromRGB(226, 224, 218)
	local bandTop = platformTop + 9 -- top of the tiled band on the track walls

	-- Track walls: concrete below the platform level, the station's tiles with its
	-- name and big ads in the band, paint above. Each wall faces one direction of
	-- travel, so it carries that direction's header.
	for _, side in ipairs({ -1, 1 }) do
		local x = LINE_X + side * (HALF + 0.5)
		Util.solid(folder, V3(1, FLOOR_UP, L), CFrame.new(x, RAIL + FLOOR_UP / 2, zc), CONCRETE, M.Concrete)
		local band = Util.solid(folder, V3(1, bandTop - platformTop, L), CFrame.new(x, (platformTop + bandTop) / 2, zc), tile, M.CeramicTiles)
		band.Name = "StationWall"
		Util.solid(folder, V3(1, STATION_TOP - bandTop, L), CFrame.new(x, (bandTop + STATION_TOP) / 2, zc), PAINT, M.SmoothPlastic)
		local inner = LINE_X + side * HALF
		Util.deco(folder, V3(0.2, 0.5, L), CFrame.new(inner - side * 0.1, bandTop, zc), Util.shade(tile, 0.55), M.SmoothPlastic)
		local facing = V3(-side, 0, 0)
		local header = side > 0 and "LINE 1  ·  NORTHBOUND TO FINCH  ·  PLATFORM 2" or ("LINE 1  ·  SOUTHBOUND TO " .. SOUTH_TERMINUS .. "  ·  PLATFORM 1")
		if station == STATIONS[1] and side > 0 then
			header = "NO SERVICE  ·  TRAINS LEAVE FROM PLATFORM 1"
		end
		for k = -2, 2 do
			local nz = zc + k * 40
			local p = V3(inner - side * 0.06, platformTop + 5.2, nz)
			nameSign(folder, CFrame.lookAt(p, p + facing), V3(26, 4.6, 0.1), station.name, Util.shade(tile, 1.18), Color3.fromRGB(20, 20, 24))
			local h = V3(inner - side * 0.06, bandTop + 1.4, nz)
			nameSign(folder, CFrame.lookAt(h, h + facing), V3(28, 2, 0.1), header, Color3.fromRGB(22, 22, 26))
			if k < 2 then
				local ap = V3(inner - side * 0.05, platformTop + 4.9, nz + 20)
				if k == 0 then
					Kit.mapBoard(folder, CFrame.lookAt(ap, ap + facing), 17, 7, "LINE 1 YONGE", STATION_NAMES, station.name)
				else
					Kit.adPanel(folder, CFrame.lookAt(ap, ap + facing), 17, 7, rng)
				end
			end
		end
	end

	-- Ceiling. Under the ticket hall its floor is the roof; a lower finish layer
	-- hides it, open over the stairs up to the hall. Beams across, light rows over
	-- the platform edges and dimmer ones over the tracks.
	local ceilY = STATION_TOP + 0.5
	local CEIL = Color3.fromRGB(226, 226, 222)
	Util.solid(folder, V3(HALF * 2 + 2, 1, z1 - cz1), CFrame.new(LINE_X, ceilY, (cz1 + z1) / 2), CEIL, M.SmoothPlastic)
	local finishY = STATION_TOP - 0.3
	for _, side in ipairs({ -1, 1 }) do
		Util.deco(folder, V3(HALF - 12, 0.4, cz1 - z0), CFrame.new(LINE_X + side * (12 + (HALF - 12) / 2), finishY, (z0 + cz1) / 2), CEIL, M.SmoothPlastic)
	end
	Util.deco(folder, V3(24, 0.4, stairZ0 - z0), CFrame.new(LINE_X, finishY, (z0 + stairZ0) / 2), CEIL, M.SmoothPlastic)
	Util.deco(folder, V3(24, 0.4, 6), CFrame.new(LINE_X, finishY, cz1 - 3), CEIL, M.SmoothPlastic)
	for z = z0 + 10, z1 - 5, 20 do
		if not inStairs(z, 2) then
			Util.deco(folder, V3(HALF * 2, 1.2, 1.4), CFrame.new(LINE_X, finishY - 0.8, z), Color3.fromRGB(200, 200, 196), M.Concrete)
		end
	end
	local lit = 0
	for z = z0 + 5, z1 - 5, 20 do
		for _, x in ipairs({ -11, 11, -24, 24 }) do
			local overTrack = math.abs(x) > 16
			local strip = Util.deco(folder, V3(1.2, 0.2, 14), CFrame.new(LINE_X + x, finishY - 0.3, z + 5), overTrack and Color3.fromRGB(220, 222, 230) or Color3.fromRGB(255, 252, 244), M.Neon)
			strip.CastShadow = false
			if not overTrack then
				lit = lit + 1
				if lit % 2 == 0 then
					light(strip, Enum.NormalId.Bottom, 20, 1.1, Color3.fromRGB(255, 246, 232))
				end
			end
		end
	end

	-- Island platform: granite floor, white edge coping, yellow tactile strip.
	Util.solid(folder, V3(PLAT_HALF * 2, FLOOR_UP + 1, L - 4), CFrame.new(LINE_X, (RAIL - 1 + platformTop) / 2, zc), Color3.fromRGB(176, 174, 168), M.Granite)
	for _, side in ipairs({ -1, 1 }) do
		Util.deco(folder, V3(1, 0.08, L - 4), CFrame.new(LINE_X + side * (PLAT_HALF - 0.5), platformTop + 0.04, zc), Color3.fromRGB(236, 236, 232), M.SmoothPlastic)
		Util.deco(folder, V3(2.6, 0.08, L - 4), CFrame.new(LINE_X + side * (PLAT_HALF - 2.3), platformTop + 0.04, zc), Color3.fromRGB(250, 204, 30), M.Pebble)
		-- Dark recess under the platform edge.
		Util.deco(folder, V3(0.6, FLOOR_UP - 0.6, L - 4), CFrame.new(LINE_X + side * (PLAT_HALF + 0.05), RAIL + (FLOOR_UP - 0.6) / 2, zc), Color3.fromRGB(30, 30, 32), M.Concrete)
	end

	-- Columns in two rows, with name plates, maps, emergency points and clocks.
	local colIndex = 0
	for z = z0 + 12, z1 - 8, 20 do
		if not inStairs(z, 3) then
			for _, side in ipairs({ -1, 1 }) do
				colIndex = colIndex + 1
				local x = LINE_X + side * 8.5
				Util.solid(folder, V3(2.4, STATION_TOP - platformTop, 2.4), CFrame.new(x, (platformTop + STATION_TOP) / 2, z), Color3.fromRGB(150, 152, 156), M.Metal)
				Util.solid(folder, V3(3, 4, 3), CFrame.new(x, platformTop + 2, z), tile, M.CeramicTiles)
				local out = V3(side, 0, 0)
				local plate = V3(x + side * 1.25, platformTop + 9, z)
				nameSign(folder, CFrame.lookAt(plate, plate + out), V3(2.3, 1.3, 0.1), station.name, Color3.fromRGB(22, 22, 26))
				local inside = V3(x - side * 1.25, platformTop + 6, z)
				if colIndex % 4 == 3 then
					Kit.emergency(folder, CFrame.lookAt(inside + V3(0, -1, 0), inside + V3(0, -1, 0) - out))
				end
			end
		end
	end
	-- Benches back to back down the middle, bins, clocks.
	local benchIndex = 0
	for z = z0 + 22, z1 - 12, 20 do
		if not inStairs(z, 6) then
			benchIndex = benchIndex + 1
			for _, side in ipairs({ -1, 1 }) do
				local p = V3(LINE_X + side * 1.4, platformTop, z)
				Kit.bench(folder, CFrame.lookAt(p, p + V3(side, 0, 0)) * CFrame.Angles(0, 0, 0))
			end
			if benchIndex % 2 == 0 then
				Kit.bin(folder, CFrame.lookAt(V3(LINE_X, platformTop, z + 5), V3(LINE_X + 1, platformTop, z + 5)))
			end
		end
	end
	for _, z in ipairs({ z0 + 30, z1 - 30 }) do
		local p = V3(LINE_X, STATION_TOP - 3, z)
		Util.deco(folder, V3(0.15, 2.4, 0.15), CFrame.new(LINE_X, STATION_TOP - 1.5, z), DARK, M.Metal)
		Kit.clock(folder, CFrame.lookAt(p, p + V3(0, 0, 1)))
		Kit.clock(folder, CFrame.lookAt(p, p - V3(0, 0, 1)))
	end

	-- Departure boards over each side of the platform (filled in by the timetable).
	for _, z in ipairs({ z0 + 90, zc + 25, z1 - 20 }) do
		for _, side in ipairs({ -1, 1 }) do
			Kit.departureBoard(folder, CFrame.new(LINE_X + side * 11, STATION_TOP - 5.2, z), station.name, side > 0 and "N" or "S", STATION_TOP - 0.5)
		end
	end

	-- Platform ends: railings and a no-entry sign.
	for _, info in ipairs({ { z0 + 2, 1 }, { z1 - 2, -1 } }) do
		local z = info[1] + info[2] * 0.2
		Util.solid(folder, V3(PLAT_HALF * 2, 4.4, 0.3), CFrame.new(LINE_X, platformTop + 2.2, z), Color3.fromRGB(230, 190, 40), M.Metal)
		local p = V3(LINE_X, platformTop + 2.2, z + info[2] * 0.2)
		local sign = Util.deco(folder, V3(13, 1.8, 0.1), CFrame.lookAt(p, p + V3(0, 0, info[2])), Color3.fromRGB(20, 20, 20), M.SmoothPlastic)
		Util.sign(sign, Front, "NO ENTRY · AUTHORIZED PERSONNEL", Color3.fromRGB(250, 204, 30), Enum.Font.GothamBold).LightInfluence = 0.3
	end

end

-- TMU (Dundas): side platforms one level under the street, an unpaid concourse
-- beside each with its own fare line, the north-west corner's stairwell, the
-- Eaton Centre passage and the Sankofa Square stairs (layoutTMU has the plan).
local function tmuStair(folder, st, tile)
	local kerb = Util.WALK_TOP
	local z0, z1 = st.z0, st.z1
	local zc, w = (z0 + z1) / 2, z1 - z0
	local concrete, stepColour = Color3.fromRGB(170, 168, 160), Color3.fromRGB(168, 166, 160)
	local floorColour, steel = Color3.fromRGB(176, 174, 168), Color3.fromRGB(196, 198, 202)
	local drop = kerb - CONCOURSE
	local steps = math.ceil(drop / 0.9)
	local run, rise = (st.xFoot - st.xTop) / steps, drop / steps
	-- The flight, solid to the floor, yellow nosings on the first and last steps.
	for i = 1, steps - 1 do
		local tread = kerb - rise * i
		local h = tread - CONCOURSE
		Util.solid(folder, V3(run + 0.05, h, w), CFrame.new(st.xTop + run * (i - 0.5), tread - h / 2, zc), stepColour, M.Concrete)
		if i == 1 or i == steps - 1 then
			Util.deco(folder, V3(0.5, 0.06, w), CFrame.new(st.xTop + run * (i - 1) + 0.25, tread + 0.03, zc), Color3.fromRGB(250, 200, 30), M.SmoothPlastic)
		end
	end
	-- The top step's sill, between the sidewalk's edge and the first step.
	Util.solid(folder, V3(0.6, drop, w + 1.6), CFrame.new(st.xTop - 0.3, (kerb + CONCOURSE) / 2, zc), floorColour, M.Granite)
	-- The landing at the foot, through the concourse's west wall.
	local land0 = st.xFoot - run
	Util.solid(folder, V3(st.xEnd + 0.5 - land0, 1, w + 1), CFrame.new((land0 + st.xEnd + 0.5) / 2, CONCOURSE - 0.5, zc), floorColour, M.Granite)
	-- Side walls to the concourse's west wall, and the lintel over the way in.
	for _, z in ipairs({ z0 - 0.5, z1 + 0.5 }) do
		Kit.wall(folder, true, st.xTop - 0.6, st.xEnd - 0.5, z, CONCOURSE, kerb, {}, tile, nil)
	end
	Kit.wall(folder, false, z0 - 1, z1 + 1, st.xEnd, PASSAGE_TOP, kerb, {}, tile, nil)
	for _, hz in ipairs({ z0 + 0.35, z1 - 0.35 }) do
		Kit.span(folder, V3(st.xTop, kerb + 3, hz), V3(land0, CONCOURSE + 3, hz), 0.25, 0.25, 0, steel, M.Metal, false)
	end
	Kit.exitSign(folder, CFrame.lookAt(V3(st.xEnd + 0.8, PASSAGE_TOP - 1.5, zc), V3(st.xEnd + 3, PASSAGE_TOP - 1.5, zc)), "EXIT ▲ DUNDAS ST")
	-- Street level: the parapet round the well (ribbed concrete, a coping, a
	-- steel rail on short posts), open at the west end where the steps start.
	local x1 = st.xEnd + 0.8
	local function parapet(a, b, alongX, at, out)
		local len = b - a
		local mid = (a + b) / 2
		local function place(u, off, size)
			if alongX then
				return CFrame.new(u, off, at), size
			end
			return CFrame.new(at, off, u), V3(size.Z, size.Y, size.X)
		end
		local cf, size = place(mid, kerb + 1.45, V3(len, 2.9, 0.8))
		Util.solid(folder, size, cf, concrete, M.Concrete)
		cf, size = place(mid, kerb + 3.05, V3(len + 0.2, 0.3, 1.1))
		Util.deco(folder, size, cf, concrete, M.Concrete)
		for u = a + 1, b - 0.6, 2 do
			local c, sz = place(u, kerb + 1.4, V3(0.45, 2.7, 0.25))
			Util.deco(folder, sz, c * CFrame.new(alongX and 0 or out * 0.525, 0, alongX and out * 0.525 or 0), Color3.fromRGB(158, 156, 148), M.Concrete)
		end
		cf, size = place(mid, kerb + 4.1, V3(len, 0.25, 0.25))
		Util.deco(folder, size, cf, steel, M.Metal)
		for u = a + 0.3, b, math.max(1, (b - a - 0.6) / math.max(1, math.floor((b - a) / 8))) do
			local c, sz = place(math.min(u, b - 0.3), kerb + 3.6, V3(0.2, 0.9, 0.2))
			Util.deco(folder, sz, c, steel, M.Metal)
		end
	end
	parapet(st.xTop, x1, true, z0 - 0.4, -1)
	parapet(st.xTop, x1, true, z1 + 0.4, 1)
	parapet(z0 - 0.8, z1 + 0.8, false, st.xEnd + 0.4, 1)
	-- The TTC sign at the top of the steps: its post stands outside the
	-- kerb-side parapet (clear of the way in), the board reaches over the well.
	local post = Util.solid(folder, V3(0.5, 11, 0.5), CFrame.new(st.xTop + 0.8, kerb + 5.5, z1 + 1.1), Kit.DARK, M.Metal)
	post.Name = "SignPost"
	local board = Util.deco(folder, V3(0.4, 2.2, 4.4), CFrame.new(st.xTop + 0.8, kerb + 9.6, z1 - 1.1), Color3.fromRGB(255, 255, 255), M.SmoothPlastic)
	board.CastShadow = false
	for _, face in ipairs({ Enum.NormalId.Left, Enum.NormalId.Right }) do
		Util.sign(board, face, "TTC  SUBWAY", TTC_RED, Enum.Font.GothamBlack).LightInfluence = 0
	end
end

local function buildTMU(folder, station, entrances, rng)
	local G, T = TMU_G, state.tmu
	local half = halfOf(station)
	local z0, z1 = station.z - half, station.z + half
	local len = z1 - z0
	local plat, tile = T.platform, station.tile
	local FLOORC, WHITE = Color3.fromRGB(176, 174, 168), Color3.fromRGB(255, 255, 255)
	local edge = TRACK + 6.5
	local fare0, fare1 = T.fareZ - 8.5, T.fareZ + 8.5
	local link = T.link
	local link0 = state.links and state.links[station]
	local st = link0 and link0.stair
	local north, south = STATIONS[1].name, SOUTH_TERMINUS

	-- Roof over the tracks and platforms; end walls round the tunnel mouths.
	Kit.ceiling(folder, LINE_X - G.WALL, LINE_X + G.WALL, z0, z1, G.ROOF, { LINE_X - 36, LINE_X + 36 })
	for _, z in ipairs({ z0 - 0.5, z1 + 0.5 }) do
		Kit.wall(folder, true, LINE_X - G.WALL - 0.5, LINE_X + G.WALL + 0.5, z, T.rail, G.ROOF + 0.5, { { LINE_X - HALF, LINE_X + HALF } }, tile, T.rail + TUNNEL_TOP + 1)
	end

	for _, side in ipairs({ -1, 1 }) do
		local name = side < 0 and "Southbound" or "Northbound"
		local towards = side < 0 and south or north
		local inner, outer = LINE_X + side * edge, LINE_X + side * (G.WALL - 0.5)
		local wallX = LINE_X + side * G.WALL
		-- The platform: solid down to the track bed, edge lines.
		local deck = Util.solid(folder, V3(math.abs(outer - inner), plat - T.rail + 0.5, len), CFrame.new((inner + outer) / 2, (plat + T.rail - 0.5) / 2, station.z), FLOORC, M.Granite)
		deck.Name = name .. "Platform"
		local stripe = Util.deco(folder, V3(2.4, 0.08, len), CFrame.new(inner - side * 1.5, plat + 0.04, station.z), Color3.fromRGB(250, 204, 30), M.Pebble)
		stripe.Name = "TactileEdge"
		Util.deco(folder, V3(0.5, 0.08, len), CFrame.new(inner - side * 0.25, plat + 0.04, station.z), Color3.fromRGB(236, 236, 232), M.SmoothPlastic)
		-- Its outer wall (beside the concourse, the concourse's own wall).
		Kit.wall(folder, false, z0, z1, wallX, plat, G.ROOF + 0.5, { { T.cN - 1, T.cS + 1 } }, tile, nil)
		local face = V3(-side, 0, 0)
		local z = z0 + 30
		while z < z1 - 20 do
			if z < T.cN - 12 or z > T.cS + 12 then
				local p = V3(wallX - side * 0.6, plat + 7, z)
				Kit.nameSign(folder, CFrame.lookAt(p, p + face), V3(14, 3, 0.2), "TMU", tile, Color3.new(0, 0, 0))
			end
			z = z + 76
		end
		for _, dz in ipairs({ -150, -60, 60, 150 }) do
			local bz = station.z + dz
			if bz < T.cN - 12 or bz > T.cS + 12 then
				local p = V3(wallX - side * 2.5, plat, bz)
				Kit.bench(folder, CFrame.lookAt(p, p + face))
			end
		end
		local bp = V3(wallX - side * 1.5, plat + 9, T.cN - 26)
		Kit.departureBoard(folder, CFrame.lookAt(bp, bp + face), station.name, side < 0 and "S" or "N", G.ROOF)

		-- The concourse, with its fare line in the platform wall.
		local cx = LINE_X + side * G.CONC
		local fareGap = { { fare0, fare1 } }
		local outerGaps = { { link[1], link[2] } }
		if side < 0 and st then
			table.insert(outerGaps, { st.z0, st.z1 })
		end
		local gaps = side < 0 and { minus = outerGaps, plus = fareGap, noShop = true } or { minus = fareGap, plus = outerGaps, noShop = true }
		Kit.passage(folder, false, T.cN, T.cS, cx, G.CONC_HALF, CONCOURSE, PASSAGE_TOP, tile, gaps, true, true, rng)
		Kit.fareGates(folder, fare0, wallX, plat, -side, station.name, { { w = 4.2, entry = true }, { w = 4.2, entry = true }, { w = 4.2, entry = false } }, true)
		Util.solid(folder, V3(1, PASSAGE_TOP - (plat + 9), fare1 - fare0), CFrame.new(wallX, (PASSAGE_TOP + plat + 9) / 2, T.fareZ), Color3.fromRGB(226, 224, 218), M.SmoothPlastic)
		local toTrains = V3(wallX + side * 0.7, plat + 10.5, T.fareZ)
		Kit.nameSign(folder, CFrame.lookAt(toTrains, toTrains + V3(side, 0, 0)), V3(16, 2, 0.2), name:upper() .. " · TO " .. towards, TTC_RED, WHITE)
		local toStreet = V3(wallX - side * 0.7, plat + 10.5, T.fareZ)
		Kit.nameSign(folder, CFrame.lookAt(toStreet, toStreet + face), V3(16, 2, 0.2), side < 0 and "EXIT · DUNDAS ST · EATON CENTRE" or "EXIT · SANKOFA SQUARE", Color3.fromRGB(20, 120, 60), WHITE)
		local tm = V3(cx + side * (G.CONC_HALF - 1.4), CONCOURSE, T.fareZ - 16)
		Kit.ticketMachine(folder, CFrame.lookAt(tm, tm + face))
		for _, dir in ipairs({ -1, 1 }) do
			local hp = V3(cx, PASSAGE_TOP - 2, T.fareZ + dir * 18)
			Kit.hangingSign(folder, CFrame.lookAt(hp, hp + V3(0, 0, dir)), 12, name .. " trains", PASSAGE_TOP, nil)
		end
	end

	-- Street entrances (Sankofa Square) and their passages to the concourse.
	for _, e in ipairs(entrances) do
		Kit.entrance(folder, e, station, { floor = CONCOURSE, passageTop = PASSAGE_TOP, ceilingTop = -1.5 }, rng)
		if e.linkA then
			Kit.passage(folder, true, e.linkA - 0.5, e.linkB + 0.5, e.passZ, (link[2] - link[1]) / 2, CONCOURSE, PASSAGE_TOP, tile, { minus = {}, plus = {}, noShop = true }, false, false, rng)
		end
	end

	-- The Eaton Centre passage: north from the mall's doors, then east.
	if link0 then
		local L = link0
		local mid, w = (link[1] + link[2]) / 2, (link[2] - link[1]) / 2
		Kit.passage(folder, false, link[1], L.mallZ, L.x, 10, CONCOURSE, PASSAGE_TOP, tile, { minus = {}, plus = { { link[1], link[2] } }, noShop = true }, true, false, rng)
		Kit.passage(folder, true, L.x + 10, T.westWall + 0.5, mid, w, CONCOURSE, PASSAGE_TOP, tile, { minus = {}, plus = {}, noShop = true }, false, false, rng)
		local toStation = Kit.nameSign(folder, CFrame.lookAt(V3(L.x, PASSAGE_TOP - 2, L.mallZ - 4), V3(L.x, PASSAGE_TOP - 2, L.mallZ)), V3(16, 2, 0.3), "TMU STATION", tile, WHITE)
		toStation.Name = "StationSign"
		local mp = V3(T.westWall + 0.7, PASSAGE_TOP - 2, mid)
		local toMall = Kit.nameSign(folder, CFrame.lookAt(mp, mp + V3(1, 0, 0)), V3(14, 2, 0.3), "EATON CENTRE", tile, WHITE)
		toMall.Name = "EatonCentreSign"
		if st then
			tmuStair(folder, st, tile)
		end
	end
end

local function buildStation(folder, station, entrances)
	local z0, z1 = station.z - halfOf(station), station.z + halfOf(station)
	local cz0, cz1 = z0, z0 + HALL_LEN
	local stairZ0, stairZ1 = z0 + 50, z0 + 76
	local platformTop = RAIL + FLOOR_UP
	local rng = Random.new(math.floor(station.z) + 7)
	-- Signals at the platform ends, on the walkway side of each track.
	for _, side in ipairs({ -1, 1 }) do
		-- Northbound (east, +x) trains leave from the north end; southbound from the south.
		local z = side > 0 and (z0 - 8) or (z1 + 8)
		local p = V3(LINE_X + side * (TRACK + 7.5), state.railAt(z) + 1.6, z)
		local facing = side > 0 and V3(0, 0, 1) or V3(0, 0, -1)
		Kit.signal(folder, CFrame.lookAt(p, p + facing), station.name, side > 0 and "N" or "S")
	end
	if station.name == "DUNDAS" then
		-- Contained: a failure here must not stop the rest of the world (cars,
		-- trains) from being built.
		local ok, err = pcall(buildTMU, folder, station, entrances, rng)
		if not ok then
			warn("[Transit] TMU station build failed: " .. tostring(err))
		end
		return
	end
	buildIslandPlatform(folder, station, rng)

	-- Ticket hall, passages and street entrances (StationKit).
	local gaps = { [-1] = {}, [1] = {} }
	local north = {}
	for _, e in ipairs(entrances) do
		if e.route == "inside" then
			table.insert(gaps[e.sd], { e.passZ - 10, e.passZ + 10 })
		elseif e.route == "spine" then
			table.insert(gaps[e.sd], { e.hallZ - 10, e.hallZ + 10 })
		else
			table.insert(north, { LINE_X - 10, LINE_X + 10 })
		end
	end
	local names = {}
	for _, s in ipairs(STATIONS) do
		table.insert(names, s.name)
	end
	Kit.concourse(folder, station, {
		x = LINE_X,
		floor = CONCOURSE,
		top = CONCOURSE_TOP,
		passageTop = PASSAGE_TOP,
		z0 = cz0,
		z1 = cz1,
		fareZ = cz0 + FARE_AT,
		stair0 = stairZ0,
		stair1 = stairZ1,
		platformTop = platformTop,
		half = HALL_HALF,
		gapsWest = gaps[-1],
		gapsEast = gaps[1],
		gapsNorth = north,
		stations = names,
	}, rng)

	for _, e in ipairs(entrances) do
		Kit.entrance(folder, e, station, { floor = CONCOURSE, passageTop = PASSAGE_TOP, ceilingTop = -1.5 }, rng)
		if e.route == "inside" then
			Kit.passage(folder, true, e.xa, e.xb, e.passZ, 10, CONCOURSE, PASSAGE_TOP, station.tile, { minus = {}, plus = {} }, false, false, rng)
		elseif e.route == "spine" then
			-- Along x to the side passage, along it beside the hall, in through a side door.
			-- (A direct entrance's lobby opens straight into the side passage.)
			if not e.direct then
				Kit.passage(folder, true, e.xa, e.xb, e.passZ, 10, CONCOURSE, PASSAGE_TOP, station.tile, {}, false, false, rng)
			end
			local outer = e.direct and {} or { { e.passZ - 10, e.passZ + 10 } }
			local inner = { { e.hallZ - 10, e.hallZ + 10 } }
			local spineGaps = e.sd > 0 and { minus = inner, plus = outer } or { minus = outer, plus = inner }
			if e.direct then
				local a, b = math.min(e.passZ, e.hallZ - 10), math.max(e.passZ, e.hallZ - 10)
				Kit.passage(folder, false, a, b, e.spineX, 10, CONCOURSE, PASSAGE_TOP, station.tile, spineGaps, e.passZ > e.hallZ, e.passZ < e.hallZ, rng)
			else
				Kit.passage(folder, false, math.min(e.passZ, e.hallZ) - 10, math.max(e.passZ, e.hallZ) + 10, e.spineX, 10, CONCOURSE, PASSAGE_TOP, station.tile, spineGaps, true, true, rng)
			end
			-- Floor and ceiling through the doorway between the two walls.
			Util.solid(folder, V3(2.4, 1, 20), CFrame.new(LINE_X + e.sd * (HALL_HALF + 1), CONCOURSE - 0.5, e.hallZ), Color3.fromRGB(176, 174, 168), M.Granite)
			Util.deco(folder, V3(2.4, 0.5, 20), CFrame.new(LINE_X + e.sd * (HALL_HALF + 1), PASSAGE_TOP + 0.25, e.hallZ), Color3.fromRGB(214, 214, 210), M.SmoothPlastic)
		else
			-- Along x past the line, then along the line into the hall's north wall.
			local towardHall = { { LINE_X - 10, LINE_X + 10 } }
			Kit.passage(folder, true, e.xa, e.xb, e.passZ, 10, CONCOURSE, PASSAGE_TOP, station.tile, { minus = {}, plus = towardHall }, false, true, rng)
			Kit.passage(folder, false, e.passZ + 10, cz0 - 1, LINE_X, 10, CONCOURSE, PASSAGE_TOP, station.tile, {}, false, false, rng)
		end
	end
end

---------------------------------------------------------------------------
-- Elevated terminal
---------------------------------------------------------------------------
local function buildElevatedStation(folder, station)
	local zc = station.z
	local platformTop = ELEVATED + FLOOR_UP
	local L = PORT_HALF * 2 - 2
	local rng = Random.new(math.floor(zc) + 11)
	Util.solid(folder, V3(PLAT_HALF * 2, FLOOR_UP + 1, L), CFrame.new(LINE_X, ELEVATED + (FLOOR_UP - 1) / 2, zc), Color3.fromRGB(176, 174, 168), M.Granite)
	for _, side in ipairs({ -1, 1 }) do
		Util.deco(folder, V3(1, 0.08, L), CFrame.new(LINE_X + side * (PLAT_HALF - 0.5), platformTop + 0.04, zc), Color3.fromRGB(236, 236, 232), M.SmoothPlastic)
		Util.deco(folder, V3(2.6, 0.08, L), CFrame.new(LINE_X + side * (PLAT_HALF - 2.3), platformTop + 0.04, zc), Color3.fromRGB(250, 204, 30), M.Pebble)
	end
	-- Canopy on two rows of columns.
	for k = -3, 3 do
		for _, side in ipairs({ -1, 1 }) do
			Util.solid(folder, V3(1.6, 15, 1.6), CFrame.new(LINE_X + side * 8.5, platformTop + 7.5, zc + k * 28), DARK, M.Metal)
		end
	end
	local canopy = Util.solid(folder, V3(HALF * 2 + 4, 0.8, PORT_HALF * 2), CFrame.new(LINE_X, platformTop + 15.4, zc), Color3.fromRGB(200, 214, 220), M.Glass)
	canopy.Transparency = 0.35
	for k = -2, 2 do
		for _, side in ipairs({ -1, 1 }) do
			local strip = Util.deco(folder, V3(1.2, 0.2, 14), CFrame.new(LINE_X + side * 11, platformTop + 14.8, zc + k * 36), Color3.fromRGB(250, 250, 255), M.Neon)
			if k % 2 == 0 then
				light(strip, Enum.NormalId.Bottom, 16, 1)
			end
		end
	end
	for _, z in ipairs({ zc - 60, zc, zc + 60 }) do
		nameSign(folder, CFrame.new(LINE_X, platformTop + 11, z), V3(16, 2.6, 0.3), station.name, TTC_RED)
		for _, side in ipairs({ -1, 1 }) do
			local p = V3(LINE_X + side * 1.4, platformTop, z + 10)
			Kit.bench(folder, CFrame.lookAt(p, p + V3(side, 0, 0)))
		end
	end
	for _, side in ipairs({ -1, 1 }) do
		Kit.departureBoard(folder, CFrame.new(LINE_X + side * 11, platformTop + 10.5, zc - 20), station.name, side > 0 and "N" or "S", platformTop + 15)
		local ap = V3(LINE_X + side * 8.5 - side * 0.85, platformTop + 6, zc + 28)
		Kit.adPanel(folder, CFrame.lookAt(ap, ap - V3(side, 0, 0)), 1.5, 5.2, rng)
	end
	-- Stairs from the platform's south end down to the street.
	local top = V3(LINE_X, platformTop, zc + PORT_HALF - 1)
	local bottom = V3(LINE_X, Util.WALK_TOP, zc + PORT_HALF + 21)
	stairs(folder, top, bottom, 8)
	for _, side in ipairs({ -1, 1 }) do
		span(folder, top + V3(side * 4.6, -4, 0), bottom + V3(side * 4.6, 0, 0), 0.8, 8, 0, CONCRETE, M.Concrete, true)
	end
	-- The platform end: railings either side of the stairs.
	for _, side in ipairs({ -1, 1 }) do
		Util.solid(folder, V3(PLAT_HALF - 4.4, 4.4, 0.3), CFrame.new(LINE_X + side * (4.4 + (PLAT_HALF - 4.4) / 2), platformTop + 2.2, zc + PORT_HALF - 1.2), Color3.fromRGB(230, 190, 40), M.Metal)
	end
	-- Fare gates at the top of the stairs (the platform is the paid side), with
	-- glass from the gates to the end railings so you can't walk round them.
	local gz = zc + PORT_HALF - 5
	local gEnd = Kit.fareGates(folder, LINE_X - 4.45, gz, platformTop, -1, station.name, { { w = 2.8, entry = true }, { w = 2.8, entry = false } })
	for _, gx in ipairs({ LINE_X - 4.45, gEnd }) do
		local g = Util.solid(folder, V3(0.3, 4.4, 3.8), CFrame.new(gx, platformTop + 2.2, gz + 1.9), Color3.fromRGB(200, 220, 228), M.Glass)
		g.Transparency = 0.5
	end
	Util.solid(folder, V3(PLAT_HALF * 2, 4.4, 0.3), CFrame.new(LINE_X, platformTop + 2.2, zc - PORT_HALF + 1.2), Color3.fromRGB(230, 190, 40), M.Metal)
	local streetSign = nameSign(folder, CFrame.new(LINE_X, Util.WALK_TOP + 9, zc + PORT_HALF + 24) * CFrame.Angles(0, math.rad(180), 0), V3(10, 2.4, 0.3), "SUBWAY", TTC_RED)
	marker(streetSign, "🚇 " .. station.name, TTC_RED)
end

---------------------------------------------------------------------------
-- Vehicles
---------------------------------------------------------------------------
local CAR_LEN, CAR_W = 44, 9 -- streetcars and buses

-- Builds a car model around the origin (floor top at y = 0, forward = -Z).
-- Door panels are named "Door" with attributes Side (+1/-1 = local x side) and
-- Slide (studs along local z to open).
-- kind: "subway", "streetcar" or "bus"; dest is the destination sign text.
local function makeCar(parent, name, kind, dest)
	local model = Instance.new("Model")
	model.Name = name
	pcall(function()
		model.ModelStreamingMode = Enum.ModelStreamingMode.Persistent
	end)
	local subway = kind == "subway"
	local bus = kind == "bus"
	local silver = Color3.fromRGB(196, 198, 202)
	local white = Color3.fromRGB(240, 240, 236)
	local body = subway and silver or (bus and white or TTC_RED)
	local upper = subway and silver or white
	local stripe = (subway or bus) and TTC_RED or white
	local h = subway and 9.5 or (bus and 9 or 8.5)
	local half = CAR_LEN / 2
	local function part(size, pos, colour, material, collide)
		local p = Instance.new("Part")
		p.Anchored = true
		p.Size = size
		p.CFrame = CFrame.new(pos)
		p.Color = colour
		p.Material = material or M.SmoothPlastic
		p.TopSurface = Enum.SurfaceType.Smooth
		p.BottomSurface = Enum.SurfaceType.Smooth
		p.CanCollide = collide ~= false
		-- Vehicles move every frame: nothing listens for touches, and parts you
		-- can walk through needn't answer raycasts either.
		p.CanTouch = false
		p.CanQuery = collide ~= false
		p.Parent = model
		Util.tick()
		return p
	end
	part(V3(CAR_W, 1, CAR_LEN), V3(0, -0.5, 0), Color3.fromRGB(80, 80, 84), M.Rubber)
	part(V3(CAR_W - 0.6, subway and 3 or 1.2, CAR_LEN - 4), V3(0, subway and -2.5 or -1.6, 0), DARK, M.Metal, false)
	part(V3(CAR_W, 0.8, CAR_LEN), V3(0, h + 0.4, 0), upper, M.Metal)
	local lightStrip = part(V3(1.2, 0.2, CAR_LEN - 6), V3(0, h - 0.15, 0), Color3.fromRGB(250, 250, 245), M.Neon, false)
	local lamp = Instance.new("PointLight")
	lamp.Range = 14
	lamp.Brightness = 0.8
	lamp.Parent = lightStrip

	local doorsZ = { -14, 0, 14 }
	local doorW = 5.2
	for _, side in ipairs({ -1, 1 }) do
		local x = side * (CAR_W / 2 - 0.2)
		-- Wall segments between the doors: lower panel, windows, upper band, stripe.
		local edges = { -half }
		for _, dz in ipairs(doorsZ) do
			table.insert(edges, dz - doorW / 2)
			table.insert(edges, dz + doorW / 2)
		end
		table.insert(edges, half)
		for k = 1, #edges, 2 do
			local za, zb = edges[k], edges[k + 1]
			local len = zb - za
			local mid = (za + zb) / 2
			part(V3(0.4, 3.6, len), V3(x, 1.8, mid), body, M.Metal)
			local window = part(V3(0.3, 3.8, len), V3(x, 5.5, mid), Color3.fromRGB(30, 36, 44), M.Glass)
			window.Transparency = 0.35
			part(V3(0.4, h - 7.4, len), V3(x, (7.4 + h) / 2, mid), upper, M.Metal)
			part(V3(0.45, 0.6, len), V3(x, 3.7, mid), stripe, M.SmoothPlastic, false)
		end
		for _, dz in ipairs(doorsZ) do
			part(V3(0.4, h - 8, doorW), V3(x, (8 + h) / 2, dz), upper, M.Metal)
			if subway then
				for _, s in ipairs({ -1, 1 }) do
					local panel = part(V3(0.3, 8, doorW / 2), V3(x, 4, dz + s * doorW / 4), body, M.Metal)
					panel.Name = "Door"
					panel:SetAttribute("Side", side)
					panel:SetAttribute("Slide", s * (doorW / 2 - 0.2))
					local pane = part(V3(0.32, 3, doorW / 2 - 0.8), V3(x, 5.6, dz + s * doorW / 4), Color3.fromRGB(30, 36, 44), M.Glass, false)
					pane.Name = "Door"
					pane:SetAttribute("Side", side)
					pane:SetAttribute("Slide", s * (doorW / 2 - 0.2))
				end
			end
		end
		-- Seats along the wall between the doors.
		for _, mid in ipairs({ -7, 7, -19.5, 19.5 }) do
			local seatLen = (math.abs(mid) > 15) and 4 or 8.5
			part(V3(1.8, 1.6, seatLen), V3(side * (CAR_W / 2 - 1.3), 0.8, mid), Color3.fromRGB(40, 60, 120), M.Fabric)
		end
	end
	-- Ends with cab windows, lights and the destination sign.
	for _, s in ipairs({ -1, 1 }) do
		local z = s * (half - 0.2)
		part(V3(CAR_W, h, 0.4), V3(0, h / 2, z), body, M.Metal)
		local glass = part(V3(CAR_W - 2, 3.4, 0.45), V3(0, 5.6, z), Color3.fromRGB(30, 36, 44), M.Glass, false)
		glass.Transparency = 0.2
		part(V3(1, 0.6, 0.5), V3(-3, 2.2, z), Color3.fromRGB(255, 246, 220), M.Neon, false)
		part(V3(1, 0.6, 0.5), V3(3, 2.2, z), Color3.fromRGB(255, 246, 220), M.Neon, false)
		local destSign = part(V3(5, 1, 0.5), V3(0, h - 1, z), Color3.fromRGB(16, 16, 18), M.SmoothPlastic, false)
		Util.sign(destSign, s < 0 and Front or Enum.NormalId.Back, dest or "1  LINE 1", Color3.fromRGB(255, 200, 60), Enum.Font.Code).LightInfluence = 0
	end
	-- Grab poles.
	for _, z in ipairs({ -7, 7 }) do
		local pole = Instance.new("Part")
		pole.Anchored = true
		pole.Shape = Enum.PartType.Cylinder
		pole.Size = V3(h, 0.3, 0.3)
		pole.CFrame = CFrame.new(0, h / 2, z) * CFrame.Angles(0, 0, math.rad(90))
		pole.Color = Color3.fromRGB(230, 200, 40)
		pole.Material = M.Metal
		pole.Parent = model
	end
	if bus then
		-- Wheels and a roof pod.
		for _, z in ipairs({ -14, 14 }) do
			for _, x in ipairs({ -CAR_W / 2 + 0.6, CAR_W / 2 - 0.6 }) do
				local wheel = Instance.new("Part")
				wheel.Anchored = true
				wheel.CanCollide = false
				wheel.Shape = Enum.PartType.Cylinder
				wheel.Size = V3(1.2, 3, 3)
				wheel.CFrame = CFrame.new(x, -0.3, z)
				wheel.Color = Color3.fromRGB(24, 24, 24)
				wheel.Material = M.Rubber
				wheel.Parent = model
			end
		end
		part(V3(CAR_W - 3, 1.4, 12), V3(0, h + 1.5, 6), white, M.Metal, false)
	end
	if kind == "streetcar" then
		local a = V3(0, h + 0.8, 4)
		local b = V3(0, h + 6.5, -4)
		local arm = Instance.new("Part")
		arm.Anchored = true
		arm.CanCollide = false
		arm.Size = V3(0.3, 0.3, (b - a).Magnitude)
		arm.CFrame = CFrame.lookAt((a + b) / 2, b)
		arm.Color = DARK
		arm.Parent = model
	end
	model.PrimaryPart = model:FindFirstChildWhichIsA("BasePart")
	model:PivotTo(CFrame.new(0, PARK_Y, 0))
	model.Parent = parent
	return model
end

---------------------------------------------------------------------------
-- Routes
---------------------------------------------------------------------------
local function encodePoints(points)
	local out = {}
	for _, p in ipairs(points) do
		table.insert(out, { p.X, p.Y, p.Z })
	end
	return out
end

local function lengths(points)
	local s = { 0 }
	for i = 2, #points do
		s[i] = s[i - 1] + (points[i] - points[i - 1]).Magnitude
	end
	return s
end

---------------------------------------------------------------------------
-- Subway car (TTC style): stainless body with a red stripe, three double doors a
-- side, longitudinal seats, poles and overhead rails, ads above the windows,
-- line maps over the doors, next-stop screens at the ends, and lights at both
-- ends (the client switches headlights/tail lights with the direction).
-- Built around the origin with the floor top at y = 0, facing -Z (north).
---------------------------------------------------------------------------
local SUB_LEN, SUB_W, SUB_H, SUB_GAP = 48, 11.5, 12, 1.5
local SUB_DOORS, SUB_DOOR_W, SUB_DOOR_H = { -16, 0, 16 }, 6.5, 10
local LINE_TEXT = LEGACY and "LINE 1 YONGE  ·  FINCH ◀▶ UNION ◀▶ PORTLANDS" or "LINE 1 YONGE  ·  FINCH ◀▶ UNION"

local function makeSubwayCar(parent, name, rng)
	local model = Instance.new("Model")
	model.Name = name
	pcall(function()
		model.ModelStreamingMode = Enum.ModelStreamingMode.Persistent
	end)
	local L, W, H = SUB_LEN, SUB_W, SUB_H
	local half = L / 2
	local silver = Color3.fromRGB(198, 200, 204)
	local glassColour = Color3.fromRGB(30, 36, 44)
	local function part(size, cf, colour, material, collide)
		local p = Instance.new("Part")
		p.Anchored = true
		p.Size = size
		p.CFrame = typeof(cf) == "CFrame" and cf or CFrame.new(cf)
		p.Color = colour
		p.Material = material or M.SmoothPlastic
		p.TopSurface = Enum.SurfaceType.Smooth
		p.BottomSurface = Enum.SurfaceType.Smooth
		p.CanCollide = collide ~= false
		p.CastShadow = collide ~= false
		p.CanTouch = false -- moves every frame; nothing listens for touches
		p.CanQuery = collide ~= false
		p.Parent = model
		Util.tick()
		return p
	end
	local function cylinder(len, dia, cf, colour)
		local p = part(V3(len, dia, dia), cf, colour, M.Metal, false)
		p.Shape = Enum.PartType.Cylinder
		return p
	end

	-- Floor, underframe, bogies, roof.
	part(V3(W, 1, L), V3(0, -0.5, 0), Color3.fromRGB(70, 72, 78), M.Rubber)
	part(V3(W - 0.8, 3.4, L - 6), V3(0, -2.7, 0), DARK, M.Metal, false)
	for _, z in ipairs({ -16, 16 }) do
		part(V3(W - 2.5, 2.4, 9), V3(0, -3.6, z), Color3.fromRGB(28, 28, 30), M.Metal, false)
	end
	part(V3(W, 1, L), V3(0, H + 0.5, 0), silver, M.Metal)
	part(V3(W - 4, 1, 10), V3(0, H + 1.5, 10), Color3.fromRGB(150, 152, 156), M.Metal, false)
	-- Ceiling lights.
	for _, x in ipairs({ -2.6, 2.6 }) do
		local strip = part(V3(1, 0.2, L - 8), V3(x, H - 0.15, 0), Color3.fromRGB(252, 250, 244), M.Neon, false)
		if x < 0 then
			local lamp = Instance.new("PointLight")
			lamp.Range = 18
			lamp.Brightness = 0.9
			lamp.Color = Color3.fromRGB(255, 248, 236)
			lamp.Parent = strip
		end
	end

	-- Sides: wall panels between doors (lower, windows, upper, red stripe),
	-- door leaves, seats, ads and line maps.
	for _, side in ipairs({ -1, 1 }) do
		local x = side * (W / 2 - 0.2)
		local inner = side * (W / 2 - 0.45)
		local edges = { -half }
		for _, dz in ipairs(SUB_DOORS) do
			table.insert(edges, dz - SUB_DOOR_W / 2)
			table.insert(edges, dz + SUB_DOOR_W / 2)
		end
		table.insert(edges, half)
		for k = 1, #edges, 2 do
			local za, zb = edges[k], edges[k + 1]
			local len = zb - za
			local mid = (za + zb) / 2
			part(V3(0.4, 4.6, len), V3(x, 2.3, mid), silver, M.Metal)
			local window = part(V3(0.3, 5, len), V3(x, 7.1, mid), glassColour, M.Glass)
			window.Transparency = 0.35
			part(V3(0.4, H - 9.6, len), V3(x, (9.6 + H) / 2, mid), silver, M.Metal)
			part(V3(0.45, 0.9, len), V3(x + side * 0.02, 4.4, mid), TTC_RED, M.SmoothPlastic, false)
			-- Seats (seat and back) along this stretch of wall.
			local seatLen = len - 0.8
			if seatLen > 2 then
				part(V3(2.2, 2.2, seatLen), V3(side * (W / 2 - 1.5), 1.1, mid), Color3.fromRGB(52, 66, 122), M.Fabric)
				part(V3(0.5, 2.6, seatLen), V3(side * (W / 2 - 0.7), 3.4, mid), Color3.fromRGB(52, 66, 122), M.Fabric)
			end
			-- Ads above the windows in the two long stretches.
			if len > 8 then
				local ad = part(V3(0.1, 1.5, len - 1), CFrame.lookAt(V3(inner, H - 1.6, mid), V3(inner - side, H - 1.6, mid)), Color3.fromRGB(240, 240, 240), M.SmoothPlastic, false)
				Billboards.face(ad, Front, Billboards.pick(rng), false)
				ad.Name = "Ad"
			end
		end
		for _, dz in ipairs(SUB_DOORS) do
			part(V3(0.4, H - SUB_DOOR_H, SUB_DOOR_W), V3(x, (SUB_DOOR_H + H) / 2, dz), silver, M.Metal)
			for _, s in ipairs({ -1, 1 }) do
				local leafZ = dz + s * SUB_DOOR_W / 4
				local leaf = part(V3(0.3, SUB_DOOR_H, SUB_DOOR_W / 2), V3(x, SUB_DOOR_H / 2, leafZ), silver, M.Metal)
				leaf.Name = "Door"
				leaf:SetAttribute("Side", side)
				leaf:SetAttribute("Slide", s * (SUB_DOOR_W / 2 - 0.2))
				local pane = part(V3(0.32, 4.2, SUB_DOOR_W / 2 - 1), V3(x, 7, leafZ), glassColour, M.Glass, false)
				pane.Transparency = 0.3
				pane.Name = "Door"
				pane:SetAttribute("Side", side)
				pane:SetAttribute("Slide", s * (SUB_DOOR_W / 2 - 0.2))
			end
			-- Line map over the door, inside.
			local map = part(V3(0.1, 1, SUB_DOOR_W), CFrame.lookAt(V3(inner, SUB_DOOR_H + 0.7, dz), V3(inner - side, SUB_DOOR_H + 0.7, dz)), Color3.fromRGB(245, 245, 242), M.SmoothPlastic, false)
			Util.sign(map, Front, LINE_TEXT, Color3.fromRGB(30, 30, 34), Enum.Font.GothamBold).LightInfluence = 0.3
		end
	end

	-- Poles: vertical ones at the door areas, overhead rails along the car.
	for _, z in ipairs({ -16, 0, 16 }) do
		cylinder(H, 0.35, CFrame.new(0, H / 2, z) * CFrame.Angles(0, 0, math.rad(90)), Color3.fromRGB(232, 200, 40))
	end
	for _, x in ipairs({ -3, 3 }) do
		cylinder(L - 4, 0.3, CFrame.new(x, H - 1.4, 0) * CFrame.Angles(0, math.rad(90), 0), Color3.fromRGB(200, 200, 206))
	end

	-- Ends: end wall, cab glass, lights (named Head, attribute End), the
	-- destination sign outside (Dest) and the next-stop screen inside (Screen).
	for _, s in ipairs({ -1, 1 }) do
		local z = s * (half - 0.2)
		part(V3(W, H, 0.4), V3(0, H / 2, z), silver, M.Metal)
		local glass = part(V3(W - 3, 4, 0.45), V3(0, 7.2, z), glassColour, M.Glass, false)
		glass.Transparency = 0.25
		for _, hx in ipairs({ -3.6, 3.6 }) do
			local head = part(V3(1.4, 0.8, 0.5), V3(hx, 2.8, z + s * 0.05), Color3.fromRGB(60, 60, 64), M.SmoothPlastic, false)
			head.Name = "Head"
			head:SetAttribute("End", s)
		end
		local beam = part(V3(0.5, 0.5, 0.2), V3(0, 2.8, z + s * 0.3), Color3.new(1, 1, 1), M.SmoothPlastic, false)
		beam.Transparency = 1
		beam.Name = "Beam"
		beam:SetAttribute("End", s)
		local spot = Instance.new("SpotLight")
		spot.Face = s < 0 and Front or Enum.NormalId.Back
		spot.Range = 60
		spot.Angle = 50
		spot.Brightness = 3
		spot.Color = Color3.fromRGB(255, 246, 222)
		spot.Enabled = false
		spot.Parent = beam
		local dest = part(V3(6, 1.2, 0.5), V3(0, H - 1.3, z + s * 0.05), Color3.fromRGB(16, 16, 18), M.SmoothPlastic, false)
		dest.Name = "Dest"
		local dg = Util.sign(dest, s < 0 and Front or Enum.NormalId.Back, "1  LINE 1", Color3.fromRGB(255, 200, 60), Enum.Font.Code)
		dg.LightInfluence = 0
		local screen = part(V3(5, 1.3, 0.1), V3(0, H - 2.2, z - s * 0.3), Color3.fromRGB(10, 10, 12), M.SmoothPlastic, false)
		screen.Name = "Screen"
		local sg = Util.sign(screen, s < 0 and Enum.NormalId.Back or Front, "LINE 1 YONGE", Color3.fromRGB(255, 190, 40), Enum.Font.Code)
		sg.LightInfluence = 0
		-- Rubber gangway filling the gap to the next car.
		if s > 0 then
			part(V3(W - 2, H - 1, SUB_GAP + 0.2), V3(0, (H - 1) / 2, half + SUB_GAP / 2), Color3.fromRGB(26, 26, 28), M.Rubber, false)
		end
	end

	model.PrimaryPart = model:FindFirstChildWhichIsA("BasePart")
	model:PivotTo(CFrame.new(0, PARK_Y, 0))
	model.Parent = parent
	return model
end

-- Time to cover d from rest to rest (same profile as the client).
local function hopTime(d, v, a)
	if d <= v * v / a then
		return 2 * math.sqrt(d / a)
	end
	return d / v + v / a
end

-- Line 1 service. Trains always face north; car 1 is the south end.
-- Path 1 (northbound): the southern terminal (Union; Portlands with the legacy
-- south) on the east track, north through every station, crossing to the west
-- track south of Finch so it arrives at Finch's west side.
-- Path 2 (southbound): from Finch's west track south, crossing to the east track
-- before the southern terminal. A train runs path 1 then path 2 and so on; at each terminal
-- it reverses in place (path 1 ends where path 2 starts).
local function subwayRoutes(vehicles)
	local railAt = state.railAt
	local settings = Config.Transit
	local north, south = {}, {}
	local z = LINE_END - 4
	while z >= LINE_START + 4 do
		table.insert(north, V3(crossoverX(z, state.finchCross), railAt(z) + FLOOR_UP, z))
		z = z - 6
	end
	z = LINE_START + 4
	while z <= LINE_END - 4 do
		table.insert(south, V3(crossoverX(z, state.portCross), railAt(z) + FLOOR_UP, z))
		z = z + 6
	end
	local function stopsOn(points, order)
		local s = lengths(points)
		local list, names = {}, {}
		for _, station in ipairs(order) do
			-- Interpolate to the station's exact z, so both paths agree on where a
			-- train stands at a terminal (the reversal is seamless).
			local at = s[#s]
			for i = 1, #points - 1 do
				local a, b = points[i], points[i + 1]
				if (station.z - a.Z) * (station.z - b.Z) <= 0 and a.Z ~= b.Z then
					at = s[i] + (s[i + 1] - s[i]) * (station.z - a.Z) / (b.Z - a.Z)
					break
				end
			end
			table.insert(list, at)
			table.insert(names, station.name)
		end
		return list, names
	end
	local reversed = {}
	for i = #STATIONS, 1, -1 do
		table.insert(reversed, STATIONS[i])
	end
	local northStops, northNames = stopsOn(north, reversed)
	local stationList = {}
	for _, st in ipairs(STATIONS) do
		table.insert(stationList, { name = st.name, z = st.z, elevated = st.elevated == true })
	end
	local southStops, southNames = stopsOn(south, STATIONS)

	-- Cycle time, then as many trains as give about the target headway.
	local cycle = 0
	for _, stops in ipairs({ northStops, southStops }) do
		cycle = cycle + settings.TerminalDwell
		for i = 1, #stops - 1 do
			cycle = cycle + hopTime(math.abs(stops[i + 1] - stops[i]), settings.Speed, settings.Accel)
			if i + 1 < #stops then
				cycle = cycle + settings.Dwell
			end
		end
	end
	local count = math.max(1, math.floor(cycle / settings.Headway + 0.5))
	local rng = Random.new(1986)
	local trains = {}
	for t = 1, count do
		local cars = {}
		for c = 1, settings.Cars do
			table.insert(cars, makeSubwayCar(vehicles, string.format("Line1_T%d_Car%d", t, c), rng).Name)
		end
		table.insert(trains, cars)
	end
	print(string.format("[Transit] Line 1: %d trains of %d cars, a train every %.0f s (round trip %.0f s)", count, settings.Cars, cycle / count, cycle))
	return {
		{
			name = "Line1",
			kind = "subway",
			paths = { encodePoints(north), encodePoints(south) },
			signs = { 1, -1 }, -- car order / facing along each path (trains always face north)
			dests = { "FINCH", SOUTH_TERMINUS },
			stops = { northStops, southStops },
			stopNames = { northNames, southNames },
			trains = trains,
			carLength = SUB_LEN,
			carGap = SUB_GAP,
			carWidth = SUB_W,
			carHeight = SUB_H,
			speed = settings.Speed,
			accel = settings.Accel,
			dwell = settings.Dwell,
			terminalDwell = settings.TerminalDwell,
			headway = cycle / count,
			platformX = LINE_X,
			sidePlatformX = { DUNDAS = { LINE_X + TRACK + 12, LINE_X - TRACK - 12 } },
			stations = stationList,
		},
	}
end

-- King St: eastbound in one inner lane, westbound in the other, with U-turns.
-- A vehicle loop along a road: out in one lane, U-turn, back in the other lane,
-- U-turn. spec = { name, kind, lane (offset from the centre line), stopEvery,
-- signText, markerText, markerColour, count, speed, accel, dwell, dest, shelters }
local function roadLoopRoute(vehicles, folder, road, spec)
	local lane = spec.lane
	local y = Util.ROAD_TOP + 1.2
	local pts = road.points
	local loop = {}
	local function offsetPoint(i, side)
		local a = pts[math.max(1, i - 1)]
		local b = pts[math.min(#pts, i + 1)]
		local d = (b - a).Unit
		local normal = Vector2.new(-d.Y, d.X)
		local p = pts[i] + normal * side * lane
		return V3(p.X, y, p.Y), d
	end
	for i = 1, #pts do
		table.insert(loop, (offsetPoint(i, 1)))
	end
	local function uturn(i, fromSide)
		local centre = pts[i]
		local _, d = offsetPoint(i, 1)
		local normal = Vector2.new(-d.Y, d.X)
		for k = 1, 7 do
			local a = math.pi * k / 8
			local off = normal * (fromSide * math.cos(a) * lane) + d * (math.sin(a) * lane * (i == #pts and 1 or -1))
			local p = centre + off
			table.insert(loop, V3(p.X, y, p.Y))
		end
	end
	uturn(#pts, 1)
	for i = #pts, 1, -1 do
		table.insert(loop, (offsetPoint(i, -1)))
	end
	uturn(1, -1)
	table.insert(loop, loop[1])

	local s = lengths(loop)
	local total = s[#s]
	local stops = {}
	for d = spec.stopEvery * 0.5, total - 60, spec.stopEvery do
		table.insert(stops, d)
	end
	-- A stop pole (and maybe a shelter) on the kerb next to each stop.
	local labelSpots = {}
	for _, stop in ipairs(stops) do
		for i = 1, #loop - 1 do
			if s[i] <= stop and s[i + 1] >= stop then
				local a, b = loop[i], loop[i + 1]
				local p = a:Lerp(b, (stop - s[i]) / math.max(s[i + 1] - s[i], 1e-3))
				local dir = (b - a).Unit
				local right = V3(-dir.Z, 0, dir.X)
				local kerb = p + right * (road.width / 2 - lane + 2)
				Util.cylinder(folder, 9, 0.3, CFrame.new(kerb.X, Util.WALK_TOP + 4.5, kerb.Z), Color3.fromRGB(220, 220, 220), M.Metal, true)
				local flag = Util.deco(folder, V3(0.15, 1.8, 2.4), CFrame.new(kerb.X, Util.WALK_TOP + 8.2, kerb.Z), TTC_RED, M.SmoothPlastic)
				for _, face in ipairs({ Enum.NormalId.Left, Enum.NormalId.Right }) do
					Util.sign(flag, face, spec.signText, Color3.fromRGB(255, 255, 255), Enum.Font.GothamBlack)
				end
				-- Stops come in pairs (one each direction): one map label per pair.
				local labelled = false
				for _, q in ipairs(labelSpots) do
					if (q - kerb).Magnitude < 90 then
						labelled = true
					end
				end
				if not labelled then
					table.insert(labelSpots, kerb)
					marker(flag, spec.markerText, spec.markerColour, 420)
				end
				if spec.shelters then
					-- Shelter a little further from the kerb, its open side to the road.
					local shelterAt = p + right * (road.width / 2 - lane + road.walk * 0.6)
					if Util.get(shelterAt.X, shelterAt.Z) == Util.WALK then
						local towardRoad = Vector2.new(-right.X, -right.Z)
						local base = Util.groundCF(Vector2.new(shelterAt.X, shelterAt.Z), towardRoad, Util.WALK_TOP)
						Util.deco(folder, V3(10, 0.3, 4), base * CFrame.new(0, 8, 0), Color3.fromRGB(50, 50, 52), M.Metal)
						local back = Util.solid(folder, V3(10, 7.5, 0.2), base * CFrame.new(0, 4, 1.9), Color3.fromRGB(180, 200, 205), M.Glass)
						back.Transparency = 0.6
						Util.solid(folder, V3(7, 0.4, 1.4), base * CFrame.new(0, 2, 1.1), Color3.fromRGB(60, 60, 62), M.Metal)
						for _, x in ipairs({ -4.9, 4.9 }) do
							Util.deco(folder, V3(0.3, 8, 0.3), base * CFrame.new(x, 4, 1.8), Color3.fromRGB(50, 50, 52), M.Metal)
						end
					end
				end
				break
			end
		end
	end
	local cars = {}
	for c = 1, spec.count do
		table.insert(cars, makeCar(vehicles, spec.name .. "_" .. c, spec.kind, spec.dest).Name)
	end
	return {
		name = spec.name,
		kind = spec.kind,
		loop = true,
		points = encodePoints(loop),
		stops = stops,
		cars = cars,
		carLength = CAR_LEN,
		carGap = 0,
		singleCars = true, -- each vehicle runs on its own, spread evenly round the loop
		speed = spec.speed,
		accel = spec.accel,
		dwell = spec.dwell,
		offset = 0,
	}
end

local function findRoad(test)
	for _, road in ipairs(Roads.list) do
		if test(road) then
			return road
		end
	end
	return nil
end

-- King St streetcar and the bus routes.
local function surfaceRoutes(vehicles, folder)
	local routes = {}
	local king = findRoad(function(road)
		return road.name == "King St"
	end)
	if king then
		table.insert(routes, roadLoopRoute(vehicles, folder, king, {
			name = "King504", kind = "streetcar", lane = king.width / 8, stopEvery = 260,
			signText = "TTC 504", markerText = "🚋 504 KING", markerColour = Color3.fromRGB(150, 20, 30),
			count = 2, speed = 34, accel = 6, dwell = 7, dest = "504 KING",
		}))
	end
	-- Buses run in the lane next to the centre line, clear of cars parked at the kerb.
	local bay = findRoad(function(road)
		return road.name == "Bay St"
	end)
	if bay then
		table.insert(routes, roadLoopRoute(vehicles, folder, bay, {
			name = "Bus6", kind = "bus", lane = bay.width / 8, stopEvery = 230,
			signText = "TTC 6 BAY", markerText = "🚌 6 BAY", markerColour = Color3.fromRGB(190, 40, 40),
			count = 3, speed = 40, accel = 7, dwell = 6, dest = "6 BAY", shelters = true,
		}))
	end
	local yonge = findRoad(function(road)
		return road.name == "Yonge St North"
	end)
	if yonge then
		table.insert(routes, roadLoopRoute(vehicles, folder, yonge, {
			name = "Bus97", kind = "bus", lane = yonge.width / 8, stopEvery = 240,
			signText = "TTC 97 YONGE", markerText = "🚌 97 YONGE", markerColour = Color3.fromRGB(190, 40, 40),
			count = 2, speed = 40, accel = 7, dwell = 6, dest = "97 YONGE", shelters = true,
		}))
	end
	local ocean = findRoad(function(road)
		return road.kind == "boulevard"
	end)
	if ocean then
		table.insert(routes, roadLoopRoute(vehicles, folder, ocean, {
			name = "BusBeach", kind = "bus", lane = ocean.width / 4, stopEvery = 220,
			signText = "BEACH SHUTTLE", markerText = "🚌 BEACH", markerColour = Color3.fromRGB(230, 100, 140),
			count = 2, speed = 36, accel = 7, dwell = 6, dest = "C BEACH", shelters = true,
		}))
	end
	return routes
end

---------------------------------------------------------------------------
-- Build
---------------------------------------------------------------------------
function Transit.build(folder)
	local line = Instance.new("Folder")
	line.Name = "Line1"
	line.Parent = folder
	buildLine(line)
	for _, station in ipairs(STATIONS) do
		local f = Instance.new("Folder")
		f.Name = station.name
		f.Parent = folder
		if station.elevated then
			buildElevatedStation(f, station)
		else
			buildStation(f, station, state.entrances[station] or {})
		end
	end

	local vehicles = Instance.new("Folder")
	vehicles.Name = "Vehicles"
	vehicles.Parent = folder
	local routes = subwayRoutes(vehicles)
	local stops = Instance.new("Folder")
	stops.Name = "SurfaceStops"
	stops.Parent = folder
	for _, route in ipairs(surfaceRoutes(vehicles, stops)) do
		table.insert(routes, route)
	end
	-- Street entrances (where you step onto the top stair), for the HUD guide.
	local entranceList = {}
	for _, station in ipairs(STATIONS) do
		for _, e in ipairs(state.entrances[station] or {}) do
			table.insert(entranceList, { name = station.name, x = e.spot.X, y = Util.WALK_TOP, z = e.spot.Y - 20 * e.sz })
		end
		local L = state.links and state.links[station]
		if L and L.stair then
			table.insert(entranceList, { name = station.name, x = L.stair.xTop - 2, y = Util.WALK_TOP, z = (L.stair.z0 + L.stair.z1) / 2 })
		end
		if station.elevated then
			table.insert(entranceList, { name = station.name, x = LINE_X, y = Util.WALK_TOP, z = station.z + PORT_HALF + 21 })
		end
	end
	local entranceData = Instance.new("StringValue")
	entranceData.Name = "SubwayEntrances"
	entranceData.Value = HttpService:JSONEncode(entranceList)
	entranceData.Parent = ReplicatedStorage

	-- Service clock: the server decides when Line 1 is delayed. Clients run the
	-- trains on "service time" = server time minus the delay so far, so every train
	-- slows to a stop together, holds, and moves off again (they never bunch up or
	-- overlap), and the boards and announcements all read the same numbers.
	-- Published as JSON: { offset = delay from events already folded in,
	-- events = { { t0, ramp, hold, kind } } }.
	do
		local delays = Config.Transit.Delays
		local clockValue = Instance.new("StringValue")
		clockValue.Name = "TransitClock"
		local clock = { offset = 0, events = {} }
		clockValue.Value = HttpService:JSONEncode(clock)
		clockValue.Parent = ReplicatedStorage
		local rng = Random.new()
		task.spawn(function()
			while true do
				task.wait(delays.CheckEvery)
				local now = Workspace:GetServerTimeNow()
				local keep, active = {}, false
				for _, e in ipairs(clock.events) do
					local finish = e.t0 + 2 * e.ramp + e.hold
					if now > finish + 60 then
						clock.offset = clock.offset + e.ramp + e.hold
					else
						table.insert(keep, e)
						if now < finish then
							active = true
						end
					end
				end
				clock.events = keep
				if not active then
					local roll, acc = rng:NextNumber(), 0
					for _, kind in ipairs(delays.Kinds) do
						acc = acc + kind.Chance
						if roll < acc then
							local length = rng:NextNumber(kind.Min, kind.Max)
							local ramp = delays.Ramp
							table.insert(clock.events, { t0 = now + 4, ramp = ramp, hold = math.max(0, length - ramp), kind = kind.Name })
							print(string.format("[Transit] %s: Line 1 held for %.0f s", kind.Name, length))
							break
						end
					end
				end
				clockValue.Value = HttpService:JSONEncode(clock)
			end
		end)
	end

	local data = Instance.new("StringValue")
	data.Name = "TransitRoutes"
	data.Value = HttpService:JSONEncode(routes)
	data.Parent = ReplicatedStorage

	-- Startup self-check: can a player walk from each street entrance down to the
	-- platform? Prints one line per entrance in Output.
	task.delay(6, function()
		local PathfindingService = game:GetService("PathfindingService")
		for _, station in ipairs(STATIONS) do
			for i, e in ipairs(state.entrances[station] or {}) do
				local from = V3(e.spot.X, Util.WALK_TOP + 3, e.spot.Y - 18.5 * e.sz)
				local to = V3(LINE_X + (station.name == "DUNDAS" and e.sd * 35 or 3), state.railAt(station.z) + FLOOR_UP + 3, station.z)
				local path = PathfindingService:CreatePath({ AgentRadius = 1.5, AgentHeight = 5, AgentCanJump = true, WaypointSpacing = 6 })
				local ok, err = pcall(function()
					path:ComputeAsync(from, to)
				end)
				local status = ok and path.Status.Name or ("error: " .. tostring(err))
				print(string.format("[Transit] path check %s entrance %d -> platform: %s", station.name, i, status))
			end
			local L = state.links and state.links[station]
			if L then
				local from = V3(L.x, CONCOURSE + 3, L.mallZ + 20)
				local to = V3(LINE_X + (station.name == "DUNDAS" and -35 or 3), state.railAt(station.z) + FLOOR_UP + 3, station.z)
				local path = PathfindingService:CreatePath({ AgentRadius = 1.5, AgentHeight = 5, AgentCanJump = true, WaypointSpacing = 6 })
				local ok, err = pcall(function()
					path:ComputeAsync(from, to)
				end)
				print(string.format("[Transit] path check %s Eaton Centre concourse -> platform: %s", station.name, ok and path.Status.Name or ("error: " .. tostring(err))))
				if L.stair then
					local st = L.stair
					local from2 = V3(st.xTop - 3, Util.WALK_TOP + 3, (st.z0 + st.z1) / 2)
					local path2 = PathfindingService:CreatePath({ AgentRadius = 1.5, AgentHeight = 5, AgentCanJump = true, WaypointSpacing = 6 })
					local ok2, err2 = pcall(function()
						path2:ComputeAsync(from2, to)
					end)
					print(string.format("[Transit] path check %s north-west corner stair -> platform: %s", station.name, ok2 and path2.Status.Name or ("error: " .. tostring(err2))))
				end
			end
		end
	end)

	-- Spaces underground where players are allowed (not "in the water").
	local zones = {}
	for _, h in ipairs(state.holes) do
		table.insert(zones, { min = h.min - V3(2, 2, 2), max = h.max + V3(2, 6, 2) })
	end
	return { safeZones = zones }
end

-- Where each street entrance meets the sidewalk (after Transit.layout), so
-- street furniture built later can keep its mouth clear. x, z: the top step;
-- sz: which way it faces (the street is at z - 26 * sz); half: half its width.
function Transit.entranceMouths()
	local list = {}
	for _, entrances in pairs(state.entrances or {}) do
		for _, e in ipairs(entrances) do
			table.insert(list, { x = e.spot.X, z = e.spot.Y - 20 * e.sz, sz = e.sz, half = 23 })
		end
	end
	return list
end

return Transit
