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

local STONE = C(200, 194, 182) -- pale limestone, weathered
local STONE_DARK = C(170, 164, 152)
local GRANITE = C(78, 78, 80)
local GLASS_GREEN = C(50, 64, 62)
local BAND = C(26, 26, 28)
local STEEL = C(64, 66, 70)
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

-- A straight wall: points along it from a (u = 0) towards b, `out` the outward
-- normal. at(u, y, d) is a CFrame d studs out from the wall, facing out.
local function wall(a, b)
	local t = (b - a).Unit
	local out = V3(t.Z, 0, -t.X) -- right of the direction of travel...
	return {
		len = (b - a).Magnitude,
		t = t,
		at = function(self, u, y, d, outward)
			local n = outward or self.out
			local p = a + t * u + n * (d or 0)
			return CFrame.lookAt(V3(p.X, y, p.Z), V3(p.X, y, p.Z) + n)
		end,
		out = out,
	}
end
local function wallOut(a, b, out)
	local w = wall(a, b)
	w.out = out
	return w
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
		deco(f, V3(2.6, NW.groundTop - NW.plinth, 0.8), w:at(u, (NW.plinth + NW.groundTop) / 2, 0.4), STONE, M.Limestone)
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
			deco(f, V3(bay - 4.4, 0.6, 0.9), w:at(u, 3.3, 0.45), STONE_DARK, M.Limestone) -- sill
		end
		-- The little stone hood over each ground-floor opening.
		deco(f, V3(bay - 3.4, 1.0, 1.6), w:at(u, 19.6, 0.8), STONE, M.Limestone)
		deco(f, V3(bay - 4.2, 0.6, 1.1), w:at(u, 18.9, 0.55), STONE_DARK, M.Limestone)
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
	screen(f, w:at(w.len / 2 - 4, (NW.cornice + 2 + NW.bandTop) / 2, 1.2), math.min(60, w.len - 16), 7.4, rng, BAND)
end

function YongeDundas.northWest(folder, rng)
	local T = TorontoLayout
	local x1 = T.YONGE_X - ROAD_HALF.yonge -- Yonge's west building line
	local dz = T.streetZ("Dundas St", x1) or T.streetZ("Dundas St", T.YONGE_X)
	local z1 = dz + ... == nil and 0 or 0 -- (placeholder, replaced below)
	return x1, z1
end

return YongeDundas
