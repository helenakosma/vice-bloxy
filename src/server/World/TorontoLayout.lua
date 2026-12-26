-- Toronto master layout (Phase 5): where everything in Toronto goes, built on
-- Yonge Street and TTC Line 1. Every other Toronto module reads from here.
--
-- Scale convention
--   * Anything at human level is about 0.3 m per stud (people, streets, buildings,
--     cars; storeys are 10 studs).
--   * Distances between places are compressed by zone, so the line stays rideable:
--       downtown (Union..Bloor)   700 studs per real km
--       midtown  (Bloor..Eglinton) 450 studs per km
--       north    (Eglinton..Finch) 350 studs per km
--     Station positions come from OpenStreetMap coordinates measured along Yonge.
--   * North is -Z. Yonge Street runs straight north-south at x = YONGE_X, with
--     Line 1 directly underneath. Union sits on the harbour at z = -1000.
local T = {}

T.YONGE_X = 100
-- Bay St sits west enough to leave James St (a pedestrian lane) between it and
-- the Eaton Centre, whose floor plan is built at 0.5 studs per real foot.
T.BAY_X = -325
-- The Eaton Centre is built at true scale (1 stud per foot, Roblox characters are
-- about 5 studs tall), so the west side of downtown sits further out: University
-- Ave and Bathurst St move west with Bay St (the expressway moves too, Layout).
T.EATON_SCALE = 1 -- studs per plan foot
T.UNIVERSITY_X = -520
T.BATHURST_X = -790
T.BOUNDS = { minX = -1150, maxX = 1150, minZ = -8300, maxZ = -800 }
T.WATERFRONT_Z = -836 -- Queens Quay, along the harbour
T.FRONT_Z = -1040 -- Front St (Union Station's street)

-- Line 1, north to south (z from OpenStreetMap, scaled by zone).
-- tier: "major" (two entrances), "standard", "minor" (one entrance).
local C = Color3.fromRGB
T.STATIONS = {
	{ name = "FINCH", z = -7864, tier = "major", tile = C(210, 196, 120) },
	{ name = "NORTH YORK CENTRE", z = -7364, tier = "major", tile = C(170, 190, 210) },
	{ name = "SHEPPARD-YONGE", z = -7078, tier = "major", tile = C(220, 180, 70) },
	{ name = "YORK MILLS", z = -6387, tier = "standard", tile = C(150, 180, 140) },
	{ name = "LAWRENCE", z = -5691, tier = "standard", tile = C(200, 150, 120) },
	{ name = "EGLINTON", z = -4921, tier = "major", tile = C(120, 140, 200) },
	{ name = "DAVISVILLE", z = -4477, tier = "minor", tile = C(200, 200, 190) },
	{ name = "ST CLAIR", z = -3960, tier = "standard", tile = C(110, 170, 160) },
	{ name = "SUMMERHILL", z = -3626, tier = "minor", tile = C(190, 170, 140) },
	{ name = "ROSEDALE", z = -3354, tier = "minor", tile = C(150, 170, 120) },
	{ name = "BLOOR-YONGE", z = -3054, tier = "major", tile = C(230, 210, 120) },
	{ name = "WELLESLEY", z = -2630, tier = "standard", tile = C(210, 140, 160) },
	{ name = "COLLEGE", z = -2247, tier = "standard", tile = C(150, 120, 170) },
	{ name = "DUNDAS", z = -1911, tier = "major", tile = C(230, 150, 70) },
	{ name = "QUEEN", z = -1616, tier = "major", tile = C(120, 160, 200) },
	{ name = "KING", z = -1293, tier = "major", tile = C(180, 120, 110) },
	{ name = "UNION", z = -1000, tier = "major", tile = C(200, 120, 90) },
}

-- Zone boundaries: halfway between the stations either side.
T.MIDTOWN_FROM_Z = -5306 -- Lawrence / Eglinton
T.DOWNTOWN_FROM_Z = -3204 -- Rosedale / Bloor

function T.zoneAt(z)
	if z > T.DOWNTOWN_FROM_Z then
		return "downtown"
	elseif z > T.MIDTOWN_FROM_Z then
		return "midtown"
	end
	return "north"
end

---------------------------------------------------------------------------
-- Streets
---------------------------------------------------------------------------
-- East-west streets crossing Yonge: { name, z, kind, x0, x1 }.
local W, E = T.BOUNDS.minX + 40, T.BOUNDS.maxX - 40
T.EAST_WEST = {
	{ "Steeles Ave", -8240, "arterial", W, E },
	{ "Finch Ave", -7864, "arterial", W, E },
	{ "Park Home Ave", -7364, "street", T.BATHURST_X, 850 },
	{ "Sheppard Ave", -7078, "arterial", W, E },
	{ "York Mills Rd", -6387, "arterial", W, E },
	{ "Lawrence Ave", -5691, "arterial", W, E },
	{ "Eglinton Ave", -4921, "arterial", W, E },
	{ "Davisville Ave", -4477, "street", T.BATHURST_X, 850 },
	{ "St Clair Ave", -3960, "arterial", W, E },
	{ "Summerhill Ave", -3626, "street", T.BATHURST_X, 850 },
	{ "Crescent Rd", -3354, "street", T.BATHURST_X, 850 },
	{ "Bloor St", -3054, "arterial", W, E },
	{ "Wellesley St", -2630, "street", T.UNIVERSITY_X, 1060 }, -- ends at Queen's Park; Hoskin and Harbord carry on west (World/UofT)
	{ "College St", -2247, "arterial", W, E },
	{ "Gerrard St", -2080, "street", T.BATHURST_X, 1060 },
	{ "Dundas St", -1911, "arterial", W, E },
	{ "Shuter St", -1760, "street", 100, 1060 }, -- starts at Yonge (its centre line, like the other T junctions), east only
	{ "Queen St", -1616, "arterial", W, E },
	{ "Richmond St", -1508, "street", T.BATHURST_X, 1060 },
	{ "Adelaide St", -1400, "street", T.BATHURST_X, 1060 },
	{ "King St", -1293, "arterial", W, E },
	{ "Wellington St", -1165, "street", T.BATHURST_X, 1060 },
	{ "Front St", T.FRONT_Z, "arterial", W, E },
	{ "Queens Quay", T.WATERFRONT_Z, "arterial", W, E },
}

-- North-south streets: { name, kind, points = { {x, z}, ... } } (south to north).
T.NORTH_SOUTH = {
	{ "Yonge St", "yonge", { { T.YONGE_X, T.WATERFRONT_Z }, { T.YONGE_X, T.MIDTOWN_FROM_Z } } },
	{ "Yonge St North", "yongeNorth", { { T.YONGE_X, T.MIDTOWN_FROM_Z }, { T.YONGE_X, -8240 } } },
	{ "University Ave", "arterial", { { T.UNIVERSITY_X, T.FRONT_Z }, { T.UNIVERSITY_X, -3054 } } },
	{ "Avenue Rd", "avenue", { { T.UNIVERSITY_X, -3054 }, { -185, -3960 }, { -170, -4921 }, { -200, -5691 }, { -230, -6387 } } },
	{ "Bay St", "avenue", { { T.BAY_X, T.WATERFRONT_Z }, { T.BAY_X, -3054 } } },
	{ "Church St", "street", { { 303, T.WATERFRONT_Z }, { 303, -3054 } } },
	{ "Jarvis St", "street", { { 464, T.WATERFRONT_Z }, { 464, -3054 } } },
	{ "Mount Pleasant Rd", "avenue", { { 464, -3054 }, { 430, -3960 }, { 420, -4921 }, { 420, -5691 } } },
	{ "Sherbourne St", "street", { { 650, T.WATERFRONT_Z }, { 650, -3054 } } },
	{ "Parliament St", "street", { { 900, T.WATERFRONT_Z }, { 900, -3054 } } },
	{ "Bathurst St", "arterial", { { T.BATHURST_X, T.FRONT_Z }, { T.BATHURST_X, -8240 } } },
	{ "Bayview Ave", "arterial", { { 850, -3354 }, { 850, -8240 } } },
	{ "Beecroft Rd", "street", { { -160, -7078 }, { -160, -7864 } } },
	{ "Doris Ave", "street", { { 300, -7078 }, { 300, -7864 } } },
	{ "West Edge Rd", "arterial", { { T.BOUNDS.minX + 50, T.WATERFRONT_Z }, { T.BOUNDS.minX + 50, -8240 } } },
	{ "East Edge Rd", "arterial", { { T.BOUNDS.maxX - 50, T.WATERFRONT_Z }, { T.BOUNDS.maxX - 50, -8240 } } },
}

-- Highway 401 crosses between Sheppard-Yonge and York Mills (on a deck); the
-- expressway (Allen Road / Spadina corridor) joins it from the south.
T.HWY401_Z = -6900

---------------------------------------------------------------------------
-- Landmark sites (centres are Vector2 x, z; rects are min/max)
---------------------------------------------------------------------------
T.NEEDLE = Vector2.new(-560, -935) -- CN Tower, between Front and the waterfront
T.DOME = Vector2.new(-680, -938) -- Rogers Centre beside it
T.UNION = Vector2.new(-421, -935) -- Union Station on Front St, between Bay and University
T.FINANCIAL = Vector2.new(T.BAY_X, -1293) -- King & Bay
T.CITY_HALL = { minX = -474, maxX = -368, minZ = -1860, maxZ = -1668 } -- Queen & Bay, north-west
T.EATON = { minX = -270, maxX = 57, minZ = -1866, maxZ = -1661 } -- Yonge to James St, Queen to Dundas (stretched below)
-- The passage from the Eaton Centre's concourse to Dundas station leaves the
-- concourse's north edge here (plan feet: u north of Queen St, v west of Yonge).
-- Transit fills in .x (the passage's world x) when it lays the station out.
-- The mall's TMU (Dundas) entrance: the TTC puts it inside the Eaton Centre
-- atrium at the SW corner of Yonge and Dundas, and the leasing plan draws it on
-- Level 2 (one storey below the street, the same level as the station's
-- passages). The passage runs north from the mall's Level 2 corner doors
-- (u, v: plan feet) under Dundas St to the station.
T.EATON_LINK = { station = "DUNDAS", u = 1412, v = 49.5 }
T.SANKOFA = { minX = 142, maxX = 258, minZ = -1866, maxZ = -1787 } -- south-east corner of Yonge & Dundas
-- The billboard buildings round Yonge & Dundas (with the Eaton Centre's corner).
-- "10 Dundas East" (the screens building on the north-east corner) and the TMU
-- campus are set after the shift below, from World/Campus/Data.
T.DUNDAS_NW = { minX = -88, maxX = 57, minZ = -2052, maxZ = -1957 } -- screens facing the square
-- Market Square, the condo block on the north side of Front St East between
-- Church and Jarvis, across from St Lawrence Market: the lot between Front,
-- Wellington, Church and Jarvis (inside their road and sidewalk bands). Only a
-- place for the downtown starter studio's door (Catalog/Locations); nothing is
-- built from it.
T.MARKET_SQUARE = { minX = 327, maxX = 440, minZ = -1141, maxZ = -1082 }
-- The University of Toronto (T.UOFT), Spadina to University Ave, College to
-- Bloor, and the ROM on its north-east corner are set after the shifts below,
-- from World/UofT/Data (true scale, docs/UOFT_CAMPUS.md).
T.YONGE_EGLINTON_CENTRE = Vector2.new(258, -5040) -- walkable mall, north-east of Yonge & Eglinton
T.MEL_LASTMAN = { minX = -130, maxX = 38, minZ = -7335, maxZ = -7125 } -- civic square, west of Yonge
T.NY_TOWERS = { Vector2.new(360, -7240), Vector2.new(420, -7180) } -- twisting condo pair
T.MOUNT_PLEASANT_CEMETERY = { minX = 150, maxX = 800, minZ = -4430, maxZ = -4010 }

---------------------------------------------------------------------------
-- Building height by place: high at King, Bloor, Eglinton and North York Centre,
-- low in York Mills, Lawrence, Summerhill and Rosedale; falls off away from Yonge.
---------------------------------------------------------------------------
local PROFILE = {
	{ -8300, 0.9 }, { -7864, 1.6 }, { -7364, 2.1 }, { -7078, 1.8 }, { -6800, 0.7 },
	{ -6387, 0.5 }, { -6050, 0.3 }, { -5691, 0.5 }, { -5300, 0.7 }, { -4921, 1.8 },
	{ -4477, 0.9 }, { -3960, 1.0 }, { -3626, 0.35 }, { -3354, 0.35 }, { -3054, 2.0 },
	{ -2630, 1.5 }, { -2247, 1.4 }, { -1911, 1.4 }, { -1616, 1.6 }, { -1293, 2.4 },
	{ -1040, 2.0 }, { -800, 1.4 },
}

function T.heightFactor(p)
	local z = p.Y
	local f = PROFILE[1][2]
	for i = 1, #PROFILE - 1 do
		local a, b = PROFILE[i], PROFILE[i + 1]
		if z >= a[1] and z <= b[1] then
			local t = (z - a[1]) / (b[1] - a[1])
			t = t * t * (3 - 2 * t)
			f = a[2] + (b[2] - a[2]) * t
			break
		end
	end
	if z > PROFILE[#PROFILE][1] then
		f = PROFILE[#PROFILE][2]
	end
	local off = math.min(1, math.abs(p.X - T.YONGE_X) / 900)
	return f * (1 - 0.55 * off)
end

-- True near a station on Yonge (where the street gets its detailed buildings).
function T.nearStation(p, radius)
	if math.abs(p.X - T.YONGE_X) > (radius or 160) + 60 then
		return false
	end
	for _, s in ipairs(T.STATIONS) do
		if math.abs(p.Y - s.z) < (radius or 160) then
			return true
		end
	end
	return false
end

---------------------------------------------------------------------------
-- The Eaton Centre block. The real mall is about 1,390 ft from Queen to Dundas;
-- at 0.5 studs per foot that's 695 studs, far more than the distance scale above
-- leaves between the two streets. So the city north of the mall is moved north by
-- GROW studs: Queen St and everything south of it stay put; Dundas St and
-- everything north of it (stations, streets, landmarks, building heights, the map
-- bounds) shift together, so nothing north of Dundas changes shape.
---------------------------------------------------------------------------
T.GROW = 1220
T.GROW_CUT = -1700 -- between Queen St and the old Dundas St
-- The TMU campus block. Real Dundas to Gerrard is 340 m; the distance scale left
-- it 169 studs, too shallow for Gould St and the campus buildings either side
-- (World/Campus, docs/TMU_CAMPUS.md). So Gerrard St and everything north of it
-- moves north another CAMPUS_GROW studs; Dundas St and south stay put. Rects that
-- straddle the cut stretch. Both cuts are in the original (pre-shift) frame.
T.CAMPUS_GROW = 120
T.CAMPUS_CUT = -2000 -- between Dundas St (-1911) and Gerrard St (-2080)

-- The University of Toronto at true scale (1 stud per foot, as the Eaton Centre;
-- World/UofT, docs/UOFT_CAMPUS.md; approved by the user 2026-12-25). Real College
-- to Bloor is 1014 m at St George St, 3327 studs; the distance scale left it 807.
-- So College to Bloor stretches evenly (Wellesley St and its station keep their
-- share of the way) and Bloor and everything north of it moves UOFT_GROW further.
-- College St and south stay put.
T.UOFT_BAND_FROM = -2247 -- College St (pre-shift)
T.UOFT_BAND_TO = -3054 -- Bloor St
T.UOFT_BAND = 3327
T.UOFT_GROW = T.UOFT_BAND - (T.UOFT_BAND_FROM - T.UOFT_BAND_TO)

local function shiftZ0(z)
	if z < T.UOFT_BAND_TO then
		return z - T.GROW - T.CAMPUS_GROW - T.UOFT_GROW
	elseif z < T.UOFT_BAND_FROM then
		local s = T.UOFT_BAND / (T.UOFT_BAND_FROM - T.UOFT_BAND_TO)
		return math.floor(T.UOFT_BAND_FROM - T.GROW - T.CAMPUS_GROW + (z - T.UOFT_BAND_FROM) * s + 0.5)
	elseif z < T.CAMPUS_CUT then
		return z - T.GROW - T.CAMPUS_GROW
	elseif z < T.GROW_CUT then
		return z - T.GROW
	end
	return z
end

-- East-west, the same campus needs Queen's Park to Spadina Ave at true scale
-- (797 m, 2615 studs) where the map had 270 studs from University Ave to
-- Bathurst St. So everything west of University Ave moves west: the strip from
-- University to Bathurst widens evenly to WEST_GROW + 270 studs, and Bathurst and
-- everything west of it (the expressway, the west edge) moves WEST_GROW. Spadina
-- Ave is new, 270 studs east of Bathurst (World/UofT/Data). University Ave and
-- east stay put. The CN Tower, the Rogers Centre and HTO Park, in the widened
-- strip, are placed at their real spacing instead (below).
T.WEST_FROM = -520 -- University Ave (pre-shift)
T.WEST_TO = -790 -- Bathurst St
T.WEST_GROW = 2593

local function shiftX0(x)
	if x < T.WEST_TO then
		return x - T.WEST_GROW
	elseif x < T.WEST_FROM then
		return T.WEST_FROM + (x - T.WEST_FROM) * (T.WEST_FROM - T.WEST_TO + T.WEST_GROW) / (T.WEST_FROM - T.WEST_TO)
	end
	return x
end

-- Downtown at true scale (option 2, approved by the user 2026-12-25;
-- docs/TMU_CAMPUS.md). On top of the cuts above, three more stretches put the
-- streets at their real OpenStreetMap distances, 1 stud per foot:
--   * Queens Quay to Queen St (1214 m along Yonge): Front, Wellington, King,
--     Adelaide, Richmond and Queen at their real distances north of Queens Quay.
--     Queens Quay, the lake and everything south of it stay put.
--   * Queen to Dundas keeps its length (the Eaton Centre, 1515 studs; real 453 m
--     is 1486), so the mall, Dundas and Queen stations move north whole.
--   * Dundas to Gerrard (320 m) and Gerrard to College/Carlton (267 m), for TMU.
--     College and everything north of it move north together.
--   * East of Yonge: Church St 300 m and Jarvis St 519 m east of Yonge; everything
--     east of Jarvis moves east with it.
-- TRUE_Z knots are { z after the cuts above, true z }, south to north; TRUE_X
-- knots { x after the cut above, true x }, west to east. Between knots the map
-- is linear; past the last knot everything moves with it.
T.TRUE_Z = {
	{ -836, -836 }, -- Queens Quay
	{ -1040, -2702 }, -- Front St (569 m north of Queens Quay)
	{ -1165, -3085 }, -- Wellington St (686 m)
	{ -1293, -3585 }, -- King St (838 m)
	{ -1400, -4063 }, -- Adelaide St (984 m)
	{ -1508, -4543 }, -- Richmond St (1130 m)
	{ -1616, -4819 }, -- Queen St (1214 m)
	{ -3131, -6334 }, -- Dundas St
	{ -3420, -7384 }, -- Gerrard St (320 m north of Dundas at Yonge)
	{ -3587, -8260 }, -- College St / Carlton St (587 m)
}
T.TRUE_X = {
	{ 100, 100 }, -- Yonge St
	{ 303, 1084 }, -- Church St (300 m east of Yonge)
	{ 464, 1803 }, -- Jarvis St (519 m)
}

-- Piecewise linear through knots; constant offset outside them. ascending: the
-- knots' first values grow (x); otherwise they fall (z, north is -z).
local function through(knots, v, ascending)
	local first, last = knots[1], knots[#knots]
	local before = ascending and v <= first[1] or (not ascending and v >= first[1])
	if before then
		return v - first[1] + first[2]
	end
	for i = 1, #knots - 1 do
		local a, b = knots[i], knots[i + 1]
		local inside = ascending and v <= b[1] or (not ascending and v >= b[1])
		if inside then
			return math.floor(a[2] + (v - a[1]) * (b[2] - a[2]) / (b[1] - a[1]) + 0.5)
		end
	end
	return v - last[1] + last[2]
end

-- trueZ / trueX: from the frame after the earlier cuts (UofT and Campus data,
-- older constants in other modules) to the true-scale frame. shiftZ / shiftX:
-- from the original frame (the tables above) to the true-scale frame.
function T.trueZ(z)
	return through(T.TRUE_Z, z, false)
end
function T.trueX(x)
	return through(T.TRUE_X, x, true)
end
function T.shiftZ(z)
	return T.trueZ(shiftZ0(z))
end
function T.shiftX(x)
	return T.trueX(shiftX0(x))
end

do
	local sz, sx = T.shiftZ, T.shiftX
	local K = 3.2808 -- studs per metre (1 stud per foot)
	T.BOUNDS.maxX = sx(T.BOUNDS.maxX)
	T.WATERFRONT_Z = sz(T.WATERFRONT_Z)
	T.FRONT_Z = sz(T.FRONT_Z)
	T.BOUNDS.minX = sx(T.BOUNDS.minX)
	T.BATHURST_X = sx(T.BATHURST_X)
	T.BOUNDS.minZ = sz(T.BOUNDS.minZ)
	T.MIDTOWN_FROM_Z = sz(T.MIDTOWN_FROM_Z)
	T.DOWNTOWN_FROM_Z = sz(T.DOWNTOWN_FROM_Z)
	T.HWY401_Z = sz(T.HWY401_Z)
	for _, s in ipairs(T.STATIONS) do
		s.z = sz(s.z)
	end
	for _, street in ipairs(T.EAST_WEST) do
		street[2] = sz(street[2])
		street[4], street[5] = sx(street[4]), sx(street[5])
	end
	for _, street in ipairs(T.NORTH_SOUTH) do
		for i, pt in ipairs(street[3]) do
			street[3][i] = { sx(pt[1]), sz(pt[2]) }
		end
	end
	for _, pt in ipairs(PROFILE) do
		pt[1] = sz(pt[1])
	end
	-- Rects north of the cut move whole; the Eaton Centre's north edge moves with
	-- Dundas, so the block stretches. City Hall stays at Queen & Bay.
	for _, key in ipairs({ "EATON", "SANKOFA", "DUNDAS_NW", "MEL_LASTMAN", "MOUNT_PLEASANT_CEMETERY", "MARKET_SQUARE" }) do
		local r = T[key]
		r.minZ, r.maxZ = sz(r.minZ), sz(r.maxZ)
		r.minX, r.maxX = sx(r.minX), sx(r.maxX)
	end
	-- Points: the Yonge-Eglinton Centre and the North York towers stand on Yonge's
	-- frontage, so they keep their distance from Yonge.
	for _, key in ipairs({ "YONGE_EGLINTON_CENTRE", "NEEDLE", "DOME", "UNION", "FINANCIAL" }) do
		T[key] = Vector2.new(T[key].X, sz(T[key].Y))
	end
	for i, v in ipairs(T.NY_TOWERS) do
		T.NY_TOWERS[i] = Vector2.new(v.X, sz(v.Y))
	end
	-- Shuter St meets Yonge 184 m north of Queen, 41% of the way to Dundas (OpenStreetMap).
	local queenZ, dundasZ = sz(-1616), sz(-1911)
	for _, street in ipairs(T.EAST_WEST) do
		if street[1] == "Shuter St" then
			street[2] = math.floor(queenZ + (dundasZ - queenZ) * 0.406)
		end
	end
	-- City Hall keeps its size at Queen & Bay, 52 studs north of Queen's centre.
	T.CITY_HALL.minZ, T.CITY_HALL.maxZ = queenZ - 52 - 192, queenZ - 52
	-- Market Square: the whole lot between Church, Jarvis, Front and Wellington
	-- (inside their road and sidewalk bands, Roads.KINDS street 24 and arterial 42).
	T.MARKET_SQUARE = { minX = sx(303) + 24, maxX = sx(464) - 24, minZ = sz(-1165) + 24, maxZ = T.FRONT_Z - 42 }
	-- Sankofa Square (Yonge-Dundas Square): from Yonge's east sidewalk to Victoria
	-- St's west sidewalk (Victoria is 102 m east of Yonge), Dundas St's south
	-- sidewalk to Dundas Square, 58 m south (OpenStreetMap).
	T.SANKOFA = { minX = T.YONGE_X + 40, maxX = T.YONGE_X + math.floor(102 * K) - 24, minZ = dundasZ + 42, maxZ = dundasZ + 42 + 190 }
	-- The screens building west of Yonge keeps its depth on Dundas (the cut
	-- would stretch it to Gerrard); the rest of that block fills with city.
	T.DUNDAS_NW.minZ = T.DUNDAS_NW.maxZ - 95
	-- The CN Tower, the Rogers Centre (and HTO Park, Shared/Regions) at their real
	-- share of University Ave to Spadina Ave along Front St (OpenStreetMap, 880 m
	-- there; docs/UOFT_CAMPUS.md).
	-- North-south, at their real distance south of Front St (OpenStreetMap, in the
	-- Yonge-aligned frame): the CN Tower 188 m, the Rogers Centre 263 m, Union
	-- Station's building 92 m (its centre) and the Line 1 platform 67 m.
	T.NEEDLE = Vector2.new(-1575, math.floor(T.FRONT_Z + 188 * K))
	T.DOME = Vector2.new(-2129, math.floor(T.FRONT_Z + 263 * K))
	T.UNION = Vector2.new(T.UNION.X, math.floor(T.FRONT_Z + 92 * K))
	for _, s in ipairs(T.STATIONS) do
		if s.name == "UNION" then
			s.z = math.floor(T.FRONT_Z + 67 * K)
		end
	end
end

---------------------------------------------------------------------------
-- The University of Toronto at true scale (docs/UOFT_CAMPUS.md): its streets
-- (Spadina Ave, St George St, Huron St, Devonshire Pl, Hoskin Ave, Harbord St,
-- Sussex Ave, Willcocks St) and the campus lots between College, Bloor, Spadina
-- and University. From OpenStreetMap by tools/geo/uoft_campus.py, already in the
-- shifted frame. T.ROM is the museum's crystal, on Bloor at the north end of the
-- ROM's real footprint (the rest of the footprint is built from its outline).
---------------------------------------------------------------------------
do
	local Data = require(script.Parent.UofT.Data)
	local c = Data.campus
	T.UOFT = { minX = c.minX, maxX = c.maxX, minZ = c.minZ, maxZ = c.maxZ }
	for _, s in ipairs(Data.ns) do
		table.insert(T.NORTH_SOUTH, { s[1], s[2], { { s[3], s[4] }, { s[3], s[5] } } })
	end
	for _, s in ipairs(Data.ew) do
		table.insert(T.EAST_WEST, { s[1], s[3], s[2], s[4] or T.BATHURST_X, s[5] })
	end
	local x0, z0, x1 = math.huge, math.huge, -math.huge
	for _, b in ipairs(Data.buildings) do
		if b.kind == "rom" then
			for _, r in ipairs(b.rects) do
				x0, z0, x1 = math.min(x0, r[1]), math.min(z0, r[2]), math.max(x1, r[3])
			end
		end
	end
	T.ROM = x0 < math.huge and Vector2.new(math.floor((x0 + x1) / 2), z0 + 46) or Vector2.new(-760, c.minZ + 46)
end

---------------------------------------------------------------------------
-- Toronto Metropolitan University at true scale (docs/TMU_CAMPUS.md): Yonge to
-- Jarvis, Dundas to Wood St. From OpenStreetMap by tools/geo/tmu_campus.py, in
-- this frame. Its streets (Victoria, Bond, Dalhousie and Mutual from Queen St,
-- Gould, McGill, Granby, Wood, Sheard) join the city's; Gould St from Yonge to
-- Bond and Victoria St north of Dundas are pedestrian (T.GOULD, T.VICTORIA_WALK).
---------------------------------------------------------------------------
do
	local Data = require(script.Parent.Campus.Data)
	local function rect(b)
		return { minX = b[1], minZ = b[2], maxX = b[3], maxZ = b[4] }
	end
	T.TMU = rect(Data.area)
	T.GOULD = rect(Data.gould)
	T.VICTORIA_WALK = rect(Data.victoria)
	for _, s in ipairs(Data.ns) do
		table.insert(T.NORTH_SOUTH, { s[1], s[2], { { s[3], s[4] }, { s[3], s[5] } } })
	end
	for _, s in ipairs(Data.ew) do
		table.insert(T.EAST_WEST, { s[1], s[3], s[2], s[4], s[5] })
	end
	local sig = Data.signature
	T.TMU_SLC = rect(sig.slc) -- Student Learning Centre, Yonge & Gould
	T.TMU_KERR = rect(sig.kerr) -- Kerr Hall, Gould to Gerrard, round its quad
	T.TMU_DCC = rect(sig.dcc) -- Daphne Cockwell tower and residence, Church St
	T.TMU_MAC = rect(sig.mac) -- Mattamy Athletic Centre (Maple Leaf Gardens), Church & Carlton
	T.TMU_IMA = rect(sig.ima) -- Image Arts and the Image Centre, on Gould
	T.DUNDAS_NE = rect(sig.tenor) -- "10 Dundas East", the screens on the north-east corner
	-- Left open for Dundas station's east entrance (Transit places it before the
	-- campus builds): on Dundas St just east of Victoria St's pedestrian way. A lot
	-- 46 wide facing Dundas needs ground about 78 deep behind the lot line.
	T.DUNDAS_EAST_ENTRANCE = { minX = T.VICTORIA_WALK.maxX, maxX = T.VICTORIA_WALK.maxX + 52, minZ = Data.area[4] - 78, maxZ = Data.area[4] }
end

return T
