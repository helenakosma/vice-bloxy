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
-- The map runs from the lake to Bloor St (true scale, docs/TRUE_SCALE.md; the
-- user's choice, 2026-12-25). North of Bloor (Rosedale to Finch, Highway 401, the
-- expressway, the North York and midtown landmarks) is kept here but not built
-- while this is false.
T.NORTH_OF_BLOOR = false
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
-- The streets the city is built with are T.STREETS (World/Streets, every named
-- street at its real position, set at the end of the shift block). The two old
-- hand lists below are kept only for the north of Bloor (T.NORTH_OF_BLOOR).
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
-- Dundas Tower (1 Dundas St W), standing on the Eaton Centre: its outline in
-- game studs (frame yonge-1to1-2026-12-26) from OSM way 54777875, 29 levels,
-- 111 m (fetched 2026-12-27). Built by EatonCentre/Exterior.lua.
T.DUNDAS_TOWER = { height = 111, levels = 29, points = { { -109.6, -6255.0 }, { -105.0, -6255.0 }, { -102.0, -6254.2 }, { -99.3, -6252.5 }, { -96.6, -6250.0 }, { -80.0, -6232.9 }, { -43.0, -6195.1 }, { -40.1, -6189.8 }, { -38.9, -6183.9 }, { -39.3, -6178.0 }, { -41.4, -6172.4 }, { -45.0, -6167.6 }, { -73.5, -6139.6 }, { -81.7, -6139.7 }, { -89.9, -6139.9 }, { -219.3, -6142.1 }, { -234.0, -6156.8 }, { -249.0, -6172.2 }, { -252.1, -6177.8 }, { -253.3, -6184.2 }, { -252.3, -6190.5 }, { -249.3, -6196.2 }, { -189.2, -6254.3 }, { -187.0, -6255.8 }, { -184.3, -6256.3 }, { -182.0, -6256.1 }, { -179.0, -6256.0 }, { -135.8, -6255.4 } } }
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
--     is 1486), so the mall, Dundas and Queen stations move north whole. These
--     knots place the mall and the stations; since 2026-12-26 the streets
--     themselves are on their real lines (World/Streets), 6 and 23 studs off.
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
	{ -1616, -4819 }, -- Queen station and the Eaton Centre's Queen end (Queen St itself is at -4825)
	{ -3131, -6334 }, -- Dundas station and the Eaton Centre's Dundas end (Dundas St itself is at -6311)
	{ -3420, -7384 }, -- Gerrard St (320 m north of Dundas at Yonge)
	{ -3587, -8260 }, -- College St / Carlton St (587 m)
	-- Wellesley St and Bloor St at Yonge (OpenStreetMap, the one projection of
	-- tools/geo/frame.py) are added below, once shiftZ0 can place them.
}
-- x: each street's real mean position between Queens Quay and Bloor
-- (tools/geo/frame.py, the Yonge-fitted frame of 2026-12-26), so older pieces placed from these streets land on them.
-- West of Yonge nothing moves: the Eaton Centre, the screens building and
-- Sankofa Square are already true scale against Yonge, and the west streets come
-- from World/Streets (BAY_X, UNIVERSITY_X and BATHURST_X are set below).
T.TRUE_X = {
	{ 100, 100 }, -- Yonge St
	{ 303, 1080 }, -- Church St
	{ 464, 1797 }, -- Jarvis St
	{ 650, 2813 }, -- Sherbourne St
	{ 900, 4176 }, -- Parliament St
}

table.insert(T.TRUE_Z, { shiftZ0(-2630), -9576 }) -- Wellesley St
table.insert(T.TRUE_Z, { shiftZ0(-3054), -11587 }) -- Bloor St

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
	-- True scale (docs/TRUE_SCALE.md): the streets and the places below come from
	-- World/Streets, every named street from the lake to Bloor at its real
	-- position (tools/geo/toronto_streets.py, one projection: tools/geo/frame.py).
	local Streets = require(script.Parent.Streets)
	T.FRAME = Streets.frame
	T.STREETS = Streets.streets
	local b = Streets.bounds
	T.BOUNDS = { minX = b.minX, maxX = b.maxX, minZ = b.minZ, maxZ = b.maxZ }
	-- Where a street's centre line crosses x (its longest run that does).
	local function zOf(name, x)
		for _, st in ipairs(Streets.streets) do
			if st[1] == name then
				local p = st[3]
				for i = 1, #p - 3, 2 do
					local x0, z0, x1, z1 = p[i], p[i + 1], p[i + 2], p[i + 3]
					if x0 ~= x1 and x >= math.min(x0, x1) and x <= math.max(x0, x1) then
						return math.floor(z0 + (x - x0) / (x1 - x0) * (z1 - z0) + 0.5)
					end
				end
			end
		end
		return nil
	end
	T.streetZ = zOf
	-- The old named x positions, now the real streets (mean of their runs
	-- between Front and Bloor; the streets themselves are T.STREETS).
	T.BAY_X, T.UNIVERSITY_X, T.BATHURST_X = -615, -1924, -6690
	-- Where a street's centre line crosses z.
	function T.streetX(name, z)
		for _, st in ipairs(Streets.streets) do
			if st[1] == name then
				local p = st[3]
				for i = 1, #p - 3, 2 do
					local x0, z0, x1, z1 = p[i], p[i + 1], p[i + 2], p[i + 3]
					if z0 ~= z1 and z >= math.min(z0, z1) and z <= math.max(z0, z1) then
						return math.floor(x0 + (z - z0) / (z1 - z0) * (x1 - x0) + 0.5)
					end
				end
			end
		end
		return nil
	end
	T.FRONT_Z = zOf("Front St", T.YONGE_X) or T.FRONT_Z
	local P, R = Streets.places, Streets.rects
	local function rect(r)
		return { minX = r[1], minZ = r[2], maxX = r[3], maxZ = r[4] }
	end
	-- The CN Tower, the Rogers Centre and Union Station's building at their real
	-- centres; the Line 1 platform 67 m south of Front St (OpenStreetMap).
	T.NEEDLE = Vector2.new(P.NEEDLE[1], P.NEEDLE[2])
	T.DOME = Vector2.new(P.DOME[1], P.DOME[2])
	T.UNION = Vector2.new(P.UNION[1], P.UNION[2])
	T.FINANCIAL = Vector2.new(P.FINANCIAL[1], P.FINANCIAL[2]) -- King & Bay
	for _, s in ipairs(T.STATIONS) do
		if s.name == "UNION" then
			s.z = math.floor(T.FRONT_Z + 67 * K)
		end
	end
	-- City Hall (its old size) round the real towers.
	T.CITY_HALL = { minX = P.CITY_HALL[1] - 53, maxX = P.CITY_HALL[1] + 53, minZ = P.CITY_HALL[2] - 96, maxZ = P.CITY_HALL[2] + 96 }
	T.MARKET_SQUARE = rect(R.MARKET_SQUARE) -- on Front St East's north sidewalk
	T.SANKOFA = rect(R.SANKOFA) -- Yonge to Victoria St, Dundas St to Dundas Square
	-- Queen St and Dundas St are on their real lines (unpinned 2026-12-26). The
	-- Eaton Centre doesn't move (its Queen wall is within a stud of the real one);
	-- its lot stops at Dundas's south sidewalk (Roads.KINDS.major: 21 + 12). The
	-- plan is about 1 m longer than the real gap: its Level 2 (under the street)
	-- reaches plan u 1414.5, a stud under that sidewalk, and its Queen corner
	-- (u -8) two studs onto Queen's. The corner block above the street stands
	-- back on the City's building line (EatonCentre/Exterior.lua).
	local dundasAtYonge = zOf("Dundas St", T.YONGE_X)
	if dundasAtYonge then
		T.EATON.minZ = math.max(T.EATON.minZ, dundasAtYonge + 33)
	end
	-- TMU (Dundas) station as it really is (docs/TMU_STATION_PLAN.md, OSM indoor
	-- data fetched 2026-12-27): side platforms one level under the street, 140 m
	-- (z -6622..-6162 at Yonge), centred on the stop positions (81 studs north of
	-- Dundas's centre line). Its track rises to `rail` here (Transit ramps it
	-- from and back to the line's usual depth between College and Queen).
	-- Street entrances (OSM railway=subway_entrance, table in TORONTO_BLOCKS.md):
	-- an open stairwell in Dundas's north sidewalk along the kerb (OSM steps way
	-- 366869020: top at x 3.7, going down east to the southbound concourse's
	-- north end, 1.5 m wide; Street View Aug 2025); and the stairs in Sankofa
	-- Square, whose top step is 32 studs south of Dundas's south building line,
	-- coming down into the northbound concourse. The square's stairs sit 6 studs
	-- east of the real ones (left where the square's canopy was built round them).
	do
		local d = dundasAtYonge or -6311
		for _, s in ipairs(T.STATIONS) do
			if s.name == "DUNDAS" then
				s.z, s.half, s.rail, s.street = d - 81, 230, -22, d
			end
		end
		-- xTop is the top step (the flight's west end). Transit runs it down to
		-- the concourse's west wall. z0..z1 is the flight's width; kerb is Dundas's
		-- north kerb there (major road: 42 wide).
		local kerb = (zOf("Dundas St", 16) or d) - 21
		T.DUNDAS_NW_STAIR = { xTop = 4, z0 = kerb - 6.6, z1 = kerb - 1.6, kerb = kerb }
		T.FIXED_ENTRANCES = {
			DUNDAS = { { name = "Sankofa Square", x = T.YONGE_X + 88, z = d + 33 + 19, sz = -1, style = "open", direct = true } },
		}
	end
	T.HTO_PARK_X, T.SUGAR_BEACH_X = P.HTO_PARK[1], P.SUGAR_BEACH[1]
	-- The map ends at Bloor: Line 1 runs from Union to Bloor-Yonge.
	if not T.NORTH_OF_BLOOR then
		local kept = {}
		for _, s in ipairs(T.STATIONS) do
			if s.z >= sz(-3054) then
				table.insert(kept, s)
			end
		end
		T.STATIONS = kept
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
	local sig = Data.signature
	T.TMU_SLC = rect(sig.slc) -- Student Learning Centre, Yonge & Gould
	T.TMU_KERR = rect(sig.kerr) -- Kerr Hall, Gould to Gerrard, round its quad
	T.TMU_DCC = rect(sig.dcc) -- Daphne Cockwell tower and residence, Church St
	T.TMU_MAC = rect(sig.mac) -- Mattamy Athletic Centre (Maple Leaf Gardens), Church & Carlton
	T.TMU_IMA = rect(sig.ima) -- Image Arts and the Image Centre, on Gould
	T.DUNDAS_NE = rect(sig.tenor) -- "10 Dundas East", the screens on the north-east corner
	-- The two north corners of Yonge & Dundas at their real footprints and
	-- heights: boxes from OSM (RealBlocks/Data/Yonge `landmarks`, cut to the
	-- blocks), dressed with their screens by World/DowntownLandmarks. The lots
	-- are the boxes' bounds; `*_CORNER` is the box on the corner itself, where
	-- the shopfronts and screens go (the rest steps back or follows Dundas's bend).
	local marks = require(script.Parent.RealBlocks.Data.Yonge).landmarks or {}
	local function bounds(boxes)
		local r = { minX = math.huge, minZ = math.huge, maxX = -math.huge, maxZ = -math.huge }
		for _, b in ipairs(boxes) do
			if b[5] < 1 then
				r.minX, r.minZ = math.min(r.minX, b[1]), math.min(r.minZ, b[2])
				r.maxX, r.maxZ = math.max(r.maxX, b[3]), math.max(r.maxZ, b[4])
			end
		end
		return r
	end
	local function cornerBox(boxes, x, z)
		local best, bestD = nil, math.huge
		for _, b in ipairs(boxes) do
			local w, d = b[3] - b[1], b[4] - b[2]
			local dist = math.min(math.abs(b[1] - x), math.abs(b[3] - x)) + math.min(math.abs(b[2] - z), math.abs(b[4] - z))
			if b[5] < 1 and w >= 30 and d >= 20 and dist < bestD then
				best, bestD = b, dist
			end
		end
		return best and rect(best)
	end
	local dundasZ = (T.streetZ("Dundas St", 100) or -6311)
	if marks.tenor then
		T.DUNDAS_NE_BOXES = marks.tenor
		T.DUNDAS_NE = bounds(marks.tenor)
		-- Yonge's building line to where Dundas starts its bend south-east.
		T.DUNDAS_NE_CORNER = { minX = T.DUNDAS_NE.minX, maxX = 270, minZ = T.DUNDAS_NE.minZ, maxZ = dundasZ - 33 }
	end
	if marks.dundasNW then
		T.DUNDAS_NW_BOXES = marks.dundasNW
		T.DUNDAS_NW = bounds(marks.dundasNW)
		T.DUNDAS_NW_CORNER = cornerBox(marks.dundasNW, 60, dundasZ - 33) or T.DUNDAS_NW
	end
	-- Left open for Dundas station's east entrance (Transit places it before the
	-- campus builds): on Dundas St just east of Victoria St's pedestrian way. A lot
	-- 46 wide facing Dundas needs ground about 78 deep behind the lot line (Dundas
	-- bends south east of Yonge: the lot line is its north sidewalk's back there).
	local edge = (T.streetZ("Dundas St", T.VICTORIA_WALK.maxX + 26) or Data.area[4] + 33) - 33
	T.DUNDAS_EAST_ENTRANCE = { minX = T.VICTORIA_WALK.maxX, maxX = T.VICTORIA_WALK.maxX + 52, minZ = edge - 78, maxZ = edge }
end

return T
