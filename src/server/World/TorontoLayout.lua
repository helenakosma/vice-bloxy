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
	{ "Wellesley St", -2630, "street", T.BATHURST_X, 1060 },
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
-- University of Toronto, between Bathurst and University Ave, College to Bloor:
-- King's College Circle, University College and Convocation Hall to the south,
-- Hart House and Robarts Library to the north.
T.UOFT_SOUTH = { minX = -726, maxX = -572, minZ = -2600, maxZ = -2295 }
T.UOFT_NORTH = { minX = -726, maxX = -572, minZ = -3006, maxZ = -2660 }
T.ROM = Vector2.new(-570, -3150) -- Bloor & Avenue Rd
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

function T.shiftZ(z)
	if z < T.CAMPUS_CUT then
		return z - T.GROW - T.CAMPUS_GROW
	elseif z < T.GROW_CUT then
		return z - T.GROW
	end
	return z
end

do
	local sz = T.shiftZ
	T.BOUNDS.minZ = sz(T.BOUNDS.minZ)
	T.MIDTOWN_FROM_Z = sz(T.MIDTOWN_FROM_Z)
	T.DOWNTOWN_FROM_Z = sz(T.DOWNTOWN_FROM_Z)
	T.HWY401_Z = sz(T.HWY401_Z)
	for _, s in ipairs(T.STATIONS) do
		s.z = sz(s.z)
	end
	for _, street in ipairs(T.EAST_WEST) do
		street[2] = sz(street[2])
	end
	for _, street in ipairs(T.NORTH_SOUTH) do
		for i, pt in ipairs(street[3]) do
			street[3][i] = { pt[1], sz(pt[2]) }
		end
	end
	for _, pt in ipairs(PROFILE) do
		pt[1] = sz(pt[1])
	end
	-- Rects north of the cut move whole; the Eaton Centre's north edge moves with
	-- Dundas, so the block stretches. City Hall stays at Queen & Bay.
	for _, key in ipairs({ "EATON", "SANKOFA", "DUNDAS_NW", "UOFT_SOUTH", "UOFT_NORTH", "MEL_LASTMAN", "MOUNT_PLEASANT_CEMETERY" }) do
		local r = T[key]
		r.minZ, r.maxZ = sz(r.minZ), sz(r.maxZ)
	end
	for _, key in ipairs({ "ROM", "YONGE_EGLINTON_CENTRE" }) do
		T[key] = Vector2.new(T[key].X, sz(T[key].Y))
	end
	for i, v in ipairs(T.NY_TOWERS) do
		T.NY_TOWERS[i] = Vector2.new(v.X, sz(v.Y))
	end
	-- Shuter St meets Yonge about halfway between Queen and Dundas.
	for _, street in ipairs(T.EAST_WEST) do
		if street[1] == "Shuter St" then
			for _, s in ipairs(T.STATIONS) do
				if s.name == "DUNDAS" then
					street[2] = math.floor(-1616 + (s.z + 1616) * 0.47)
				end
			end
		end
	end
	-- The screens building west of Yonge keeps its depth on Dundas (the cut
	-- would stretch it to Gerrard); the rest of that block fills with city.
	T.DUNDAS_NW.minZ = T.DUNDAS_NW.maxZ - 95
end

---------------------------------------------------------------------------
-- The TMU campus: Dundas to Gerrard, Yonge to Church (docs/TMU_CAMPUS.md).
-- From OpenStreetMap by tools/geo/tmu_campus.py, in the shifted frame. Gould St
-- crosses the block as a pedestrian street (paved, no cars) from Yonge's east
-- sidewalk to Church's west sidewalk. CAMPUS_SOUTH and CAMPUS_NORTH are the lots
-- either side of it; the hand-built buildings' footprints come with them.
---------------------------------------------------------------------------
do
	local Data = require(script.Parent.Campus.Data)
	local c = Data.campus
	local function rect(b)
		return { minX = b[1], minZ = b[2], maxX = b[3], maxZ = b[4] }
	end
	T.CAMPUS_SOUTH = { minX = c.x0, maxX = c.x1, minZ = c.south[2], maxZ = c.south[1] }
	T.CAMPUS_NORTH = { minX = c.x0, maxX = c.x1, minZ = c.north[2], maxZ = c.north[1] }
	T.GOULD = { minX = c.x0, maxX = c.x1, minZ = c.north[1], maxZ = c.south[2] }
	T.TMU_SLC = rect(Data.signature.slc) -- Student Learning Centre, Yonge & Gould
	T.TMU_KERR = rect(Data.signature.kerr) -- Kerr Hall, Gould to Gerrard, Victoria to Church
	T.TMU_DCC = rect(Data.signature.dcc) -- the health sciences tower and residence, Church & Dundas
	T.DUNDAS_NE = rect(Data.signature.tenor) -- "10 Dundas East", the screens on the north-east corner
end

return T
