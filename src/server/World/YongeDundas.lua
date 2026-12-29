-- The north corners of Yonge & Dundas, built from Street View (2020-2026), each
-- part where its real one is. The Eaton Centre (south-west) and Sankofa Square
-- (south-east) are built elsewhere. Shop, cinema and brand names are made up.
--
-- North-west corner (Yonge St and Dundas St West):
--   * the corner building: three storeys of pale limestone with a rounded corner.
--     Tall ground-floor windows sit between piers under small stone hoods, with
--     small square windows above. A dark band of screens wraps the parapet, with
--     a red light line along its foot, and a door is cut into the round corner;
--   * north of it on Yonge: a two-storey glass shopfront with a tan stone fascia
--     (an entrance to the office complex behind). A steel lattice tower on its
--     roof carries two tiers of billboards, facing Dundas and Yonge, high above
--     the corner;
--   * west of it on Dundas: the office complex's low glass wing.
-- North-east corner (10 Dundas St East, The Tenor): footprints from the City of
-- Toronto's building outlines, the tall part at the City's heights, the low
-- front from photos (see TENOR and YongeDundas.northEast below).
local CollectionService = game:GetService("CollectionService")

local Util = require(script.Parent.Util)
local Billboards = require(script.Parent.Billboards)
local Buildings = require(script.Parent.Buildings)
local RealBlocks = require(script.Parent.RealBlocks)
local TorontoLayout = require(script.Parent.TorontoLayout)

local YongeDundas = {}

local V3 = Vector3.new
local M = Enum.Material
local C = Color3.fromRGB
local Front = Enum.NormalId.Front
local KERB = Util.WALK_TOP
local ROAD_HALF = { yonge = 56 / 2 + 12, major = 42 / 2 + 12 } -- Roads.KINDS: half the width plus the sidewalk

local STONE = C(184, 176, 160) -- limestone, weathered grey-beige
local STONE_DARK = C(158, 150, 136)
local GRANITE = C(78, 78, 80)
local GLASS_GREEN = C(50, 64, 62)
local BAND = C(26, 26, 28)
local STEEL = C(64, 66, 70)
local RED = C(196, 28, 32)
local PANEL_DARK = C(96, 102, 108)

local function solid(folder, size, cf, colour, material)
	return Util.solid(folder, size, cf, colour, material or M.SmoothPlastic)
end
local function deco(folder, size, cf, colour, material)
	return Util.deco(folder, size, cf, colour, material or M.SmoothPlastic)
end
local function pane(folder, size, cf, colour, night)
	local g = deco(folder, size, cf, colour or GLASS_GREEN, M.Glass)
	g.Reflectance = 0.15
	if night then
		Util.nightWindow(g, night)
	end
	return g
end

-- A straight wall from a (u = 0) towards b, `out` its outward normal.
-- w:at(u, y, d) is a CFrame d studs out from the wall at height y, facing out.
local function wallOut(a, b, out)
	local t = (b - a).Unit
	return {
		len = (b - a).Magnitude,
		at = function(_, u, y, d)
			local p = a + t * u + out * (d or 0)
			return CFrame.lookAt(V3(p.X, y, p.Z), V3(p.X, y, p.Z) + out)
		end,
	}
end

-- Points on a quarter circle: centre c, radius r, from direction d0 to d1
-- (unit vectors), n segments. Returns segment midpoints, their outward
-- direction and chord length.
local function arc(c, r, a0, a1, n)
	local segs = {}
	for k = 0, n - 1 do
		local th = a0 + (a1 - a0) * (k + 0.5) / n
		local d = V3(math.cos(th), 0, math.sin(th))
		table.insert(segs, { p = c + d * r, d = d, w = 2 * r * math.sin(math.abs(a1 - a0) / n / 2) })
	end
	return segs
end
local function segCF(s, y, extra)
	local p = s.p + s.d * (extra or 0)
	return CFrame.lookAt(V3(p.X, y, p.Z), V3(p.X, y, p.Z) + s.d)
end

-- Filled quarter disc as boxes (hidden behind a curved facade): centre c, radius
-- r, the quadrant given by the signs sx, sz of the directions it covers.
local function quarterFill(folder, c, r, sx, sz, y0, y1, colour, material, steps)
	for k = 0, steps - 1 do
		local z0, z1 = r * k / steps, r * (k + 1) / steps
		local half = math.sqrt(math.max(0, r * r - z1 * z1))
		half = math.max(half, math.sqrt(math.max(0, r * r - ((z0 + z1) / 2) ^ 2)) - 0.5)
		if half > 0.5 then
			local cx = c.X + sx * half / 2
			local cz = c.Z + sz * (z0 + z1) / 2
			solid(folder, V3(half, y1 - y0, z1 - z0), CFrame.new(cx, (y0 + y1) / 2, cz), colour, material)
		end
	end
end

-- One ad spread across several panels (a curved or wrapped screen). facets are
-- { cf, w, h } from left to right as seen from the street; every panel shows its
-- slice of the same ad, and the client's rotator turns them together.
local function spanScreen(folder, facets, rng)
	local total = 0
	for _, f in ipairs(facets) do
		total += f.w
	end
	local ad = Billboards.pick(rng)
	local seed = rng:NextInteger(0, 999)
	local u = 0
	for i, f in ipairs(facets) do
		deco(folder, V3(f.w + 0.4, f.h + 1.2, 0.8), f.cf * CFrame.new(0, 0, 0.4), C(16, 16, 18), M.Metal)
		local panel = deco(folder, V3(f.w + 0.1, f.h, 0.3), f.cf * CFrame.new(0, 0, -0.1), C(10, 10, 12))
		panel.CastShadow = false
		panel:SetAttribute("AdSeed", seed)
		local gui = Billboards.face(panel, Front, ad, true)
		gui.PixelsPerStud = 6
		gui.Brightness = 2.2
		pcall(function()
			gui.ClipsDescendants = true
		end)
		local bg = gui:FindFirstChild("Bg")
		if bg then
			bg.Size = UDim2.fromScale(total / f.w, 1)
			bg.Position = UDim2.fromScale(-u / f.w, 0)
		end
		if i == math.ceil(#facets / 2) then
			local glow = Instance.new("SurfaceLight")
			glow.Face = Front
			glow.Range = 40
			glow.Angle = 120
			glow.Brightness = 1.4
			glow.Color = C(200, 220, 255)
			glow.Parent = panel
		end
		u += f.w
	end
end

-- A single screen in a frame (cf at its centre, facing out).
local function screen(folder, cf, w, h, rng, frame)
	deco(folder, V3(w + 1.4, h + 1.4, 0.8), cf * CFrame.new(0, 0, 0.4), frame or C(18, 18, 20), M.Metal)
	local panel = deco(folder, V3(w, h, 0.3), cf * CFrame.new(0, 0, -0.1), C(10, 10, 12))
	panel.CastShadow = false
	local gui = Billboards.face(panel, Front, Billboards.pick(rng), true)
	gui.Brightness = 2.2
	gui.PixelsPerStud = 8
	local glow = Instance.new("SurfaceLight")
	glow.Face = Front
	glow.Range = math.clamp(w, 16, 40)
	glow.Angle = 110
	glow.Brightness = 1.2
	glow.Parent = panel
	return panel
end

-- Text across several panels (a name round a curved front).
local function spanSign(folder, facets, text, colour, font, bg)
	local total = 0
	for _, f in ipairs(facets) do
		total += f.w
	end
	local u = 0
	for _, f in ipairs(facets) do
		local p = deco(folder, V3(f.w + 0.05, f.h, 0.2), f.cf, bg or C(20, 20, 22))
		p.CastShadow = false
		if bg == nil then
			p.Transparency = 1
		end
		local gui = Instance.new("SurfaceGui")
		gui.Face = Front
		gui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
		gui.PixelsPerStud = 20
		gui.LightInfluence = 0
		pcall(function()
			gui.ClipsDescendants = true
		end)
		local label = Instance.new("TextLabel")
		label.BackgroundTransparency = 1
		label.Size = UDim2.fromScale(total / f.w, 1)
		label.Position = UDim2.fromScale(-u / f.w, 0)
		label.Text = text
		label.TextScaled = true
		label.Font = font or Enum.Font.GothamBold
		label.TextColor3 = colour
		label.Parent = gui
		gui.Parent = p
		u += f.w
	end
end

-- The limestone image over the stone's own colour (when it is imported).
local STONE_FACES = { Enum.NormalId.Front, Enum.NormalId.Back, Enum.NormalId.Left, Enum.NormalId.Right }
local function stoneTexture(part, faces)
	for _, id in ipairs(faces or STONE_FACES) do
		Util.texture(part, id, "limestone", 10, 10, 0.45)
	end
	return part
end

local function sign(folder, cf, size, text, bg, fg, font)
	local p = deco(folder, size, cf, bg)
	p.CastShadow = false
	Util.sign(p, Front, text, fg, font or Enum.Font.GothamBlack).LightInfluence = 0
	return p
end

---------------------------------------------------------------------------
-- North-west corner
---------------------------------------------------------------------------
-- Heights (studs above the road; the sidewalk is at KERB).
local NW = {
	plinth = 3, groundTop = 22, string = 23.4, upper = { 26, 32 }, cornice = 34, bandTop = 46, roof = 44,
	radius = 12, bay = 13.8, entrance = 30, wing = 30,
}

-- The stone face of the corner building along one street wall w (u from 0 to
-- len, the rounded corner at the u = len end). doors: bay numbers with doors.
local function stoneFace(f, w, doors, rng)
	local n = math.max(1, math.floor(w.len / NW.bay + 0.5))
	local bay = w.len / n
	for k = 0, n do
		-- Piers between the bays, proud of the glass.
		local u = math.clamp(k * bay, 1.3, w.len - 1.3)
		stoneTexture(deco(f, V3(2.6, NW.groundTop - NW.plinth, 0.8), w:at(u, (NW.plinth + NW.groundTop) / 2, 0.4), STONE, M.Limestone), { Front })
	end
	for k = 0, n - 1 do
		local u = (k + 0.5) * bay
		local door = doors[k + 1]
		if door then
			pane(f, V3(bay - 4.2, 13, 0.3), w:at(u, KERB + 6.5, 0.1), C(30, 34, 36), 0.6)
			deco(f, V3(bay - 4.2, 0.5, 0.6), w:at(u, KERB + 13.2, 0.3), C(40, 40, 42), M.Metal)
			pane(f, V3(bay - 4.2, 4.5, 0.3), w:at(u, KERB + 16, 0.1), GLASS_GREEN, 0.5)
			sign(f, w:at(u, KERB + 19.6, 0.9), V3(bay - 5, 1.6, 0.3), Util.pick(rng, { "SIGNAL MOBILE", "LUXE SHOES", "BYTE BAR", "NORTH SUN" }), C(30, 30, 32), C(240, 236, 226), Enum.Font.GothamBold)
		else
			pane(f, V3(bay - 5.6, 15, 0.3), w:at(u, 11, 0.1), GLASS_GREEN, 0.5)
			deco(f, V3(bay - 5.6, 0.4, 0.4), w:at(u, 14.6, 0.25), C(40, 44, 44), M.Metal) -- transom bar
			deco(f, V3(bay - 4.4, 0.6, 0.9), w:at(u, 3.3, 0.45), STONE_DARK, M.Limestone) -- sill
		end
		-- The little stone hood over each ground-floor opening.
		-- (a slab on two small brackets, deep enough to throw a shadow).
		deco(f, V3(bay - 3, 1.3, 2.2), w:at(u, 19.75, 1.1), STONE, M.Limestone)
		deco(f, V3(bay - 3.6, 0.5, 1.7), w:at(u, 18.85, 0.85), STONE_DARK, M.Limestone)
		for _, side in ipairs({ -1, 1 }) do
			deco(f, V3(0.8, 1.6, 1.5), w:at(u + side * (bay / 2 - 2.4), 17.9, 0.75), STONE_DARK, M.Limestone)
		end
		-- Square windows on the floor above.
		pane(f, V3(5.2, 6, 0.3), w:at(u, (NW.upper[1] + NW.upper[2]) / 2, 0.1), GLASS_GREEN, 0.4)
		deco(f, V3(6.4, 0.5, 0.7), w:at(u, NW.upper[1] - 0.3, 0.35), STONE_DARK, M.Limestone)
	end
	-- Plinth, string course, cornice, the band of screens and its red light line.
	deco(f, V3(w.len, NW.plinth, 0.7), w:at(w.len / 2, NW.plinth / 2, 0.35), GRANITE, M.Granite)
	deco(f, V3(w.len, 1.4, 1.0), w:at(w.len / 2, NW.string - 0.7, 0.5), STONE, M.Limestone)
	deco(f, V3(w.len, 2, 1.6), w:at(w.len / 2, NW.cornice + 1, 0.8), STONE, M.Limestone)
	deco(f, V3(w.len, NW.bandTop - NW.cornice - 2, 1.0), w:at(w.len / 2, (NW.cornice + 2 + NW.bandTop) / 2, 0.5), BAND, M.Metal)
	local neon = deco(f, V3(w.len, 0.35, 0.35), w:at(w.len / 2, NW.cornice + 2.4, 1.15), C(255, 40, 40), M.Neon)
	neon.CastShadow = false
	screen(f, w:at(w.len / 2 - 2, (NW.cornice + 2 + NW.bandTop) / 2, 1.2), w.len - 10, 7.4, rng, BAND)
end

-- The north-west corner: the stone corner building, the glass entrance north
-- of it on Yonge (with the billboard tower on its roof) and the glass wing west
-- of it on Dundas. Masses from OSM (TorontoLayout.DUNDAS_NW_BOXES' extent).
function YongeDundas.northWest(folder, rng)
	local before = Util.totalParts()
	local T = TorontoLayout
	local x1 = T.YONGE_X - ROAD_HALF.yonge -- Yonge's west building line
	local z1 = (T.streetZ("Dundas St", x1) or -6311) - ROAD_HALF.major -- Dundas's north building line
	local corner = T.DUNDAS_NW_CORNER
	local x0, z0 = corner.minX, corner.minZ -- the corner building's west and north walls
	local xW, zN = x0, z0
	for _, b in ipairs(T.DUNDAS_NW_BOXES or {}) do
		xW, zN = math.min(xW, b[1]), math.min(zN, b[2])
	end
	local R = NW.radius

	-- The corner building.
	local f = Util.buildingModel(folder, "CornerBuilding")
	-- (Dundas station's north-west entrance is the open stairwell in the
	-- sidewalk in front of this building: Transit builds it.)
	local dundasDoors = { [3] = true }
	stoneTexture(solid(f, V3(x1 - R - x0, NW.roof, z1 - z0), CFrame.new((x0 + x1 - R) / 2, NW.roof / 2, (z0 + z1) / 2), STONE, M.Limestone))
	stoneTexture(solid(f, V3(R, NW.roof, z1 - R - z0), CFrame.new(x1 - R / 2, NW.roof / 2, (z0 + z1 - R) / 2), STONE, M.Limestone))
	Util.cylinder(f, NW.bandTop, 2 * R - 0.1, CFrame.new(x1 - R, NW.bandTop / 2, z1 - R), STONE, M.Limestone, true)
	deco(f, V3(x1 - R - x0 - 1, 0.4, z1 - z0 - 1), CFrame.new((x0 + x1 - R) / 2, NW.roof + 0.2, (z0 + z1) / 2), C(92, 92, 94), M.Concrete)
	deco(f, V3(R - 0.5, 0.4, z1 - R - z0 - 1), CFrame.new(x1 - R / 2 - 0.25, NW.roof + 0.2, (z0 + z1 - R) / 2), C(92, 92, 94), M.Concrete)
	table.insert(Buildings.footprints, { (x0 + x1) / 2, (z0 + z1) / 2, x1 - x0, z1 - z0, 0 })
	stoneFace(f, wallOut(V3(x0, 0, z1), V3(x1 - R, 0, z1), V3(0, 0, 1)), dundasDoors, rng)
	stoneFace(f, wallOut(V3(x1, 0, z0), V3(x1, 0, z1 - R), V3(1, 0, 0)), { [2] = true, [5] = true }, rng)
	-- The rounded corner: a door at street level, a curved window above.
	local segs = arc(V3(x1 - R, 0, z1 - R), R, 0, math.pi / 2, 6)
	for k, sg in ipairs(segs) do
		local w = sg.w + 0.35
		deco(f, V3(w, NW.plinth, 0.7), segCF(sg, NW.plinth / 2, 0.35), GRANITE, M.Granite)
		deco(f, V3(w, 1.4, 1.0), segCF(sg, NW.string - 0.7, 0.5), STONE, M.Limestone)
		deco(f, V3(w, 2, 1.6), segCF(sg, NW.cornice + 1, 0.8), STONE, M.Limestone)
		deco(f, V3(w, NW.bandTop - NW.cornice - 2, 1.0), segCF(sg, (NW.cornice + 2 + NW.bandTop) / 2, 0.5), BAND, M.Metal)
		local neon = deco(f, V3(w, 0.35, 0.35), segCF(sg, NW.cornice + 2.4, 1.15), C(255, 40, 40), M.Neon)
		neon.CastShadow = false
		-- The door: a red portal standing out from the stone (Street View 2021).
		if k == 3 or k == 4 then
			pane(f, V3(sg.w, 15, 0.3), segCF(sg, KERB + 7.5, 0.15), C(30, 34, 36), 0.7)
			deco(f, V3(w, 2.4, 2.0), segCF(sg, KERB + 16.2, 1.0), RED, M.SmoothPlastic)
			pane(f, V3(sg.w, 6, 0.3), segCF(sg, (NW.upper[1] + NW.upper[2]) / 2, 0.15), GLASS_GREEN, 0.4)
		elseif k == 2 or k == 5 then
			deco(f, V3(w, 17.4, 2.0), segCF(sg, KERB + 8.7, 1.0), RED, M.SmoothPlastic)
			stoneTexture(deco(f, V3(w, NW.groundTop - KERB - 17.4, 1.0), segCF(sg, (KERB + 17.4 + NW.groundTop) / 2, 0.5), STONE, M.Limestone), { Front })
		end
	end
	spanSign(f, { { cf = segCF(segs[3], KERB + 16.2, 2.05), w = segs[3].w, h = 1.8 }, { cf = segCF(segs[4], KERB + 16.2, 2.05), w = segs[4].w, h = 1.8 } },
		"SIGNAL", C(255, 255, 255), Enum.Font.GothamBlack, RED)

	-- North of it on Yonge: the two-storey glass entrance with the tan fascia.
	local e = Util.buildingModel(folder, "Entrance")
	local ex0 = x0 + 41.4 -- OSM: the entrance runs from 41 studs east of the corner building's west wall
	solid(e, V3(x1 - xW, NW.entrance, z0 - zN), CFrame.new((xW + x1) / 2, NW.entrance / 2, (zN + z0) / 2), C(44, 48, 52), M.SmoothPlastic)
	table.insert(Buildings.footprints, { (xW + x1) / 2, (zN + z0) / 2, x1 - xW, z0 - zN, 0 })
	do
		local w = wallOut(V3(x1, 0, zN), V3(x1, 0, z0), V3(1, 0, 0))
		pane(e, V3(w.len - 1, 12, 0.3), w:at(w.len / 2, KERB + 6, 0.1), C(36, 42, 46), 0.7)
		for u = 0, w.len, 5 do
			deco(e, V3(0.4, 12, 0.5), w:at(u, KERB + 6, 0.25), C(30, 30, 32), M.Metal)
		end
		deco(e, V3(w.len, 0.6, 4), w:at(w.len / 2, KERB + 13, 2), C(150, 154, 158), M.Metal) -- canopy
		pane(e, V3(w.len - 1, 9.5, 0.3), w:at(w.len / 2, 19.2, 0.1), C(70, 92, 104), 0.5)
		for u = 0, w.len, 4.5 do
			deco(e, V3(0.35, 9.5, 0.45), w:at(u, 19.2, 0.25), C(40, 42, 46), M.Metal)
		end
		deco(e, V3(w.len, 6, 0.8), w:at(w.len / 2, 27, 0.4), C(196, 176, 140), M.Sandstone)
		sign(e, w:at(w.len / 2, 27, 0.9), V3(math.min(18, w.len - 4), 2.4, 0.3), "CENTRAL COURT", C(196, 176, 140), C(52, 46, 40), Enum.Font.Garamond)
	end
	-- West of it on Dundas: the office complex's low glass wing.
	do
		local g = Util.buildingModel(folder, "Wing")
		solid(g, V3(x0 - xW, NW.wing, z1 - z0), CFrame.new((xW + x0) / 2, NW.wing / 2, (z0 + z1) / 2), C(52, 56, 60), M.SmoothPlastic)
		table.insert(Buildings.footprints, { (xW + x0) / 2, (z0 + z1) / 2, x0 - xW, z1 - z0, 0 })
		local w = wallOut(V3(xW, 0, z1), V3(x0, 0, z1), V3(0, 0, 1))
		pane(g, V3(w.len - 1, 12, 0.3), w:at(w.len / 2, KERB + 6, 0.1), C(36, 42, 46), 0.7)
		for u = 0, w.len, 6 do
			deco(g, V3(0.5, 12, 0.5), w:at(u, KERB + 6, 0.25), C(24, 24, 26), M.Metal)
		end
		deco(g, V3(w.len, 2.2, 0.8), w:at(w.len / 2, 14.4, 0.4), C(214, 214, 210), M.SmoothPlastic)
		pane(g, V3(w.len - 1, 9, 0.3), w:at(w.len / 2, 20.5, 0.1), C(60, 78, 90), 0.5)
		for u = 0, w.len, 4 do
			deco(g, V3(0.35, 9, 0.45), w:at(u, 20.5, 0.25), C(40, 42, 46), M.Metal)
		end
		deco(g, V3(w.len, 4.6, 0.8), w:at(w.len / 2, 27.7, 0.4), C(214, 214, 210), M.SmoothPlastic)
		sign(g, w:at(w.len / 2, 14.4, 0.9), V3(math.min(16, w.len - 4), 1.8, 0.3), "FRESH MARKET", C(214, 214, 210), C(40, 90, 50), Enum.Font.GothamBold)
	end

	-- The billboard tower on the entrance's roof: a steel lattice, two tiers of
	-- boards facing Dundas (south) and Yonge (east), catwalks in front of them.
	local t = Util.buildingModel(folder, "BillboardTower")
	local tx0, tx1, tz0, tz1 = ex0 + 6, x1 - 4, zN + 3, z0 - 1
	local yb, yt = NW.entrance, 116
	for _, p in ipairs({ { tx0, tz0 }, { tx1, tz0 }, { tx0, tz1 }, { tx1, tz1 } }) do
		solid(t, V3(1.2, yt - yb, 1.2), CFrame.new(p[1], (yb + yt) / 2, p[2]), STEEL, M.Metal)
	end
	local levels = { yb + 0.5, 50, 78, yt }
	for _, y in ipairs(levels) do
		Util.beam(t, V3(tx0, y, tz0), V3(tx1, y, tz0), 0.7, STEEL, M.Metal)
		Util.beam(t, V3(tx0, y, tz1), V3(tx1, y, tz1), 0.7, STEEL, M.Metal)
		Util.beam(t, V3(tx0, y, tz0), V3(tx0, y, tz1), 0.7, STEEL, M.Metal)
		Util.beam(t, V3(tx1, y, tz0), V3(tx1, y, tz1), 0.7, STEEL, M.Metal)
	end
	for i = 1, #levels - 1 do
		local ya, yc = levels[i], levels[i + 1]
		-- Cross-bracing on the back (north) and the west side.
		Util.beam(t, V3(tx0, ya, tz0), V3(tx1, yc, tz0), 0.5, STEEL, M.Metal)
		Util.beam(t, V3(tx1, ya, tz0), V3(tx0, yc, tz0), 0.5, STEEL, M.Metal)
		Util.beam(t, V3(tx0, ya, tz0), V3(tx0, yc, tz1), 0.5, STEEL, M.Metal)
		Util.beam(t, V3(tx0, ya, tz1), V3(tx0, yc, tz0), 0.5, STEEL, M.Metal)
	end
	local sw, ew = tx1 - tx0, tz1 - tz0
	local southCF = function(x, y)
		return CFrame.lookAt(V3(x, y, tz1 + 0.9), V3(x, y, tz1 + 10))
	end
	local eastCF = function(z, y)
		return CFrame.lookAt(V3(tx1 + 0.9, y, z), V3(tx1 + 10, y, z))
	end
	screen(t, southCF(tx0 + sw * 0.25, 63), sw / 2 - 2.5, 22, rng, STEEL)
	screen(t, southCF(tx0 + sw * 0.75, 63), sw / 2 - 2.5, 22, rng, STEEL)
	screen(t, southCF(tx0 + sw / 2, 96), sw - 2, 30, rng, STEEL)
	screen(t, eastCF((tz0 + tz1) / 2, 63), ew - 2, 22, rng, STEEL)
	screen(t, eastCF((tz0 + tz1) / 2, 96), ew - 2, 30, rng, STEEL)
	for _, y in ipairs({ 51, 80 }) do
		deco(t, V3(sw + 3, 0.4, 3), CFrame.new((tx0 + tx1) / 2, y, tz1 + 2.6), C(80, 82, 86), M.DiamondPlate)
		deco(t, V3(sw + 3, 0.3, 0.3), CFrame.new((tx0 + tx1) / 2, y + 3, tz1 + 4), STEEL, M.Metal)
		deco(t, V3(3, 0.4, ew + 3), CFrame.new(tx1 + 2.6, y, (tz0 + tz1) / 2), C(80, 82, 86), M.DiamondPlate)
		deco(t, V3(0.3, 0.3, ew + 3), CFrame.new(tx1 + 4, y + 3, (tz0 + tz1) / 2), STEEL, M.Metal)
	end
	CollectionService:AddTag(folder, "BillboardCanyon")
	print(string.format("[YongeDundas] north-west corner: %d parts", Util.totalParts() - before))
end

---------------------------------------------------------------------------
-- North-east corner: 10 Dundas East
---------------------------------------------------------------------------
local NE = {
	canopy = 15, -- Yonge's glass canopy on steel arms
	shops = { "STRIDE", "PIXEL HUB", "SUGAR RUSH", "TRENDLINE", "BURGER BAR", "SNEAKER VAULT", "GLOW BEAUTY", "SOUND LAB" },
}

-- The real building. Footprints are the City of Toronto's building outlines
-- (topographic mapping, Open Government Licence - Toronto, refreshed
-- 2026-11-23); the sidewalk area meets the walls on the same lines.
--   * Yonge face x 137.3 (136.9-137.8), Dundas face z -6345.2 (-6345.4 to
--     -6344.5), a rounded corner of radius 19 centred at (156, -6364.3).
-- Heights are the City's 3D Massing model (City Planning, 2026, refreshed
-- 2026-12-09, Open Government Licence - Toronto), its roofs over each part:
--   * the corner drum and a 4 m strip along Yonge 16.4 m (the patio behind
--     the Yonge sign band); the Yonge range behind them 20.9 m;
--   * the back range 32.4 m (a 20.9 m strip on its west side); the north wing
--     (the cinema box, OSM's parts) 36.7 m;
--   * the tall part (the prow, the Dundas range, the bend) 48.9 m; the bend's
--     top, the core behind it and the east end by Victoria St 53.9 m;
--   * the low front on the bend (OSM's parts) 16.4 m, overhanging the sidewalk
--     in front of the bend from 5.9 m up, a patio on top; a round bay on the
--     east end 20.9 m.
-- Photos (Wikimedia Commons, 30 May 2026, from the south-west corner) agree:
-- the drum tops out about 16 m, its sign bands at the floors of 5.9 and 11.7 m.
local KM = 3.2808
local TENOR = {
	yongeX = 137.3,
	dundasZ = -6345.2,
	cx = 156,
	cz = -6364.3,
	r = 19,
	drum = 16.4 * KM, -- the corner drum and the strip along Yonge
	range = 20.9 * KM, -- the Yonge range behind the patio
	h = {
		dundas = 48.9 * KM, -- the tall part
		top = 53.9 * KM, -- the bend's top, the core, the east end
		back = 32.4 * KM,
		backW = 20.9 * KM, -- the back range's west strip
		wing = 36.7 * KM, -- the north wing
		podium = 16.4 * KM, -- the low front on the bend
		bay = 20.9 * KM, -- the round bay on the east end
	},
	-- the prow's two faces: (150.2, -6368.6)-(181.9, -6348.9) towards the
	-- crossing, (150.2, -6371.3)-(182.1, -6390.5) towards Yonge's north
	prowS = { V3(150.2, 0, -6368.6), V3(181.9, 0, -6348.9) },
	prowN = { V3(150.2, 0, -6371.3), V3(182.1, 0, -6390.5) },
}
-- Returns the low boxes (built here, faced by hand) and the tall ones (built by
-- RealBlocks). Boxes {x0, z0, x1, z1, y0, y1, faces}.
local function tenorBoxes()
	local t, h = TENOR, TENOR.h
	local low = {
		{ t.yongeX, -6550.5, 150.5, t.cz, 0, t.drum, "W" }, -- the strip along Yonge, north of the round corner
		{ 150.5, -6371, t.cx, t.cz, 0, t.drum, "" },
		{ 150.5, -6550.3, 181.8, -6371, 0, t.range, "" }, -- the Yonge range
		{ t.cx, -6371, 182.5, t.dundasZ, 0, t.drum, "S" }, -- in front of the prow
	}
	local tall = {
		{ 181.8, -6550.2, 190.7, -6395.2, 0, h.backW, "" },
		{ 190.7, -6550.2, 193.2, -6395.2, 0, h.back, "" },
		{ 193.2, -6550, 260, -6394.9, 0, h.back, "" },
		{ 260, -6550, 264.4, -6445, 0, h.back, "" },
		{ 182.5, -6394.9, 247.3, t.dundasZ, 0, h.dundas, "S" },
		{ 247.3, -6394.7, 255.2, -6369.3, 0, h.dundas, "" },
		{ 255.2, -6377.9, 285.2, -6369.2, 0, h.dundas, "" },
		{ 280.1, -6407.3, 396.8, -6343.7, 0, h.dundas, "S" },
		{ 280.6, -6415.4, 288.8, -6407.3, 0, h.dundas, "" },
		{ 396.6, -6332.9, 417.1, -6300, 0, h.dundas, "S" },
		{ 373.7, -6343.7, 396.8, -6323.4, 0, h.dundas, "S" },
		{ 246.1, -6368.8, 280.1, -6344.8, 0, h.top, "S" }, -- the bend's top
		{ 252.6, -6395.2, 280.6, -6380.4, 0, h.top, "" }, -- the core
		{ 256.7, -6415.4, 280.6, -6395.2, 0, h.top, "" },
		{ 257, -6445.6, 288.8, -6415.4, 0, h.top, "" },
		{ 377.6, -6322.5, 399, -6300, 0, h.top, "S" }, -- the east end
	}
	-- The east end's top, west of x 377.6: between the range's diagonal face,
	-- (365.5, -6310.3)-(377.6, -6301.8), and its back, (365.5, -6310.3)-(374.1, -6322.6).
	for k = 0, 2 do
		local x0 = 365.5 + k * 4.03
		local xc = x0 + 2.015
		local zf = -6310.3 + (xc - 365.5) * 0.703
		local zb = math.max(-6322.6, -6310.3 - (xc - 365.5) * 1.43)
		table.insert(tall, { x0, zb, x0 + 4.03, zf, 0, h.top, "S" })
	end
	-- The prow, between its two diagonal faces (8-stud steps, clad below).
	for x0 = 150.2, 174.2, 8 do
		local xc = x0 + 4
		local zA = -6368.6 + (xc - 150.2) * 0.6215
		local zB = -6371.3 - (xc - 150.2) * 0.602
		table.insert(tall, { x0, zB, x0 + 8, zA, 0, h.dundas, "" })
	end
	-- East of x 318 the Dundas range follows the bend's diagonal,
	-- (318.4, -6343.6)-(364.8, -6310.9)-(373.7, -6323.5).
	for x0 = 318.4, 366.4, 8 do
		local x1 = math.min(x0 + 8, 373.7)
		local xc = (x0 + x1) / 2
		local z1 = xc <= 364.8 and -6343.6 + (xc - 318.4) * 0.7047 or -6310.9 - (xc - 364.8) * 1.416
		table.insert(tall, { x0, -6343.7, x1, z1, 0, h.dundas, "S" })
	end
	return low, tall
end

-- Shopfronts under a glass canopy on steel arms along a street wall w.
local function shopRun(f, w, rng, from, to)
	from, to = from or 0, to or w.len
	local len = to - from
	local n = math.max(1, math.floor(len / 13 + 0.5))
	local bay = len / n
	for k = 0, n - 1 do
		local u = from + (k + 0.5) * bay
		local g = Util.solid(f, V3(bay - 1, 10.6, 0.4), w:at(u, KERB + 5.3, 0.2), C(150, 176, 186), M.Glass)
		g.Transparency = 0.35
		Util.nightWindow(g, 0.8)
		sign(f, w:at(u, KERB + 11.8, 0.5), V3(bay - 2, 1.8, 0.3), Util.pick(rng, NE.shops), C(16, 16, 18), Util.pick(rng, { C(255, 255, 255), C(255, 214, 90), C(120, 230, 255) }), Enum.Font.GothamBold)
	end
	for k = 0, n do
		deco(f, V3(1.6, NE.canopy - KERB, 1.2), w:at(from + k * bay, (KERB + NE.canopy) / 2, 0.6), PANEL_DARK, M.Metal)
	end
	deco(f, V3(len, 1.4, 1), w:at(from + len / 2, KERB + 13.6, 0.5), C(22, 22, 24), M.Metal)
	-- The canopy: glass on a steel edge tube, tie rods back up to the wall.
	local glassCF = w:at(from + len / 2, NE.canopy, 3.2)
	local c = deco(f, V3(len, 0.3, 6), glassCF, C(200, 220, 228), M.Glass)
	c.Transparency = 0.5
	deco(f, V3(len, 0.6, 0.6), w:at(from + len / 2, NE.canopy, 6.2), C(196, 200, 204), M.Metal)
	for k = 0, n do
		local u = from + k * bay
		local a = w:at(u, NE.canopy + 6.5, 0.3).Position
		local b = w:at(u, NE.canopy + 0.2, 6).Position
		Util.beam(f, a, b, 0.25, C(196, 200, 204), M.Metal)
	end
end

-- 10 Dundas East (The Tenor), dressed from photos (Wikimedia Commons: across
-- Sankofa Square 2017-04-17, from the south-west corner and along Yonge
-- 2026-05-30) and Street View. Names are made up.
--   * The corner drum: a burger bar's glass front under its name band, a glass
--     storey, a store's name band, two glass storeys, the cinema's band on top.
--   * The Yonge range: shopfronts under a sloping glass canopy on steel arms,
--     three storeys of dark glass between grey piers, a green glass sign band
--     on top and umbrellas on its roof patio.
--   * The tall part, dark grey: a red billboard and a dark screen across the
--     top of the prow facing the crossing, grey fins and shop signs on Dundas,
--     a tall narrow screen, two big screens and a narrow one by the bend, a
--     patio terrace, and a deep canopy on round columns along Dundas.
local TENOR_GREY = C(92, 96, 102)
local TENOR_DARK = C(58, 60, 64)
local BAND_LIGHT = C(196, 196, 192)

-- A flat panel from a to b (on the ground plane) between heights y0 and y1,
-- `out` studs in front of the line along its outward normal n.
local function facePanel(f, a, b, n, y0, y1, out, colour, material, thick)
	local mid = (a + b) / 2 + n * (out or 0)
	local cf = CFrame.lookAt(V3(mid.X, (y0 + y1) / 2, mid.Z), V3(mid.X, (y0 + y1) / 2, mid.Z) + n)
	return deco(f, V3((b - a).Magnitude, y1 - y0, thick or 0.6), cf, colour, material), cf
end
local function outward(a, b, towards)
	local d = (b - a).Unit
	local n = V3(-d.Z, 0, d.X)
	if n:Dot(towards) < 0 then
		n = -n
	end
	return n
end

function YongeDundas.northEast(folder, boxes, rng)
	local before = Util.totalParts()
	local t, h = TENOR, TENOR.h
	local cc = V3(t.cx, 0, t.cz)
	local fz = t.dundasZ -- the Dundas face (z, faces +z)
	local fx = t.yongeX -- the Yonge face (x, faces -x)
	local LOW = t.drum

	-- The tall part and the back: the City's outlines, plus OSM's parts for the
	-- north wing and the low front on the bend, raised to the City's massing
	-- (see TENOR). OSM's round bay on the east end is built below instead.
	local low, masses = tenorBoxes()
	for _, b in ipairs(boxes) do
		local cz = (b[2] + b[4]) / 2
		local y1
		if b[1] >= 264 and (cz < -6407 or b[1] >= 396) then
			y1 = b[6] >= 80 and h.wing or b[6] -- OSM 26.2 m; its 4.6 m parts stay inside
		elseif b[1] >= 286 and b[2] > -6347 and b[6] < 45 then
			y1 = h.podium -- OSM 11.8 m
		end
		if y1 then
			table.insert(masses, { b[1], b[2], b[3], b[4], b[5], y1, b[7] })
		end
	end
	local model = Util.buildingModel(folder, "Real")
	RealBlocks.buildBuilding(model, { id = "tenor", style = "steel", levels = 10, boxes = masses, colour = { 92, 96, 102 } }, {}, {}, rng, true)

	-- The low front: the Yonge range and the corner drum.
	local f = Util.buildingModel(folder, "Corner")
	for _, b in ipairs(low) do
		solid(f, V3(b[3] - b[1], b[6] - b[5], b[4] - b[2]), CFrame.new((b[1] + b[3]) / 2, (b[5] + b[6]) / 2, (b[2] + b[4]) / 2), TENOR_GREY, M.Concrete)
		table.insert(Buildings.footprints, { (b[1] + b[3]) / 2, (b[2] + b[4]) / 2, b[3] - b[1], b[4] - b[2], 0 })
	end
	quarterFill(f, cc, t.r - 0.6, -1, 1, 0, LOW, TENOR_GREY, M.Concrete, 8)
	table.insert(Buildings.footprints, { (fx + t.cx) / 2, (fz + t.cz) / 2, t.cx - fx, fz - t.cz, 0 })

	-- The drum's bands round the curve and on along Dundas to the prow.
	local DRUM = {
		{ 14, 20, BAND_LIGHT, "fascia" }, -- the burger bar's name band, to the 5.9 m floor
		{ 33, 39, BAND_LIGHT, "store" }, -- the store's name band, to the 11.7 m floor
		{ 47, LOW, BAND_LIGHT, "cinema" }, -- the cinema's band and parapet
	}
	local DRUM_GLASS = { { 20, 33 }, { 39, 47 } }
	local segs = arc(cc, t.r, math.pi, math.pi / 2, 10)
	local dundasFlat = { cf = function(y, d)
		local x = (t.cx + 182.5) / 2
		return CFrame.lookAt(V3(x, y, fz + d), V3(x, y, fz + d + 10))
	end, w = 182.5 - t.cx }
	local spans = { fascia = {}, store = {}, cinema = {} }
	local function bandsOn(cfAt, w)
		local g = Util.solid(f, V3(w, 14 - KERB, 0.4), cfAt(KERB + (14 - KERB) / 2, 0.2), C(150, 176, 186), M.Glass)
		g.Transparency = 0.35
		Util.nightWindow(g, 0.8)
		for _, gl in ipairs(DRUM_GLASS) do
			pane(f, V3(w, gl[2] - gl[1], 0.3), cfAt((gl[1] + gl[2]) / 2, 0.1), C(52, 70, 84), 0.5)
		end
		for _, band in ipairs(DRUM) do
			local p = deco(f, V3(w + 0.3, band[2] - band[1], 1), cfAt((band[1] + band[2]) / 2, 0.5), band[3], M.SmoothPlastic)
			p.CastShadow = false
			table.insert(spans[band[4]], { cf = cfAt((band[1] + band[2]) / 2, 1.05), w = w, h = (band[2] - band[1]) * 0.7 })
		end
	end
	for _, sg in ipairs(segs) do
		bandsOn(function(y, d)
			return segCF(sg, y, d)
		end, sg.w + 0.25)
	end
	bandsOn(dundasFlat.cf, dundasFlat.w)
	for k = 0, #segs do
		local th = math.pi - (math.pi / 2) * k / #segs
		local d = V3(math.cos(th), 0, math.sin(th))
		local p = cc + d * (t.r + 0.4)
		for _, gl in ipairs(DRUM_GLASS) do
			deco(f, V3(0.4, gl[2] - gl[1], 0.4), CFrame.new(p.X, (gl[1] + gl[2]) / 2, p.Z), C(60, 62, 66), M.Metal)
		end
	end
	spanSign(f, spans.fascia, "PATTY JUNCTION", C(255, 255, 255), Enum.Font.GothamMedium)
	spanSign(f, spans.store, "WINDFALL", C(255, 255, 255), Enum.Font.Gotham)
	spanSign(f, spans.cinema, "CITY CINEMAS", C(255, 255, 255), Enum.Font.GothamBold)

	-- The Yonge strip: shopfronts and the canopy (shopRun), dark glass between
	-- grey piers above to 16.4 m, the green glass sign band standing on its edge
	-- as the patio's parapet, umbrellas on the patio, the range behind at 20.9 m.
	local yonge = wallOut(V3(fx, 0, -6550), V3(fx, 0, t.cz), V3(-1, 0, 0))
	shopRun(f, yonge, rng)
	do
		local len = yonge.len
		pane(f, V3(len, LOW - 18, 0.3), yonge:at(len / 2, (18 + LOW) / 2, 0.1), C(48, 58, 66), 0.45)
		for _, y in ipairs({ 20, 38.4, LOW - 1.5 }) do -- louvres at the 5.9 and 11.7 m floors, a cornice
			deco(f, V3(len, 3, 0.5), yonge:at(len / 2, y - 1.5, 0.3), C(110, 114, 120), M.Metal)
		end
		local n = math.max(1, math.floor(len / 13.5 + 0.5))
		for k = 0, n do
			deco(f, V3(2.6, LOW - 16, 1.8), yonge:at(len * k / n, (16 + LOW) / 2, 0.9), C(128, 130, 134), M.Concrete)
		end
		local BAND = LOW + 6.5
		local band = deco(f, V3(len, BAND - LOW, 0.8), yonge:at(len / 2, (LOW + BAND) / 2, 0.4), C(86, 146, 128), M.Glass)
		band.Transparency = 0.15
		band.CastShadow = false
		local letters = {}
		for k = 0, 2 do
			local u = len * (k + 0.5) / 3
			table.insert(letters, { cf = yonge:at(u, (LOW + BAND) / 2, 0.85), w = len / 3, h = (BAND - LOW) * 0.6 })
		end
		spanSign(f, letters, "STONEBEAT CAFE  TORONTO", C(236, 246, 240), Enum.Font.GothamBold)
		for z = -6540, t.cz - 12, 11 do
			deco(f, V3(0.3, 7.5, 0.3), CFrame.new(fx + 7, LOW + 3.75, z), C(40, 40, 42), M.Metal)
			local um = deco(f, V3(7, 0.6, 7), CFrame.new(fx + 7, LOW + 7.5, z), C(214, 200, 170), M.Fabric)
			um.CastShadow = false
		end
	end

	-- The prow above the drum: clad over its stepped boxes, the red billboard
	-- facing the crossing, the dark screen across its top and on along Dundas.
	local outS = outward(t.prowS[1], t.prowS[2], V3(0, 0, 1))
	local outN = outward(t.prowN[1], t.prowN[2], V3(0, 0, -1))
	facePanel(f, t.prowS[1], t.prowS[2], outS, LOW, h.dundas, 0.3, TENOR_DARK, M.Metal, 1)
	facePanel(f, t.prowN[1], t.prowN[2], outN, t.range, h.dundas, 0.3, TENOR_DARK, M.Metal, 1)
	facePanel(f, t.prowS[1], t.prowN[1], V3(-1, 0, 0), LOW, h.dundas, 0.3, TENOR_DARK, M.Metal, 1)
	do
		local glass = facePanel(f, t.prowS[1], t.prowS[2], outS, LOW + 4, 66, 0.9, C(52, 66, 78), M.Glass, 0.3)
		glass.Reflectance = 0.15
		Util.nightWindow(glass, 0.5)
		local mid = (t.prowS[1] + t.prowS[2]) / 2 + outS * 1.2
		local board = CFrame.lookAt(V3(mid.X, 78, mid.Z), V3(mid.X, 78, mid.Z) + outS)
		deco(f, V3(31, 21, 0.8), board * CFrame.new(0, 0, 0.4), C(238, 238, 236), M.SmoothPlastic)
		sign(f, board * CFrame.new(0, 0, -0.1), V3(29, 19, 0.2), "JAX'S  PARTY THIS WAY", C(196, 30, 40), C(255, 255, 255))
		-- The screen across the top: the prow's face, then Dundas to x 220.
		local sy0, sy1 = 92, h.dundas - 2
		local sy = (sy0 + sy1) / 2
		local facets = {}
		local w1 = (t.prowS[2] - t.prowS[1]).Magnitude
		local m1 = (t.prowS[1] + t.prowS[2]) / 2 + outS * 1.4
		table.insert(facets, { cf = CFrame.lookAt(V3(m1.X, sy, m1.Z), V3(m1.X, sy, m1.Z) + outS), w = w1, h = sy1 - sy0 })
		local dw = 220 - 182
		table.insert(facets, { cf = CFrame.lookAt(V3(182 + dw / 2, sy, fz + 1.4), V3(182 + dw / 2, sy, fz + 10)), w = dw, h = sy1 - sy0 })
		spanScreen(f, facets, rng)
	end

	-- The Dundas face of the tall part, west to east.
	do
		local function south(x, y, out, zf)
			local z = (zf or fz) + (out or 1.2)
			return CFrame.lookAt(V3(x, y, z), V3(x, y, z + 10))
		end
		-- Grey fins up the wall by the prow, a bar's sign on them.
		for x = 184, 206, 1.6 do
			deco(f, V3(0.3, 70, 1.4), CFrame.new(x, 97, fz + 0.7), C(150, 152, 156), M.Metal)
		end
		sign(f, south(195, 118, 1.6), V3(18, 4, 0.3), "springhill", C(40, 40, 44), C(255, 236, 220), Enum.Font.Bodoni)
		sign(f, south(190, 56, 0.9), V3(12, 4, 0.3), "the bowlroom", C(24, 24, 26), C(255, 255, 255), Enum.Font.GothamBold)
		-- Shop signs over the third floor.
		sign(f, south(196, 46.5, 0.9), V3(20, 3.6, 0.3), "DOLLAR DEPOT", C(230, 214, 40), C(20, 110, 50))
		sign(f, south(216, 46.5, 0.9), V3(16, 3.6, 0.3), "LITTLE NORTH", C(200, 40, 36), C(255, 236, 120))
		-- The tall narrow screen standing out from the wall, a narrower one,
		-- the big one on the range by the bend, a narrow one at the bend.
		screen(f, south(234, 105.5, 3), 14, 105, rng)
		for _, y in ipairs({ 62, 108, 154 }) do
			deco(f, V3(12, 0.8, 2.4), south(234, y, 1.4), STEEL, M.Metal)
		end
		screen(f, south(249, 132, 1.2, -6344.6), 10, 40, rng)
		screen(f, south(268.7, 128, 1.2, -6344.6), 27, 44, rng)
		screen(f, south(292, 126, 1.2, -6343.7), 10, 64, rng)
		-- In front of the bend, (248.9-283.6, -6344.6 to -6337.9): two storeys
		-- overhanging the sidewalk from 5.9 m, glazed, a patio on top at 16.4 m.
		local tz, ox0, ox1 = -6344.6, 248.9, 283.6
		local oy0 = 5.9 * KM
		local ow, ox = ox1 - ox0, (ox0 + ox1) / 2
		solid(f, V3(ow, LOW - oy0, 6.7), CFrame.new(ox, (oy0 + LOW) / 2, tz + 3.35), TENOR_GREY, M.Concrete)
		pane(f, V3(ow - 1, LOW - oy0 - 3, 0.3), CFrame.new(ox, (oy0 + LOW) / 2 - 0.5, tz + 6.85), C(52, 66, 78), 0.6)
		deco(f, V3(ow + 0.2, 1.6, 0.8), CFrame.new(ox, LOW - 0.8, tz + 6.9), TENOR_DARK, M.Metal)
		local rail = deco(f, V3(ow, 3.2, 0.2), CFrame.new(ox, LOW + 1.6, tz + 6.6), C(190, 214, 224), M.Glass)
		rail.Transparency = 0.5
		for _, x in ipairs({ 254, 266, 278 }) do
			deco(f, V3(0.3, 6, 0.3), CFrame.new(x, LOW + 3, tz + 3.5), C(40, 40, 42), M.Metal)
			local um = deco(f, V3(6, 0.6, 6), CFrame.new(x, LOW + 6, tz + 3.5), C(196, 40, 36), M.Fabric)
			um.CastShadow = false
		end
		-- The round bay on the east end (radius 10, to 20.9 m) and the slim
		-- round tower on its face (radius 3.3, to the east end's top).
		for _, c in ipairs({ { 10, h.bay, TENOR_GREY }, { 3.3, h.top, TENOR_DARK } }) do
			local cyl = solid(f, V3(c[2], c[1] * 2, c[1] * 2), CFrame.new(380.5, c[2] / 2, -6300.3) * CFrame.Angles(0, 0, math.rad(90)), c[3], M.Concrete)
			cyl.Shape = Enum.PartType.Cylinder
		end
	end

	-- The deep canopy along Dundas on round columns, the cinema's name on its
	-- fascia, shop windows under it.
	do
		local x0, x1, y, depth = 184, 290, 18, 10
		local zc = fz + depth / 2
		local deck = deco(f, V3(x1 - x0, 0.4, depth), CFrame.new((x0 + x1) / 2, y, zc), C(200, 220, 228), M.Glass)
		deck.Transparency = 0.5
		deco(f, V3(x1 - x0, 2.6, 0.8), CFrame.new((x0 + x1) / 2, y + 0.6, fz + depth), C(52, 54, 58), M.Metal)
		for x = x0 + 2, x1 - 1, 26 do
			local col = solid(f, V3(y - KERB, 1.3, 1.3), CFrame.new(x, (y + KERB) / 2, fz + depth - 0.6) * CFrame.Angles(0, 0, math.rad(90)), C(196, 200, 204), M.Metal)
			col.Shape = Enum.PartType.Cylinder
		end
		sign(f, CFrame.lookAt(V3(240, y + 0.6, fz + depth + 0.45), V3(240, y + 0.6, fz + depth + 10)), V3(24, 2.2, 0.2), "CITY CINEMAS", C(20, 20, 22), C(255, 206, 60))
		local dundas = wallOut(V3(x0, 0, fz), V3(284, 0, fz), V3(0, 0, 1))
		local n = math.floor(dundas.len / 13 + 0.5)
		local bay = dundas.len / n
		for k = 0, n - 1 do
			local u = (k + 0.5) * bay
			local g = Util.solid(f, V3(bay - 1, 12, 0.4), dundas:at(u, KERB + 6, 0.2), C(150, 176, 186), M.Glass)
			g.Transparency = 0.35
			Util.nightWindow(g, 0.8)
			sign(f, dundas:at(u, KERB + 13.6, 0.5), V3(bay - 2, 1.8, 0.3), Util.pick(rng, NE.shops), C(16, 16, 18), Util.pick(rng, { C(255, 255, 255), C(255, 214, 90), C(120, 230, 255) }), Enum.Font.GothamBold)
		end
	end

	-- Paving where the old, larger corner stood: from Roads' sidewalks (Yonge's
	-- to x 140, Dundas's to z -6344) to the real walls.
	for _, r in ipairs({ { 140, 184, -6372, -6344 }, { 184, 284.2, -6345.6, -6344 } }) do
		local p = solid(f, V3(r[2] - r[1], KERB, r[4] - r[3]), CFrame.new((r[1] + r[2]) / 2, KERB / 2, (r[3] + r[4]) / 2), C(170, 168, 162), M.Pavement)
		p.Name = "Pavement"
		Util.texture(p, Enum.NormalId.Top, "sidewalk_slabs", 10, 10)
	end
	CollectionService:AddTag(folder, "BillboardCanyon")
	print(string.format("[YongeDundas] north-east corner (10 Dundas East): %d parts, drum %.0f, range %.0f, tall %.0f-%.0f", Util.totalParts() - before, LOW, t.range, h.dundas, h.top))
end

return YongeDundas
