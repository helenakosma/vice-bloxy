-- The inside of a home: the "studio" interior (Shared/HomeGrid.Interiors.studio),
-- dressed as a furnished residence room. Services/Housing builds one copy per
-- character who's home (instanced, stacked high above the map) and calls
-- HomeRoom.paint / HomeRoom.decorate when the owner changes something in the
-- phone's Home app.
--
-- Layout (studs from the floor's centre; x across, z towards the door, the
-- room is 28 x 22 and 12 high). Every built-in piece stays inside its
-- HomeGrid fixture rectangle, so saved furniture still fits:
--   bed and nightstand   x -14..-7,    z -11..-1     (back left)
--   shower               x 8.6..14,    z -11..-5.7   (back right)
--   kitchenette, fridge  x 11.3..14,   z -1..11      (right wall)
--   desk and chair       x -14..-9.4,  z 2.2..7.8    (left wall)
--   wardrobe             x -14..-11.7, z 8.3..11     (front left corner)
--   way in               x -3..3,      z 6..11       (door in the front wall)
-- Wall pieces in open floor (window, posters, clock) sit flush or high up.
-- About 150 parts; posters add 1 each, fairy lights 30. One PointLight (two
-- with fairy lights, when the ceiling light is off).
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Assets = require(ReplicatedStorage.Shared.Assets)

local HomeRoom = {}

local C = Color3.fromRGB
local V = Vector3.new
local M = Enum.Material
local N = Enum.NormalId

local WHITE = C(246, 246, 242)
local WOOD = C(176, 136, 98)
local DARK = C(52, 54, 60)
local METAL = C(196, 198, 204)
local GLASS = C(200, 228, 240)

local function texture(p, face, name, u, v)
	local id = Assets.get(name)
	if not id then
		return nil
	end
	local t = Instance.new("Texture")
	t.Name = "Tex"
	t.Texture = id
	t.Face = face
	t.StudsPerTileU = u
	t.StudsPerTileV = v or u
	t.Color3 = p.Color
	t.Parent = p
	return t
end

-- Colours a part and the tint of any texture on it.
local function recolour(p, colour)
	p.Color = colour
	for _, t in ipairs(p:GetChildren()) do
		if t:IsA("Texture") then
			t.Color3 = colour
		end
	end
end

local function label(parent, props)
	local l = Instance.new("TextLabel")
	l.BackgroundTransparency = 1
	l.Font = Enum.Font.GothamBlack
	l.TextScaled = true
	for k, v in pairs(props) do
		l[k] = v
	end
	l.Parent = parent
	return l
end

local function frame(parent, colour, pos, size, props)
	local f = Instance.new("Frame")
	f.BorderSizePixel = 0
	f.BackgroundColor3 = colour
	f.Position = pos
	f.Size = size
	for k, v in pairs(props or {}) do
		f[k] = v
	end
	f.Parent = parent
	return f
end

local function surface(p, face, ppS)
	local g = Instance.new("SurfaceGui")
	g.Face = face
	g.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	g.PixelsPerStud = ppS or 40
	g.LightInfluence = 0
	g.Parent = p
	return g
end

-- The view out of the window: an evening sky over a city's glow. The room is
-- far above the map, so this is a painted pane, not a real view.
local function skyline(pane)
	local g = surface(pane, N.Back, 40)
	g.Brightness = 1.4
	local sky = frame(g, WHITE, UDim2.fromScale(0, 0), UDim2.fromScale(1, 1))
	local grad = Instance.new("UIGradient")
	grad.Rotation = 90
	grad.Color = ColorSequence.new({
		ColorSequenceKeypoint.new(0, C(70, 110, 190)),
		ColorSequenceKeypoint.new(0.55, C(150, 160, 220)),
		ColorSequenceKeypoint.new(0.8, C(255, 176, 130)),
		ColorSequenceKeypoint.new(1, C(255, 214, 150)),
	})
	grad.Parent = sky
	local towers = { { 0.02, 0.42, 0.1 }, { 0.13, 0.55, 0.08 }, { 0.22, 0.34, 0.12 }, { 0.36, 0.62, 0.07 }, { 0.45, 0.47, 0.11 }, { 0.6, 0.38, 0.09 }, { 0.7, 0.58, 0.1 }, { 0.82, 0.44, 0.08 }, { 0.9, 0.3, 0.1 } }
	for i, t in ipairs(towers) do
		local tower = frame(sky, C(30, 34, 58), UDim2.fromScale(t[1], 1 - t[2]), UDim2.fromScale(t[3], t[2]))
		for w = 1, 3 do
			frame(tower, C(255, 224, 150), UDim2.fromScale(0.2 + ((i + w) % 3) * 0.25, 0.12 + w * 0.22), UDim2.fromScale(0.14, 0.06))
		end
	end
	-- a tall needle tower with a pod on the skyline
	frame(sky, C(30, 34, 58), UDim2.fromScale(0.535, 0.1), UDim2.fromScale(0.012, 0.9))
	frame(sky, C(30, 34, 58), UDim2.fromScale(0.52, 0.3), UDim2.fromScale(0.042, 0.06))
	frame(sky, C(255, 90, 90), UDim2.fromScale(0.536, 0.08), UDim2.fromScale(0.01, 0.02))
end

-- Builds the room. opts.suite: shown on the door's plaque.
-- Returns model, parts, spawn CFrame. parts holds what Housing and decorate
-- need: walls, floor, door, bed, shower (prompts go on these), plus
-- trim/headboard (accent), bedding, light, diffuser, strip, origin.
function HomeRoom.build(origin, name, opts)
	opts = opts or {}
	local model = Instance.new("Model")
	model.Name = name
	local function at(x, y, z, ry, rx, rz)
		return origin * CFrame.new(x, y, z) * CFrame.Angles(math.rad(rx or 0), math.rad(ry or 0), math.rad(rz or 0))
	end
	local function box(partName, size, cf, colour, material, props)
		local p = Instance.new("Part")
		p.Name = partName
		p.Anchored = true
		p.Size = size
		p.CFrame = cf
		p.Color = colour
		p.Material = material or M.SmoothPlastic
		p.TopSurface = Enum.SurfaceType.Smooth
		p.BottomSurface = Enum.SurfaceType.Smooth
		for k, v in pairs(props or {}) do
			p[k] = v
		end
		p.Parent = model
		return p
	end
	-- vertical cylinder (Roblox cylinders run along X)
	local function disc(partName, height, diameter, x, y, z, colour, material, props)
		local p = box(partName, V(height, diameter, diameter), at(x, y, z, 0, 0, 90), colour, material, props)
		p.Shape = Enum.PartType.Cylinder
		return p
	end
	-- cylinder whose axis runs along z (faces the front/back walls)
	local function knob(partName, depth, diameter, x, y, z, colour)
		local p = box(partName, V(depth, diameter, diameter), at(x, y, z, 90), colour, M.Metal)
		p.Shape = Enum.PartType.Cylinder
		return p
	end
	local parts = { walls = {}, trim = {}, bedding = {}, origin = origin }
	local function trim(p)
		table.insert(parts.trim, p)
		return p
	end
	local plaster = M.Plaster

	-- Shell ------------------------------------------------------------------
	parts.floor = box("Floor", V(28, 1, 22), at(0, -0.5, 0), C(176, 132, 88), M.WoodPlanks)
	box("Ceiling", V(28, 1, 22), at(0, 12.5, 0), WHITE, plaster)
	for _, w in ipairs({
		{ "WallBack", V(30, 14, 1), 0, -11.5 },
		{ "WallLeft", V(1, 14, 22), -14.5, 0 },
		{ "WallRight", V(1, 14, 22), 14.5, 0 },
		{ "WallFrontL", V(13, 14, 1), -8.5, 11.5 },
		{ "WallFrontR", V(13, 14, 1), 8.5, 11.5 },
	}) do
		table.insert(parts.walls, box(w[1], w[2], at(w[3], 6, w[4]), WHITE, plaster))
	end
	table.insert(parts.walls, box("Lintel", V(4, 5, 1), at(0, 10.5, 11.5), WHITE, plaster))

	-- Trim: baseboards and crown (accent colour) -----------------------------
	trim(box("Baseboard", V(28, 0.7, 0.2), at(0, 0.35, -10.9), WHITE))
	trim(box("Baseboard", V(0.2, 0.7, 22), at(-13.9, 0.35, 0), WHITE))
	trim(box("Baseboard", V(0.2, 0.7, 22), at(13.9, 0.35, 0), WHITE))
	trim(box("Baseboard", V(11.6, 0.7, 0.2), at(-8.2, 0.35, 10.9), WHITE))
	trim(box("Baseboard", V(11.6, 0.7, 0.2), at(8.2, 0.35, 10.9), WHITE))
	trim(box("Crown", V(28, 0.5, 0.5), at(0, 11.75, -10.75), WHITE))
	trim(box("Crown", V(0.5, 0.5, 21), at(-13.75, 11.75, 0), WHITE))
	trim(box("Crown", V(0.5, 0.5, 21), at(13.75, 11.75, 0), WHITE))
	trim(box("Crown", V(28, 0.5, 0.5), at(0, 11.75, 10.75), WHITE))

	-- Ceiling light (a real light; colour and brightness from the preset) ----
	disc("LightBase", 0.3, 3.4, 0, 11.85, 0, WHITE)
	parts.diffuser = disc("LightDiffuser", 0.5, 2.8, 0, 11.55, 0, C(255, 236, 210), M.Neon)
	local light = Instance.new("PointLight")
	light.Range = 32
	light.Brightness = 1.4
	light.Color = C(255, 222, 180)
	light.Shadows = false
	light.Parent = parts.diffuser
	parts.light = light
	disc("SmokeAlarm", 0.25, 0.9, 4, 11.88, 3, WHITE)

	-- Window: frame, sill, blinds, a painted evening view ---------------------
	local pane = box("WindowView", V(9, 5, 0.2), at(0, 6.5, -10.9), C(150, 170, 220))
	skyline(pane)
	trim(box("WindowFrame", V(9.8, 0.4, 0.4), at(0, 9.2, -10.8), WHITE))
	trim(box("WindowFrame", V(9.8, 0.4, 0.4), at(0, 3.8, -10.8), WHITE))
	trim(box("WindowFrame", V(0.4, 5.8, 0.4), at(-4.7, 6.5, -10.8), WHITE))
	trim(box("WindowFrame", V(0.4, 5.8, 0.4), at(4.7, 6.5, -10.8), WHITE))
	trim(box("Mullion", V(0.2, 5, 0.25), at(0, 6.5, -10.75), WHITE))
	box("Sill", V(10.6, 0.25, 0.9), at(0, 3.55, -10.55), WOOD, M.Wood)
	box("BlindRail", V(9.2, 0.35, 0.35), at(0, 8.85, -10.5), WHITE)
	for i, y in ipairs({ 8.5, 8.2, 7.9, 7.6 }) do
		box("BlindSlat" .. i, V(9, 0.08, 0.45), at(0, y, -10.5, 0, 25), C(236, 232, 222))
	end
	box("BlindBar", V(9.1, 0.15, 0.45), at(0, 7.35, -10.5), WHITE)
	box("BlindCord", V(0.05, 2.4, 0.05), at(4.2, 6.3, -10.3), WHITE)
	box("SillPot", V(0.7, 0.6, 0.7), at(-3, 3.98, -10.55), C(196, 110, 80))
	box("SillPlant", V(1, 1, 1), at(-3, 4.6, -10.55), C(80, 150, 90), M.Grass, { Shape = Enum.PartType.Ball })

	-- Door out, with a frame and handle ----------------------------------------
	parts.door = box("Door", V(3.9, 7.9, 0.4), at(0, 3.95, 11.3), C(132, 94, 64), M.Wood)
	texture(parts.door, N.Front, "mall_wood", 4, 8)
	trim(box("DoorCasing", V(0.45, 8.4, 0.2), at(-2.2, 4.2, 10.9), WHITE))
	trim(box("DoorCasing", V(0.45, 8.4, 0.2), at(2.2, 4.2, 10.9), WHITE))
	trim(box("DoorCasing", V(4.85, 0.45, 0.2), at(0, 8.2, 10.9), WHITE))
	knob("HandleRose", 0.12, 0.45, 1.4, 3.8, 11.05, METAL)
	box("Handle", V(0.7, 0.12, 0.12), at(1.15, 3.8, 10.95), METAL, M.Metal)
	box("KickPlate", V(3.6, 0.8, 0.05), at(0, 0.5, 11.08), METAL, M.Metal)
	if opts.suite then
		local plaque = box("SuitePlaque", V(1.6, 0.55, 0.05), at(0, 6.4, 11.08), C(40, 42, 48))
		label(surface(plaque, N.Front, 60), {
			Size = UDim2.fromScale(1, 1),
			Text = "Suite " .. tostring(opts.suite),
			TextColor3 = C(240, 240, 240),
		})
	end
	box("LightSwitch", V(0.4, 0.6, 0.08), at(2.9, 4.4, 10.96), WHITE)
	knob("Clock", 0.15, 1.6, 0, 10.2, 10.92, WHITE).Material = M.SmoothPlastic
	box("ClockHand", V(0.08, 0.6, 0.05), at(0, 10.45, 10.82), DARK)
	box("ClockHand", V(0.5, 0.08, 0.05), at(0.22, 10.2, 10.82), DARK)
	box("Doormat", V(3.4, 0.06, 1.8), at(0, 0.03, 9.8), C(70, 64, 58), M.Fabric)

	-- Bed: headboard, frame, mattress, duvet, pillows; nightstand --------------
	local headboard = trim(box("Headboard", V(5.2, 4.8, 0.45), at(-11.4, 2.4, -10.75), WHITE, M.Fabric))
	texture(headboard, N.Back, "mall_fabric", 4)
	box("HeadboardCap", V(5.4, 0.3, 0.6), at(-11.4, 4.95, -10.75), WOOD, M.Wood)
	local base = box("BedFrame", V(4.9, 0.9, 8.1), at(-11.4, 0.95, -6.35), WOOD, M.Wood)
	texture(base, N.Right, "mall_wood", 4)
	texture(base, N.Back, "mall_wood", 4)
	for _, leg in ipairs({ { -13.6, -10.2 }, { -9.2, -10.2 }, { -13.6, -2.6 }, { -9.2, -2.6 } }) do
		box("BedLeg", V(0.4, 0.5, 0.4), at(leg[1], 0.25, leg[2]), DARK, M.Metal)
	end
	parts.bed = box("Mattress", V(4.6, 0.9, 7.9), at(-11.4, 1.85, -6.4), C(244, 244, 240), M.Fabric)
	local duvet = box("Duvet", V(4.8, 0.35, 5.9), at(-11.4, 2.45, -5.3), C(52, 72, 120), M.Fabric)
	texture(duvet, N.Top, "mall_fabric", 3)
	local drape = box("DuvetDrape", V(0.15, 1.1, 5.9), at(-8.95, 1.95, -5.3), C(52, 72, 120), M.Fabric)
	local cuff = box("DuvetCuff", V(4.85, 0.45, 1.0), at(-11.4, 2.55, -8.3), C(52, 72, 120), M.Fabric)
	local cushion = box("Cushion", V(1.4, 1.2, 0.4), at(-11.4, 2.95, -9.15, 0, -15), C(52, 72, 120), M.Fabric)
	parts.bedding = { main = { duvet, drape }, cuff = cuff, cushion = cushion }
	box("Pillow", V(1.9, 0.55, 1.3), at(-12.45, 2.6, -9.7, 0, -10), WHITE, M.Fabric)
	box("Pillow", V(1.9, 0.55, 1.3), at(-10.35, 2.6, -9.7, 0, -10), WHITE, M.Fabric)
	box("BedBench", V(4.4, 1.3, 1.1), at(-11.4, 0.65, -1.65), WOOD, M.Wood)
	box("BedBenchTop", V(4.5, 0.2, 1.2), at(-11.4, 1.4, -1.65), C(214, 204, 186), M.Fabric)
	local stand = box("Nightstand", V(1.6, 2.2, 1.8), at(-8.0, 1.1, -10.0), WOOD, M.Wood)
	texture(stand, N.Back, "mall_wood", 3)
	box("Drawer", V(1.4, 0.7, 0.06), at(-8.0, 1.6, -9.08), C(196, 160, 120), M.Wood)
	box("DrawerKnob", V(0.2, 0.2, 0.15), at(-8.0, 1.6, -9.0), METAL, M.Metal)
	box("AlarmClock", V(0.7, 0.4, 0.3), at(-8.2, 2.4, -9.8), DARK)
	box("AlarmDisplay", V(0.5, 0.2, 0.02), at(-8.2, 2.42, -9.64), C(255, 90, 80), M.Neon)
	box("Book", V(0.6, 0.18, 0.9), at(-7.65, 2.29, -10.3), C(60, 110, 160))
	disc("Hamper", 1.8, 1.4, -8.0, 0.9, -2.0, C(196, 190, 176), M.Fabric)
	box("Backpack", V(1.2, 1.5, 0.7), at(-8.0, 0.75, -4.5), C(180, 64, 60), M.Fabric)
	box("BackpackPocket", V(0.9, 0.6, 0.2), at(-8.0, 0.6, -4.1), C(150, 50, 48), M.Fabric)

	-- Desk: lamp, laptop, chair, shelf, corkboard ------------------------------
	local top = box("Desk", V(2.6, 0.25, 5.4), at(-12.65, 3.1, 5.0), WOOD, M.Wood)
	texture(top, N.Top, "mall_wood", 4)
	box("DeskSide", V(2.4, 2.95, 0.2), at(-12.75, 1.5, 2.45), WHITE)
	box("DeskSide", V(2.4, 2.95, 0.2), at(-12.75, 1.5, 7.55), WHITE)
	box("DeskDrawer", V(2.3, 0.9, 1.7), at(-12.75, 2.5, 6.55), WHITE)
	box("DeskDrawerKnob", V(0.12, 0.15, 0.3), at(-11.55, 2.5, 6.55), METAL, M.Metal)
	box("Laptop", V(1.3, 0.08, 1.8), at(-12.2, 3.27, 4.4), C(170, 172, 178), M.Metal)
	box("LaptopScreen", V(0.08, 1.2, 1.8), at(-12.85, 3.85, 4.4), C(40, 42, 48))
	box("LaptopGlow", V(0.02, 1.05, 1.65), at(-12.8, 3.85, 4.4), C(150, 190, 240), M.Neon)
	disc("Mug", 0.4, 0.45, -12.3, 3.42, 6.8, C(200, 80, 70))
	box("Books", V(1.0, 0.3, 1.3), at(-13.2, 3.38, 3.05), C(60, 90, 150))
	box("Books", V(0.9, 0.25, 1.2), at(-13.2, 3.65, 3.1), C(180, 70, 60))
	disc("LampBase", 0.15, 0.7, -13.3, 3.3, 7.2, DARK, M.Metal)
	box("LampArm", V(0.12, 1.5, 0.12), at(-13.3, 4.0, 7.2), DARK, M.Metal)
	box("LampShade", V(0.9, 0.5, 0.9), at(-13.1, 4.75, 7.2), DARK, M.Metal)
	box("LampBulb", V(0.5, 0.1, 0.5), at(-13.1, 4.48, 7.2), C(255, 226, 170), M.Neon)
	local seat = Instance.new("Seat")
	seat.Name = "DeskChair"
	seat.Anchored = true
	seat.Size = V(1.8, 0.3, 1.8)
	seat.CFrame = at(-10.4, 2.0, 5.0, 90)
	seat.Color = C(60, 70, 90)
	seat.Material = M.Fabric
	seat.TopSurface = Enum.SurfaceType.Smooth
	seat.BottomSurface = Enum.SurfaceType.Smooth
	seat.Parent = model
	box("ChairBack", V(0.25, 1.8, 1.7), at(-9.55, 3.1, 5.0), C(60, 70, 90), M.Fabric)
	box("ChairPost", V(0.25, 1.6, 0.25), at(-10.4, 1.05, 5.0), DARK, M.Metal)
	disc("ChairBase", 0.15, 1.6, -10.4, 0.25, 5.0, DARK, M.Metal)
	box("Shelf", V(1.2, 0.15, 5.0), at(-13.4, 7.6, 5.0), WOOD, M.Wood)
	box("ShelfBracket", V(0.9, 0.5, 0.12), at(-13.5, 7.3, 3.0), DARK, M.Metal)
	box("ShelfBracket", V(0.9, 0.5, 0.12), at(-13.5, 7.3, 7.0), DARK, M.Metal)
	for i, b in ipairs({ { 1.0, 3.0, C(70, 120, 90) }, { 1.2, 3.4, C(200, 160, 70) }, { 0.9, 3.8, C(90, 80, 140) } }) do
		box("ShelfBook" .. i, V(0.9, b[1], 0.35), at(-13.4, 7.675 + b[1] / 2, b[2]), b[3])
	end
	box("ShelfPot", V(0.6, 0.5, 0.6), at(-13.4, 7.93, 6.6), C(230, 230, 224))
	box("ShelfPlant", V(0.9, 0.9, 0.9), at(-13.4, 8.45, 6.6), C(80, 150, 90), M.Grass, { Shape = Enum.PartType.Ball })
	box("CorkFrame", V(0.12, 2.4, 3.6), at(-13.94, 5.3, 5.0), WOOD, M.Wood)
	box("Cork", V(0.06, 2.1, 3.3), at(-13.86, 5.3, 5.0), C(190, 150, 104), M.Fabric)
	for _, n in ipairs({ { 5.7, 4.0, C(250, 230, 120) }, { 5.0, 5.2, C(240, 160, 180) }, { 5.65, 6.1, C(150, 200, 240) } }) do
		box("Note", V(0.03, 0.6, 0.6), at(-13.82, n[1], n[2]), n[3])
	end
	box("Photo", V(0.03, 0.7, 0.9), at(-13.82, 4.75, 6.2), WHITE)

	-- Wardrobe (front left corner) ---------------------------------------------
	local wardrobe = box("Wardrobe", V(2.2, 7.6, 2.6), at(-12.85, 3.8, 9.65), WOOD, M.Wood)
	texture(wardrobe, N.Right, "mall_wood", 4)
	box("WardrobeDoor", V(0.08, 7.0, 2.3), at(-11.72, 3.8, 9.65), C(196, 160, 120), M.Wood)
	box("WardrobeHandle", V(0.12, 0.9, 0.15), at(-11.62, 4.0, 8.8), METAL, M.Metal)
	box("WardrobeTop", V(2.3, 0.25, 2.7), at(-12.85, 7.72, 9.65), WOOD, M.Wood)
	box("StorageBox", V(1.6, 0.9, 1.8), at(-12.9, 8.3, 9.6), C(196, 166, 124))

	-- Rug -----------------------------------------------------------------------
	local rug = box("Rug", V(8, 0.06, 5.6), at(-1, 0.03, 0), C(150, 74, 70), M.Fabric)
	texture(rug, N.Top, "mall_carpet", 4)
	box("RugCentre", V(6.8, 0.07, 4.4), at(-1, 0.035, 0), C(214, 190, 160), M.Fabric)

	-- Kitchenette: cabinets, worktop, sink, hotplate, backsplash, fridge -------
	box("Counter", V(2.5, 3.3, 7.8), at(12.7, 1.65, 3.0), C(236, 236, 232))
	for _, z in ipairs({ 1.05, 4.95 }) do
		box("CabinetFront", V(0.06, 2.7, 3.7), at(11.42, 1.75, z), C(222, 224, 226))
		box("CabinetHandle", V(0.12, 0.15, 1.0), at(11.35, 2.8, z), METAL, M.Metal)
	end
	box("Worktop", V(2.7, 0.25, 8.0), at(12.6, 3.42, 3.0), C(70, 70, 76), M.Granite)
	box("Sink", V(1.7, 0.1, 2.0), at(12.6, 3.56, 1.3), C(190, 192, 196), M.Metal)
	box("Tap", V(0.2, 1.0, 0.2), at(13.6, 4.05, 1.3), METAL, M.Metal)
	box("Spout", V(0.9, 0.15, 0.15), at(13.2, 4.5, 1.3), METAL, M.Metal)
	box("Hotplate", V(1.6, 0.2, 2.6), at(12.6, 3.65, 5.4), DARK)
	disc("Burner", 0.05, 0.9, 12.6, 3.77, 4.8, C(36, 36, 38))
	disc("Burner", 0.05, 0.9, 12.6, 3.77, 6.0, C(36, 36, 38))
	box("Kettle", V(0.7, 0.9, 0.7), at(12.9, 3.99, 3.3), C(230, 230, 226), M.Metal)
	local splash = box("Backsplash", V(0.1, 3.0, 7.9), at(13.95, 5.05, 3.0), C(240, 240, 236), M.Glass)
	texture(splash, N.Left, "mall_subway_tile", 3)
	box("UpperCabinet", V(1.5, 2.6, 7.8), at(13.25, 8.6, 3.0), C(236, 236, 232))
	for _, z in ipairs({ 1.05, 4.95 }) do
		box("UpperFront", V(0.06, 2.4, 3.7), at(12.47, 8.6, z), C(222, 224, 226))
		box("UpperHandle", V(0.12, 0.15, 1.0), at(12.41, 7.6, z), METAL, M.Metal)
	end
	parts.strip = box("CabinetLight", V(0.3, 0.06, 7.4), at(13.1, 7.27, 3.0), C(255, 230, 190), M.Neon)
	local fridge = box("Fridge", V(2.5, 6.4, 3.0), at(12.7, 3.2, 9.0), C(222, 226, 230), M.Metal)
	texture(fridge, N.Left, "mall_brushed_metal", 3)
	box("FridgeSplit", V(0.04, 0.05, 2.9), at(11.44, 4.7, 9.0), DARK)
	box("FridgeHandle", V(0.15, 1.2, 0.15), at(11.35, 5.4, 7.8), METAL, M.Metal)
	box("FridgeHandle", V(0.15, 1.2, 0.15), at(11.35, 3.4, 7.8), METAL, M.Metal)

	-- Shower: tray, tiled walls, glass panels, head ----------------------------
	box("ShowerTray", V(5.2, 0.3, 5.1), at(11.35, 0.15, -8.4), C(240, 242, 245), M.Marble)
	disc("Drain", 0.05, 0.5, 11.35, 0.31, -8.4, METAL, M.Metal)
	local tileBack = box("ShowerTiles", V(5.3, 9.5, 0.1), at(11.35, 4.75, -10.95), C(236, 240, 242), M.Glass)
	texture(tileBack, N.Back, "mall_subway_tile", 3)
	local tileSide = box("ShowerTiles", V(0.1, 9.5, 5.2), at(13.95, 4.75, -8.4), C(236, 240, 242), M.Glass)
	texture(tileSide, N.Left, "mall_subway_tile", 3)
	box("ShowerGlass", V(5.2, 8, 0.15), at(11.35, 4.3, -5.85), GLASS, M.Glass, { Transparency = 0.6 })
	box("ShowerGlass2", V(0.15, 8, 5.0), at(8.75, 4.3, -8.4), GLASS, M.Glass, { Transparency = 0.6 })
	box("ShowerRail", V(5.2, 0.15, 0.2), at(11.35, 8.35, -5.85), METAL, M.Metal)
	box("ShowerRail", V(0.2, 0.15, 5.0), at(8.75, 8.35, -8.4), METAL, M.Metal)
	parts.shower = box("ShowerHead", V(1.3, 0.25, 1.3), at(12.6, 9.0, -9.8), METAL, M.Metal)
	box("ShowerArm", V(0.15, 0.15, 1.1), at(12.6, 9.2, -10.4), METAL, M.Metal)
	knob("ShowerValve", 0.15, 0.6, 12.6, 4.6, -10.85, METAL)
	box("ShowerShelf", V(0.6, 0.12, 1.6), at(13.6, 4.0, -9.5), WHITE)
	box("Bottle", V(0.3, 0.8, 0.3), at(13.6, 4.46, -10.0), C(70, 170, 170))
	box("Bottle", V(0.3, 0.7, 0.3), at(13.6, 4.41, -9.4), C(240, 150, 70))
	box("Towel", V(0.1, 2.6, 1.6), at(8.62, 7.0, -7.2), C(232, 206, 176), M.Fabric)
	box("BathMat", V(3.2, 0.06, 1.8), at(11.3, 0.03, -4.8), C(210, 226, 232), M.Fabric)

	-- Small pieces don't cast shadows (cheaper, and they look cleaner).
	for _, p in ipairs(model:GetDescendants()) do
		if p:IsA("BasePart") and p.Size.Magnitude < 6 then
			p.CastShadow = false
		end
	end
	parts.posterFolder = nil
	parts.fairy = nil
	return model, parts, at(0, 3, 7, 0)
end

-- Walls and floor (Catalog/Homes Walls, Floors).
function HomeRoom.paint(parts, wall, floor)
	for _, p in ipairs(parts.walls) do
		p.Color = wall.colour
	end
	local f = parts.floor
	f.Color = floor.colour
	f.Material = floor.material
	local old = f:FindFirstChild("Tex")
	if old and old:GetAttribute("Asset") ~= floor.texture then
		old:Destroy()
		old = nil
	end
	if not old and floor.texture then
		local t = texture(f, N.Top, floor.texture, floor.texture == "mall_floor_tile" and 6 or 8)
		if t then
			t:SetAttribute("Asset", floor.texture)
		end
	end
	local t = f:FindFirstChild("Tex")
	if t then
		t.Color3 = floor.colour
	end
end

---------------------------------------------------------------------------
-- Decor: bedding, lights, accent, posters
---------------------------------------------------------------------------
-- Poster spots (Homes.PosterSlots, same order): centre, size (across, up),
-- and which way the face looks (into the room).
local SLOTS = {
	{ at = V(-13.95, 7.2, -6.4), size = V(0.1, 4.2, 3.2), face = N.Right }, -- left wall, over the bed
	{ at = V(-7.2, 7.4, 10.95), size = V(3.2, 4.2, 0.1), face = N.Front }, -- front wall, left of the door
	{ at = V(13.95, 7.0, -3.35), size = V(0.1, 3.6, 2.8), face = N.Left }, -- right wall, by the kitchen
}

local function buildPoster(parent, origin, slot, def)
	local p = Instance.new("Part")
	p.Name = "Poster_" .. def.id
	p.Anchored = true
	p.CanCollide = false
	p.CastShadow = false
	p.Size = slot.size
	p.CFrame = origin * CFrame.new(slot.at)
	p.Color = def.colour
	p.Material = M.SmoothPlastic
	p.Parent = parent
	local g = surface(p, slot.face, 50)
	local bg = frame(g, def.colour, UDim2.fromScale(0, 0), UDim2.fromScale(1, 1))
	local pad = frame(bg, def.ink, UDim2.fromScale(0.06, 0.05), UDim2.fromScale(0.88, 0.9), { BackgroundTransparency = 1 })
	local stroke = Instance.new("UIStroke")
	stroke.Color = def.ink
	stroke.Thickness = 3
	stroke.Parent = pad
	frame(bg, def.band, UDim2.fromScale(0, 0.56), UDim2.fromScale(1, 0.12))
	frame(bg, def.band, UDim2.fromScale(0.62, 0.16), UDim2.fromScale(0.22, 0.22), { BackgroundTransparency = 0.15 })
	label(bg, { Position = UDim2.fromScale(0.1, 0.14), Size = UDim2.fromScale(0.8, 0.36), Text = def.title, TextColor3 = def.ink, TextXAlignment = Enum.TextXAlignment.Left, TextWrapped = true })
	label(bg, { Position = UDim2.fromScale(0.1, 0.74), Size = UDim2.fromScale(0.8, 0.1), Text = def.sub, TextColor3 = def.ink, Font = Enum.Font.GothamMedium })
	return p
end

-- A strand of small lit beads hanging along the back and side walls.
local BEAD_COLOURS = { C(255, 226, 170), C(255, 170, 200), C(255, 236, 140), C(190, 220, 255) }
local function buildFairy(parent, origin)
	local strand = Instance.new("Model")
	strand.Name = "FairyLights"
	local n = 0
	local lights = {}
	local function run(a, b, count, lightAt)
		for i = 0, count - 1 do
			local t = (i + 0.5) / count
			local pos = a:Lerp(b, t) - V(0, 0.45 * math.sin(math.pi * t), 0)
			n += 1
			local bead = Instance.new("Part")
			bead.Name = "Bead"
			bead.Shape = Enum.PartType.Ball
			bead.Anchored = true
			bead.CanCollide = false
			bead.CanQuery = false
			bead.CastShadow = false
			bead.Size = V(0.35, 0.35, 0.35)
			bead.CFrame = origin * CFrame.new(pos)
			bead.Color = BEAD_COLOURS[n % #BEAD_COLOURS + 1]
			bead.Material = M.Neon
			bead.Parent = strand
			if i == lightAt then
				table.insert(lights, bead)
			end
		end
	end
	run(V(-13.4, 11.1, -10.6), V(13.4, 11.1, -10.6), 12, 6) -- back wall
	run(V(-13.6, 11.1, -10.2), V(-13.6, 11.1, 10.2), 9, -1) -- left wall
	run(V(13.6, 11.1, -10.2), V(13.6, 11.1, 10.2), 9, 4) -- right wall
	strand.Parent = parent
	return strand, lights
end

-- decor = { bedding, lights, accent = Catalog/Homes defs, posters = { def or false, ... } }
function HomeRoom.decorate(model, parts, decor)
	-- Bedding: the duvet in the colour, the fold a little lighter, the cushion darker.
	local b = decor.bedding.colour
	for _, p in ipairs(parts.bedding.main) do
		recolour(p, b)
	end
	recolour(parts.bedding.cuff, b:Lerp(WHITE, 0.3))
	recolour(parts.bedding.cushion, b:Lerp(C(0, 0, 0), 0.25))

	-- Accent: trim, frames, headboard.
	for _, p in ipairs(parts.trim) do
		recolour(p, decor.accent.colour)
	end

	-- Lights.
	local preset = decor.lights
	local l = preset.light
	if preset.fairy then
		parts.light.Enabled = false
		parts.diffuser.Color = C(214, 214, 210)
		parts.diffuser.Material = M.SmoothPlastic
		parts.strip.Color = C(255, 196, 150)
		if not parts.fairy then
			local strand, beads = buildFairy(model, parts.origin)
			for _, bead in ipairs(beads) do
				local pl = Instance.new("PointLight")
				pl.Color = l.colour
				pl.Brightness = l.brightness
				pl.Range = l.range
				pl.Shadows = false
				pl.Parent = bead
			end
			parts.fairy = strand
		end
	else
		if parts.fairy then
			parts.fairy:Destroy()
			parts.fairy = nil
		end
		parts.light.Enabled = true
		parts.light.Color = l.colour
		parts.light.Brightness = l.brightness
		parts.light.Range = l.range
		parts.diffuser.Material = M.Neon
		parts.diffuser.Color = preset.colour:Lerp(WHITE, 0.5)
		parts.strip.Color = preset.colour:Lerp(WHITE, 0.4)
	end

	-- Posters (rebuilt: at most 3 parts).
	if parts.posterFolder then
		parts.posterFolder:Destroy()
		parts.posterFolder = nil
	end
	local folder = nil
	for i, slot in ipairs(SLOTS) do
		local def = decor.posters[i]
		if def then
			if not folder then
				folder = Instance.new("Folder")
				folder.Name = "Posters"
			end
			buildPoster(folder, parts.origin, slot, def)
		end
	end
	if folder then
		folder.Parent = model
		parts.posterFolder = folder
	end
end

HomeRoom.SLOTS = SLOTS -- one per Catalog/Homes.PosterSlots

return HomeRoom
