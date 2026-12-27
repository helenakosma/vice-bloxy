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
-- North-east corner (10 Dundas St East):
--   * a curved glass drum on the corner: four storeys of glazing with grey
--     spandrels, a store name round its top storey and the cinema's crown above;
--   * behind and above, set back, the ten-storey mass curves too: a screen wraps
--     it from Yonge round on to Dundas (one ad spread across all the panels);
--   * grey metal panels and glass bands on the masses (from the OSM footprints
--     and heights, via World/RealBlocks), shopfronts under a glass canopy on
--     steel arms along both streets, a tall stack of screens up the Yonge side.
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
local PANEL = C(138, 144, 150) -- 10 Dundas East's grey metal panels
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
		if door == "ttc" then
			-- The subway door (Dundas station's north-west entrance): open, in a
			-- steel frame, a TTC sign where the shops have their transom.
			for _, side in ipairs({ -1, 1 }) do
				deco(f, V3(0.8, 14, 0.9), w:at(u + side * (bay / 2 - 2.5), KERB + 7, 0.45), C(40, 40, 44), M.Metal)
			end
			deco(f, V3(bay - 4.2, 1, 0.9), w:at(u, KERB + 14.5, 0.45), C(40, 40, 44), M.Metal)
			sign(f, w:at(u, KERB + 16.6, 0.5), V3(bay - 4.6, 2.6, 0.4), "TTC  SUBWAY", C(255, 255, 255), C(218, 37, 29))
		elseif door then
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
	-- (The plinth stops either side of the subway door.)
	local gapA, gapB = w.len, w.len
	for k = 0, n - 1 do
		if doors[k + 1] == "ttc" then
			gapA, gapB = k * bay + 2.5, (k + 1) * bay - 2.5
		end
	end
	for _, r in ipairs({ { 0, gapA }, { gapB, w.len } }) do
		if r[2] - r[1] > 0.1 then
			deco(f, V3(r[2] - r[1], NW.plinth, 0.7), w:at((r[1] + r[2]) / 2, NW.plinth / 2, 0.35), GRANITE, M.Granite)
		end
	end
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
	-- Behind the third bay on Dundas, the subway entrance: a vestibule and the
	-- stair down to the Eaton Centre passage (Transit builds the stair).
	local st = T.DUNDAS_NW_STAIR
	local dundasDoors = { [3] = true }
	if st and st.x0 - 4 > x0 + 2 and st.x1 + 4 < x1 - R - 2 then
		dundasDoors = { [3] = "ttc" }
		local vx0, vx1, vzN, vh = st.x0 - 4, st.x1 + 4, st.zBottom - 3, 20
		local hx0, hx1, hzN, hzS = st.x0 - 0.5, st.x1 + 0.5, st.zBottom - 1, st.zTop + 1
		for _, b in ipairs({
			{ x0, vx0, z0, z1, 0, NW.roof },
			{ vx1, x1 - R, z0, z1, 0, NW.roof },
			{ vx0, vx1, z0, vzN, 0, NW.roof },
			{ vx0, vx1, vzN, z1, vh, NW.roof },
		}) do
			stoneTexture(solid(f, V3(b[2] - b[1], b[6] - b[5], b[4] - b[3]), CFrame.new((b[1] + b[2]) / 2, (b[5] + b[6]) / 2, (b[3] + b[4]) / 2), STONE, M.Limestone))
		end
		-- Floor round the stair opening, tiled walls, a lit ceiling.
		local tile = C(214, 208, 192)
		for _, r in ipairs({ { vx0, hx0, vzN, z1 }, { hx1, vx1, vzN, z1 }, { hx0, hx1, vzN, hzN }, { hx0, hx1, hzS, z1 } }) do
			if r[2] - r[1] > 0.1 and r[4] - r[3] > 0.1 then
				solid(f, V3(r[2] - r[1], KERB, r[4] - r[3]), CFrame.new((r[1] + r[2]) / 2, KERB / 2, (r[3] + r[4]) / 2), C(176, 172, 164), M.Granite)
			end
		end
		deco(f, V3(0.2, vh - KERB, z1 - vzN - 1), CFrame.new(vx0 + 0.1, (KERB + vh) / 2, (vzN + z1) / 2), tile, M.CeramicTiles)
		deco(f, V3(0.2, vh - KERB, z1 - vzN - 1), CFrame.new(vx1 - 0.1, (KERB + vh) / 2, (vzN + z1) / 2), tile, M.CeramicTiles)
		deco(f, V3(vx1 - vx0, vh - KERB, 0.2), CFrame.new((vx0 + vx1) / 2, (KERB + vh) / 2, vzN + 0.1), tile, M.CeramicTiles)
		deco(f, V3(vx1 - vx0, 0.4, z1 - vzN), CFrame.new((vx0 + vx1) / 2, vh - 0.2, (vzN + z1) / 2), C(230, 230, 226), M.SmoothPlastic)
		for _, z in ipairs({ z1 - 12, vzN + 12 }) do
			local strip = deco(f, V3(8, 0.15, 1.4), CFrame.new((vx0 + vx1) / 2, vh - 0.45, z), C(255, 248, 236), M.Neon)
			strip.CastShadow = false
			local light = Instance.new("SurfaceLight")
			light.Face = Enum.NormalId.Bottom
			light.Range, light.Brightness = 18, 1.2
			light.Parent = strip
		end
		do
			local p = V3((st.x0 + st.x1) / 2, vh - 3, vzN + 0.5)
			sign(f, CFrame.lookAt(p, p + V3(0, 0, 1)), V3(10, 1.6, 0.3), "▼ TRAINS · EATON CENTRE", C(22, 22, 26), C(255, 255, 255), Enum.Font.GothamBold)
		end
		-- The street wall either side of the doorway (the bays' glass is only a skin).
		local lenD = x1 - R - x0
		local bayD = lenD / math.max(1, math.floor(lenD / NW.bay + 0.5))
		local dc, half = x0 + 2.5 * bayD, bayD / 2 - 2.9
		for _, r in ipairs({ { vx0, dc - half }, { dc + half, vx1 } }) do
			if r[2] - r[1] > 0.1 then
				stoneTexture(solid(f, V3(r[2] - r[1], vh, 1), CFrame.new((r[1] + r[2]) / 2, vh / 2, z1 - 0.5), STONE, M.Limestone), { Front, Enum.NormalId.Back })
			end
		end
	else
		stoneTexture(solid(f, V3(x1 - R - x0, NW.roof, z1 - z0), CFrame.new((x0 + x1 - R) / 2, NW.roof / 2, (z0 + z1) / 2), STONE, M.Limestone))
	end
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
	drumR = 44, upperR = 36, drumTop = 52, setback = 8, canopy = 15,
	shops = { "STRIDE", "PIXEL HUB", "SUGAR RUSH", "TRENDLINE", "BURGER BAR", "SNEAKER VAULT", "GLOW BEAUTY", "SOUND LAB" },
}

local function lowerFaces(letters)
	if letters == "^" then
		return letters
	end
	return string.lower(letters or "")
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

function YongeDundas.northEast(folder, boxes, rng)
	local before = Util.totalParts()
	local T = TorontoLayout
	local xW = T.YONGE_X + ROAD_HALF.yonge -- Yonge's east building line
	local zS = (T.streetZ("Dundas St", xW) or -6311) - ROAD_HALF.major -- Dundas's north building line at Yonge
	local cc = V3(xW + NE.drumR, 0, zS - NE.drumR) -- the drum's centre
	local upperS = zS - NE.setback

	-- The masses, from OSM, less the corner (the drum and its curved upper part
	-- replace the footprint's steps there). The tall bar along Dundas stands back
	-- above the drum's top; the dressing here brings its own shopfronts.
	local masses = {}
	local function add(b)
		table.insert(masses, b)
	end
	for _, b in ipairs(boxes) do
		local cx, cz = (b[1] + b[3]) / 2, (b[2] + b[4]) / 2
		local box = { b[1], b[2], b[3], b[4], b[5], b[6], b[1] >= 290 and b[7] or lowerFaces(b[7]) }
		if box[1] < cc.X and box[4] > cc.Z then
			if cx < cc.X and cz > cc.Z then
				continue
			elseif cx >= cc.X then
				box[1] = cc.X
			else
				box[4] = cc.Z
			end
		end
		if box[6] > 60 and box[4] > upperS and box[1] < 290 then
			add({ box[1], box[2], box[3], box[4], box[5], NE.drumTop, box[7] })
			if upperS - box[2] > 1 then
				add({ box[1], box[2], box[3], upperS, NE.drumTop, box[6], box[7] })
			end
		else
			add(box)
		end
	end
	local top = 0
	for _, b in ipairs(masses) do
		top = math.max(top, b[6])
	end
	local model = Util.buildingModel(folder, "Real")
	RealBlocks.buildBuilding(model, { id = "tenor", style = "steel", levels = 10, boxes = masses, colour = { 138, 144, 150 } }, {}, {}, rng, true)

	-- The drum: four storeys of curved glazing, the store's name round its top
	-- storey, the cinema's crown above, a glass rail round its roof.
	local f = Util.buildingModel(folder, "Drum")
	quarterFill(f, cc, NE.drumR - 0.6, -1, 1, 0, NE.drumTop, PANEL, M.Metal, 8)
	quarterFill(f, cc, NE.upperR - 0.6, -1, 1, NE.drumTop, top, PANEL, M.Metal, 6)
	solid(f, V3(cc.X - (xW + NE.drumR - NE.upperR), top - NE.drumTop, 9), CFrame.new((cc.X + xW + NE.drumR - NE.upperR) / 2, (NE.drumTop + top) / 2, cc.Z - 4.5), PANEL, M.Metal)
	local segs = arc(cc, NE.drumR, math.pi, math.pi / 2, 14)
	local band, crown, shopBand = {}, {}, {}
	for _, sg in ipairs(segs) do
		local w = sg.w + 0.3
		local g = Util.solid(f, V3(sg.w, 10.6, 0.4), segCF(sg, KERB + 5.3, 0.2), C(150, 176, 186), M.Glass)
		g.Transparency = 0.35
		Util.nightWindow(g, 0.8)
		deco(f, V3(w, 4, 0.8), segCF(sg, 16, 0.4), PANEL, M.Metal)
		pane(f, V3(sg.w, 22, 0.3), segCF(sg, 29, 0.1), C(64, 96, 120), 0.5)
		deco(f, V3(w, 2, 0.6), segCF(sg, 29, 0.35), PANEL, M.Metal)
		deco(f, V3(w, 12, 0.8), segCF(sg, 46, 0.4), C(46, 48, 52), M.Metal)
		local rail = deco(f, V3(w, 2.6, 0.2), segCF(sg, NE.drumTop + 1.3, -0.4), C(190, 214, 224), M.Glass)
		rail.Transparency = 0.5
		table.insert(band, { cf = segCF(sg, 25, 0.5), w = sg.w, h = 4.5 })
		table.insert(shopBand, { cf = segCF(sg, KERB + 12.2, 0.5), w = sg.w, h = 1.8 })
		table.insert(crown, { cf = segCF(sg, 47, 0.9), w = sg.w, h = 5 })
	end
	for k = 0, #segs do
		local th = math.pi + (math.pi / 2 - math.pi) * k / #segs
		local d = V3(math.cos(th), 0, math.sin(th))
		local p = cc + d * (NE.drumR + 0.45)
		deco(f, V3(0.5, 22, 0.5), CFrame.lookAt(V3(p.X, 29, p.Z), V3(p.X, 29, p.Z) + d), C(40, 42, 46), M.Metal)
	end
	-- The store's name across the glass of the second storey, the sports shop's
	-- black band over the ground floor (as at the real corner).
	spanSign(f, band, "NORTHWIND", C(236, 238, 240), Enum.Font.GothamMedium)
	spanSign(f, shopBand, "STRIDE", C(255, 255, 255), Enum.Font.GothamBlack, C(16, 16, 18))
	spanSign(f, crown, "CITY CINEMAS", C(255, 206, 60), Enum.Font.GothamBlack)

	-- The curved screen round the upper part, carried on along its Dundas face.
	local facets = {}
	for _, sg in ipairs(arc(cc, NE.upperR, math.pi, math.pi / 2, 9)) do
		table.insert(facets, { cf = segCF(sg, 88, 1.2), w = sg.w, h = 52 })
	end
	local flatW = 54
	table.insert(facets, { cf = CFrame.lookAt(V3(cc.X + flatW / 2, 88, upperS + 1.2), V3(cc.X + flatW / 2, 88, upperS + 10)), w = flatW, h = 52 })
	spanScreen(f, facets, rng)
	-- On the drum's roof terrace: a red screen facing the intersection.
	do
		local d = V3(-math.sqrt(0.5), 0, math.sqrt(0.5))
		local p = cc + d * (NE.drumR - 3)
		local cf = CFrame.lookAt(V3(p.X, NE.drumTop + 6, p.Z), V3(p.X, NE.drumTop + 6, p.Z) + d)
		screen(f, cf, 22, 7, rng, C(150, 24, 30))
		for _, side in ipairs({ -8, 8 }) do
			deco(f, V3(0.6, 3, 0.6), cf * CFrame.new(side, -5, 0.6), C(40, 42, 46), M.Metal)
		end
	end
	-- On the Dundas face, east of the curved screen: a tall narrow screen, a
	-- big screen on the higher block, and the grey wall with round lights over
	-- the shops (Street View, Oct 2020).
	do
		local fz = upperS + 1.2
		local function south(x, y)
			return CFrame.lookAt(V3(x, y, fz), V3(x, y, fz + 10))
		end
		screen(f, south(cc.X + flatW + 8, 86), 9, 58, rng)
		screen(f, south(274, 84), 30, 34, rng)
		local wz = zS + 0.5
		deco(f, V3(56, 30, 0.6), CFrame.new(222, 32.5, wz), C(156, 160, 164), M.Metal)
		for _, y in ipairs({ 23, 31, 39 }) do
			for x = 198, 246, 8 do
				local disc = deco(f, V3(0.4, 4, 4), CFrame.new(x, y, wz + 0.4) * CFrame.Angles(0, math.rad(90), 0), C(214, 218, 220), M.SmoothPlastic)
				disc.Shape = Enum.PartType.Cylinder
				disc.CastShadow = false
			end
		end
		sign(f, CFrame.lookAt(V3(222, 44.5, wz + 0.5), V3(222, 44.5, wz + 10)), V3(26, 3.4, 0.3), "DOLLAR DEPOT", C(22, 120, 60), C(255, 255, 255))
	end
	-- A tall stack of screens up the higher block, facing Yonge.
	do
		local x, z0, z1 = 261 - 0.6, -6449, -6398
		for _, b in ipairs(masses) do
			if b[6] > 100 and b[1] > 250 and b[1] < 270 and b[2] < -6400 then
				x, z0 = b[1] - 0.6, math.max(b[2], -6449)
			end
		end
		local zc = (z0 + z1) / 2
		screen(f, CFrame.lookAt(V3(x, 98, zc), V3(x - 10, 98, zc)), z1 - z0 - 6, 40, rng)
	end

	-- Shopfronts and the canopy: along Yonge up to the drum, round it, along Dundas.
	local yonge = wallOut(V3(xW, 0, -6556), V3(xW, 0, cc.Z), V3(-1, 0, 0))
	shopRun(f, yonge, rng)
	local dundas = wallOut(V3(cc.X, 0, zS), V3(288, 0, zS), V3(0, 0, 1))
	shopRun(f, dundas, rng)
	for k, sg in ipairs(segs) do
		local c = deco(f, V3(sg.w + 0.8, 0.3, 6), segCF(sg, NE.canopy, 3.2), C(200, 220, 228), M.Glass)
		c.Transparency = 0.5
		deco(f, V3(sg.w + 1.2, 0.6, 0.6), segCF(sg, NE.canopy, 6.2), C(196, 200, 204), M.Metal)
		if k % 2 == 0 then
			Util.beam(f, segCF(sg, NE.canopy + 6.5, 0.3).Position, segCF(sg, NE.canopy + 0.2, 6).Position, 0.25, C(196, 200, 204), M.Metal)
		end
	end
	table.insert(Buildings.footprints, { (xW + cc.X) / 2, (zS + cc.Z) / 2, cc.X - xW, zS - cc.Z, 0 })
	CollectionService:AddTag(folder, "BillboardCanyon")
	print(string.format("[YongeDundas] north-east corner (10 Dundas East): %d parts", Util.totalParts() - before))
end

return YongeDundas
