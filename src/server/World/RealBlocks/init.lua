-- Real buildings for downtown blocks (docs/TORONTO_BLOCKS.md).
--
-- Each area's data (RealBlocks/Data/<Area>.lua) is generated offline by
-- tools/geo/toronto_blocks.py from OpenStreetMap buildings (ODbL 1.0): the real
-- buildings of every block at their real footprints (true scale, one map
-- projection: tools/geo/frame.py, docs/TRUE_SCALE.md), with real heights
-- through one height curve for the whole map. This module turns that
-- data into parts. It runs from Districts/Toronto's build, before the random
-- frontage buildings, so those skip the lots taken here:
--
--   RealBlocks.build(folder, rng) -> buildings, parts
--   RealBlocks.contains(x, z)     -> true inside a real-data block
--
-- Rules:
--   * An area is skipped (with a warning) if its data was made in another
--     projection than the map's (TorontoLayout.FRAME): it would stand in the road.
--   * Lots already taken before this runs (subway entrances from World/Transit)
--     win: a box over one is cut back to the larger free side, or dropped.
--   * Whatever stays open inside a block becomes paved plaza (PARK), not random
--     filler: the real Financial District has its plazas and courtyards. Open
--     cells inside an area's real parks become lawns with a few trees.
--   * Boxes marked "^" are pointed roofs (spires), drawn tapering.
--   * Every building is its own Model (streaming swaps in low detail far away).
--   * Nothing in game shows a real building's name; `ref` is for reference only.
local World = script.Parent
local Util = require(World.Util)
local Roads = require(World.Roads)
local Stores = require(World.Stores)
local TorontoLayout = require(World.TorontoLayout)
local Buildings = require(World.Buildings)
local Props = require(World.Props)

local RealBlocks = {}

local V3 = Vector3.new
local M = Enum.Material
local C = Color3.fromRGB

local AREAS = {
	require(script.Data.FinancialDistrict),
	require(script.Data.StLawrence),
	require(script.Data.Yonge),
}

local GROUND_H = 13 -- ground-floor height (shopfronts, lobbies), as Buildings' walk-ups
-- Streets where low masonry buildings get shopfronts (an area's data may list its own).
local RETAIL = { ["Yonge St"] = true, ["King St"] = true, ["Queen St"] = true, ["Bay St"] = true }
local COPPER = C(92, 140, 118)

---------------------------------------------------------------------------
-- Architecture (docs/TORONTO_BLOCKS.md, "Looks"). Each style is a facade type:
--   punched  masonry walls with windows set in rows (brick and stone, painted
--            brick, the heritage blocks): a window per bay on the open sides,
--            or, on a big face, a dark band per storey behind wall piers.
--   bands    a band per storey wrapped round the box: spandrels on curtain
--            walls, ribbon windows on precast concrete.
--   balcony  condo glass with the white slab edge of every floor standing out.
--   strips   vertical dark glass between piers (the marble tower, TMU's brutalism).
-- body: wall colours (a building's own OSM building:colour wins), picked per
-- building by its id; trim: sills and cornices; glass: window colour.
---------------------------------------------------------------------------
local GLASS_DARK = C(44, 52, 60)
local STYLES = {
	glass = { -- office curtain wall
		facade = "bands", body = { C(72, 92, 106), C(54, 64, 72), C(88, 108, 118), C(44, 52, 60), C(104, 124, 134) }, material = M.Glass, reflect = 0.35,
		band = C(58, 62, 68), bandMaterial = M.Metal, ratio = 0.1, cap = 24, roof = "plant",
	},
	condo = { -- point tower: glass with the floor slabs and balconies showing white
		facade = "balcony", body = { C(118, 148, 158), C(96, 126, 138), C(136, 156, 162), C(84, 108, 118), C(70, 86, 96) }, material = M.Glass, reflect = 0.3,
		band = C(232, 232, 228), bandMaterial = M.Concrete, cap = 40, roof = "plant",
	},
	mies = { -- black steel, bronze glass
		facade = "bands", body = { C(58, 50, 42) }, material = M.Glass, reflect = 0.22,
		band = C(22, 22, 24), bandMaterial = M.Metal, ratio = 0.22, cap = 24, roof = "flat", base = C(22, 22, 24),
	},
	ribbed = { -- white marble piers with dark glass strips
		facade = "strips", body = { C(232, 230, 224) }, material = M.Marble, strips = C(40, 46, 54), roof = "flat",
	},
	gold = {
		facade = "bands", body = { C(198, 160, 70) }, material = M.Glass, reflect = 0.55,
		band = C(150, 118, 50), bandMaterial = M.Metal, ratio = 0.1, cap = 16, roof = "flat",
	},
	steel = {
		facade = "bands", body = { C(186, 190, 196) }, material = M.Metal,
		band = C(46, 54, 62), bandMaterial = M.Glass, ratio = 0.5, cap = 16, windows = true, roof = "plant",
	},
	granite = {
		facade = "bands", body = { C(124, 46, 42) }, material = M.Granite,
		band = C(40, 40, 46), bandMaterial = M.Glass, ratio = 0.5, cap = 16, windows = true, roof = "plant",
	},
	concrete = { -- post-war precast: ribbon windows
		facade = "bands", body = { C(176, 172, 164), C(156, 154, 148), C(190, 186, 176), C(140, 138, 132) }, material = M.Concrete,
		band = C(52, 58, 66), bandMaterial = M.Glass, ratio = 0.42, cap = 30, windows = true, roof = "plant", texture = "concrete_stained",
	},
	deco = {
		facade = "punched", body = { C(198, 186, 160) }, material = M.Limestone, trim = C(170, 160, 138), cornice = true, texture = "limestone",
	},
	chateau = {
		facade = "punched", body = { C(184, 166, 136) }, material = M.Limestone, trim = C(150, 134, 108), cornice = true, roof = "copper", texture = "limestone",
	},
	stone = { -- heritage limestone and sandstone
		facade = "punched", body = { C(200, 188, 162), C(178, 168, 150), C(162, 150, 134), C(208, 196, 174), C(186, 160, 128) }, material = M.Limestone,
		trim = C(222, 214, 196), cornice = true, texture = "limestone",
	},
	brick = { -- Victorian and Edwardian main-street brick: red, brown and Toronto's buff
		facade = "punched", body = { C(146, 70, 52), C(128, 60, 46), C(160, 92, 66), C(110, 62, 48), C(196, 170, 122), C(150, 98, 72), C(136, 76, 60) }, material = M.Brick,
		trim = C(222, 214, 196), cornice = true, texture = "brick_red",
	},
	painted = { -- painted and rendered fronts
		facade = "punched", body = { C(232, 228, 218), C(214, 204, 182), C(62, 62, 64), C(150, 150, 146), C(196, 176, 140), C(118, 136, 146), C(170, 70, 56) }, material = M.SmoothPlastic,
		trim = C(240, 238, 232), cornice = true,
	},
	victorian = { -- 1890s red brick with a copper roof (the flatiron)
		facade = "punched", body = { C(146, 66, 48) }, material = M.Brick, trim = C(214, 200, 170), cornice = true, roof = "copper", texture = "brick_red",
	},
	buff = { -- 1960s buff brick with stone trim (TMU's Kerr Hall and its neighbours)
		facade = "punched", body = { C(204, 182, 138), C(194, 172, 130) }, material = M.Brick, trim = C(220, 214, 200), cornice = true, texture = "limestone",
	},
	brutalist = { -- board-formed and precast concrete, deep vertical slots (TMU's Library, Podium, Jorgenson)
		facade = "strips", body = { C(172, 168, 158), C(160, 156, 146) }, material = M.Concrete, strips = C(44, 48, 54), roof = "plant", texture = "concrete_stained",
	},
	gothic = { -- buff brick church, few tall windows, green copper roof and spire
		facade = "punched", body = { C(206, 188, 146) }, material = M.Brick, trim = C(180, 164, 128), tall = true, roof = "copper", spire = COPPER,
	},
}
STYLES.chateau.spire = COPPER
STYLES.victorian.spire = COPPER
-- Low masonry on a retail street gets shopfronts.
local SHOPS = { punched = true }

-- A stable number from a building id, so colours don't change between servers.
local function hash(s)
	local h = 0
	for i = 1, #s do
		h = (h * 31 + string.byte(s, i)) % 1000003
	end
	return h
end

---------------------------------------------------------------------------
-- Checks
---------------------------------------------------------------------------
-- The data is in the one map projection (tools/geo/frame.py) or it is stale.
local function matches(area)
	if area.frame ~= TorontoLayout.FRAME then
		warn(string.format("[RealBlocks] %s skipped: its data is in frame %s, the map is %s; rerun tools/geo/toronto_blocks.py",
			area.name, tostring(area.frame), tostring(TorontoLayout.FRAME)))
		return false
	end
	return true
end

---------------------------------------------------------------------------
-- Lots
---------------------------------------------------------------------------
local CELL = Util.CELL

-- Gives up the frame when this thread has run for a while: the loops below make
-- few parts (Util.tick yields every 600), and the Yonge area's big blocks would
-- otherwise trip the script timeout.
local lastYield = os.clock()
local function breathe()
	if os.clock() - lastYield > 0.1 then
		task.wait()
		lastYield = os.clock()
	end
end

-- Cell centres inside [x0, x1] x [z0, z1] (the grid is aligned to multiples of CELL).
local function eachCell(x0, x1, z0, z1, fn)
	local cx = math.floor(x0 / CELL) * CELL + CELL / 2
	while cx < x1 do
		if cx > x0 then
			local cz = math.floor(z0 / CELL) * CELL + CELL / 2
			while cz < z1 do
				if cz > z0 then
					fn(cx, cz)
				end
				cz += CELL
			end
		end
		cx += CELL
	end
end

-- Cuts a ground box back from lots someone else already took. Returns the box
-- (possibly smaller) or nil.
local function clear(b)
	local bx0, bz0, bx1, bz1 = math.huge, math.huge, -math.huge, -math.huge
	eachCell(b[1], b[3], b[2], b[4], function(x, z)
		if Util.get(x, z) ~= Util.FREE then
			bx0, bz0 = math.min(bx0, x - CELL / 2), math.min(bz0, z - CELL / 2)
			bx1, bz1 = math.max(bx1, x + CELL / 2), math.max(bz1, z + CELL / 2)
		end
	end)
	if bx0 == math.huge then
		return b
	end
	local options = {
		{ b[1], b[2], math.min(b[3], bx0), b[4] },
		{ math.max(b[1], bx1), b[2], b[3], b[4] },
		{ b[1], b[2], b[3], math.min(b[4], bz0) },
		{ b[1], math.max(b[2], bz1), b[3], b[4] },
	}
	local best, bestArea = nil, 0
	for _, o in ipairs(options) do
		local w, d = o[3] - o[1], o[4] - o[2]
		if w >= 4 and d >= 4 and w * d > bestArea then
			best, bestArea = o, w * d
		end
	end
	if not best or bestArea < 0.35 * (b[3] - b[1]) * (b[4] - b[2]) then
		return nil
	end
	return { best[1], best[2], best[3], best[4], b[5], b[6], b[7] }
end

-- Marks the cells whose centres lie inside the box: the same test clear() uses,
-- so a box doesn't spill into its neighbour's cells or onto the sidewalk.
local function mark(b, value)
	eachCell(b[1], b[3], b[2], b[4], function(x, z)
		Util.set(x, z, value)
	end)
end

---------------------------------------------------------------------------
-- Building pieces
---------------------------------------------------------------------------
-- Outward unit vector and the face's centre and length for a face letter.
local function face(b, letter)
	local cx, cz = (b[1] + b[3]) / 2, (b[2] + b[4]) / 2
	if letter == "N" then
		return Vector2.new(0, -1), Vector2.new(cx, b[2]), b[3] - b[1]
	elseif letter == "S" then
		return Vector2.new(0, 1), Vector2.new(cx, b[4]), b[3] - b[1]
	elseif letter == "W" then
		return Vector2.new(-1, 0), Vector2.new(b[1], cz), b[4] - b[2]
	end
	return Vector2.new(1, 0), Vector2.new(b[3], cz), b[4] - b[2]
end

local FACE_IDS = { Enum.NormalId.Front, Enum.NormalId.Back, Enum.NormalId.Left, Enum.NormalId.Right }

-- Storeys in one box: the building's storeys times the box's share of its height.
local function storeysIn(b, building, top)
	return math.max(1, math.floor(building.levels * (b[6] - b[5]) / math.max(top, 1) + 0.5))
end

-- Bands wrapped round the box, one per storey (at most `cap`). Balconies stand
-- out 1.5 studs as thin white slabs; spandrels and ribbon windows sit flush.
local function bands(model, b, st, n)
	local w, d = b[3] - b[1], b[4] - b[2]
	if w < 4 or d < 4 then
		return
	end
	local from = b[5] < 1 and GROUND_H or b[5]
	local span = b[6] - from - 1.5
	if span < 4 then
		return
	end
	local count = math.min(n, st.cap or 12)
	local step = span / count
	local balcony = st.facade == "balcony"
	local h = balcony and 0.9 or math.max(0.5, step * (st.ratio or 0.45))
	local grow = balcony and 3 or 0.3
	local cx, cz = (b[1] + b[3]) / 2, (b[2] + b[4]) / 2
	for i = 0, count - 1 do
		local y = balcony and from + step * (i + 1) - h / 2 or from + step * (i + 0.55)
		local band = Util.deco(model, V3(w + grow, h, d + grow), CFrame.new(cx, y, cz), st.band, st.bandMaterial)
		band.CastShadow = false
		if st.windows then
			band.Reflectance = 0.18
			Util.nightWindow(band, 0.35)
		end
	end
end

-- The open sides of a box: from the data (faces in upper and lower case) where the
-- area has them, else every side not against another box of the same building
-- (the campuses' many-rectangle footprints).
local function openSides(b, boxes, exposure)
	if exposure then
		return b[7] or ""
	end
	local out = ""
	local y = (b[5] + b[6]) / 2
	local cx, cz = (b[1] + b[3]) / 2, (b[2] + b[4]) / 2
	for _, s in ipairs({ { "N", cx, b[2] - 1 }, { "S", cx, b[4] + 1 }, { "W", b[1] - 1, cz }, { "E", b[3] + 1, cz } }) do
		local shut = false
		for _, o in ipairs(boxes) do
			if o ~= b and o[7] ~= "^" and s[2] > o[1] and s[2] < o[3] and s[3] > o[2] and s[3] < o[4] and y >= o[5] and y <= o[6] then
				shut = true
				break
			end
		end
		if not shut then
			out ..= string.lower(s[1])
		end
	end
	return out
end

-- Punched windows on the open sides: rows of single windows (a part each), or
-- on a face that would take more than MAX_WINDOWS, a dark band per storey with
-- wall piers in front (rows + bays + 1 parts), which reads the same from the street.
local MAX_WINDOWS = 36
local function punched(model, b, st, n, body, sides)
	local from = b[5] < 1 and GROUND_H or b[5]
	local rows = b[5] < 1 and math.max(1, n - 1) or n
	local span = b[6] - from - 2
	if span < 5 or sides == "" then
		return
	end
	rows = math.min(rows, 40)
	local sh = span / rows
	local wh = math.clamp(sh * (st.tall and 0.75 or 0.52), 3, st.tall and 30 or 9)
	local ww = math.clamp(sh * 0.36, 2.6, 5)
	local bay = ww * (st.tall and 3.2 or 2.2)
	local glass = st.glass or GLASS_DARK
	for letter in string.gmatch(sides, "%a") do
		local out, centre, length = face(b, string.upper(letter))
		if length >= 8 then
			local bays = math.max(1, math.floor((length - 3) / bay))
			local along = Vector2.new(-out.Y, out.X)
			local alongX = math.abs(out.X) < 0.5
			local function sized(l, h, t)
				return alongX and V3(l, h, t) or V3(t, h, l)
			end
			if bays * rows <= MAX_WINDOWS then
				for r = 0, rows - 1 do
					local y = from + sh * r + sh * 0.44
					for k = 0, bays - 1 do
						local p = centre + along * (-length / 2 + length * (k + 0.5) / bays) + out * 0.1
						local win = Util.deco(model, sized(ww, wh, 0.3), CFrame.new(p.X, y, p.Y), glass, M.Glass)
						win.Reflectance = 0.2
						win.CastShadow = false
						Util.nightWindow(win, 0.35)
					end
				end
			else
				local y0 = from + sh * 0.44 - wh / 2
				local y1 = from + sh * (rows - 1) + sh * 0.44 + wh / 2
				for r = 0, rows - 1 do
					local p = centre + out * 0.1
					local band = Util.deco(model, sized(length - 1, wh, 0.3), CFrame.new(p.X, from + sh * r + sh * 0.44, p.Y), glass, M.Glass)
					band.Reflectance = 0.2
					band.CastShadow = false
					Util.nightWindow(band, 0.35)
				end
				local pierW = length / bays - ww
				for k = 0, bays do
					local p = centre + along * (-length / 2 + length * k / bays) + out * 0.25
					Util.deco(model, sized(pierW, y1 - y0, 0.5), CFrame.new(p.X, (y0 + y1) / 2, p.Y), body, st.material).CastShadow = false
				end
			end
			-- Cornice: a ledge along the top of the face.
			if st.cornice then
				local p = centre + out * 0.6
				Util.deco(model, sized(length + 1.2, 1.2, 1.2), CFrame.new(p.X, b[6] - 0.6, p.Y), st.trim or Util.shade(body, 0.78), M.Concrete)
			end
		end
	end
end

local function strips(model, b, st)
	local from = b[5] < 1 and GROUND_H or b[5]
	local h = b[6] - from - 1
	if h < 4 then
		return
	end
	for _, letter in ipairs({ "N", "S", "W", "E" }) do
		local out, centre, length = face(b, letter)
		local along = Vector2.new(-out.Y, out.X)
		local n = math.clamp(math.floor(length / 5), 1, 12)
		for i = 1, n do
			local t = -length / 2 + length * (i - 0.5) / n
			local p = centre + along * t + out * 0.15
			local size = math.abs(out.X) > 0 and V3(0.3, h, 1.6) or V3(1.6, h, 0.3)
			local strip = Util.deco(model, size, CFrame.new(p.X, from + h / 2, p.Y), st.strips, M.Glass)
			strip.Reflectance = 0.25
			strip.CastShadow = false
			Util.nightWindow(strip, 0.3)
		end
	end
end

local function wedge(model, size, cf, colour, material)
	local p = Instance.new("WedgePart")
	p.Anchored = true
	p.Size = size
	p.CFrame = cf
	p.Color = colour
	p.Material = material
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	p.Parent = model
	Util.tick()
	return p
end

local SHINGLE = C(74, 72, 76)

local function roofOf(model, b, st, building, body)
	local w, d = b[3] - b[1], b[4] - b[2]
	local cx, cz = (b[1] + b[3]) / 2, (b[2] + b[4]) / 2
	local top = b[6]
	local shape = building.roof
	local roofColour = building.roofColour and C(building.roofColour[1], building.roofColour[2], building.roofColour[3]) or SHINGLE
	if shape and math.min(w, d) >= 6 and top < 120 then
		if shape == "dome" then
			local s = math.min(w, d) * 0.9
			Util.deco(model, V3(s, s, s), CFrame.new(cx, top, cz), building.roofColour and roofColour or COPPER, M.CorrodedMetal, Enum.PartType.Ball)
			return
		end
		-- Gable (hips drawn as gables): ridge along the long side, two wedges
		-- whose high backs meet at the ridge.
		local long, short = math.max(w, d), math.min(w, d)
		local rise = math.min(short * 0.36, 16)
		local y = top + rise / 2
		if w >= d then
			wedge(model, V3(long, rise, short / 2), CFrame.new(cx, y, cz - short / 4), roofColour, M.Slate)
			wedge(model, V3(long, rise, short / 2), CFrame.new(cx, y, cz + short / 4) * CFrame.Angles(0, math.pi, 0), roofColour, M.Slate)
		else
			wedge(model, V3(long, rise, short / 2), CFrame.new(cx - short / 4, y, cz) * CFrame.Angles(0, math.pi / 2, 0), roofColour, M.Slate)
			wedge(model, V3(long, rise, short / 2), CFrame.new(cx + short / 4, y, cz) * CFrame.Angles(0, -math.pi / 2, 0), roofColour, M.Slate)
		end
		return
	end
	if st.roof == "plant" and w > 10 and d > 10 then
		Util.deco(model, V3(w * 0.5, 6, d * 0.5), CFrame.new(cx, top + 3, cz), C(120, 120, 118), M.Metal)
	elseif st.roof == "copper" and w > 8 and d > 8 then
		-- Steep copper roof (a stepped hip) and a small lantern.
		local copper = COPPER
		Util.deco(model, V3(w - 1, 5, d - 1), CFrame.new(cx, top + 2.5, cz), copper, M.CorrodedMetal)
		Util.deco(model, V3(w * 0.6, 5, d * 0.6), CFrame.new(cx, top + 7.5, cz), copper, M.CorrodedMetal)
		Util.deco(model, V3(math.min(6, w * 0.3), 7, math.min(6, d * 0.3)), CFrame.new(cx, top + 13.5, cz), copper, M.CorrodedMetal)
	end
end

-- Street level: shopfronts on the retail streets for low masonry buildings,
-- otherwise a lit lobby across the face.
local function streetLevel(model, b, st, building, block, retail, rng)
	for letter in string.gmatch(b[7] or "", "%u") do
		local out, centre, length = face(b, letter)
		local street = block[string.lower(letter)]
		if length >= 12 then
			local low = building.levels <= 8 and (SHOPS[st.facade] or st == STYLES.concrete)
			if low and retail[street] then
				local along = Vector2.new(-out.Y, out.X)
				local n = math.clamp(math.floor(length / 26), 1, 3)
				local seg = length / n
				for i = 1, n do
					local p = centre + along * (-length / 2 + seg * (i - 0.5)) - out
					local pos = V3(p.X, 0, p.Y)
					Stores.facade(model, CFrame.lookAt(pos, pos + V3(out.X, 0, out.Y)), seg - 1, 2, GROUND_H, rng)
				end
			else
				local p = centre + out * 0.2
				local size = math.abs(out.X) > 0 and V3(0.3, GROUND_H - 3, length - 6) or V3(length - 6, GROUND_H - 3, 0.3)
				local lobby = Util.deco(model, size, CFrame.new(p.X, 1 + (GROUND_H - 3) / 2, p.Y), C(214, 190, 150), M.Glass)
				lobby.Transparency = 0.15
				Util.nightWindow(lobby, 1)
				if st.base then
					local q = centre + out * 0.5
					local beam = math.abs(out.X) > 0 and V3(1, 1.2, length) or V3(length, 1.2, 1)
					Util.deco(model, beam, CFrame.new(q.X, GROUND_H - 1, q.Y), st.base, M.Metal)
				end
			end
		end
	end
end

-- A pointed roof ("^" box): three shrinking stages and a needle.
local function spire(model, b, colour)
	local w, d, h = b[3] - b[1], b[4] - b[2], b[6] - b[5]
	local cx, cz = (b[1] + b[3]) / 2, (b[2] + b[4]) / 2
	local y = b[5]
	for _, stage in ipairs({ { 1, 0.3 }, { 0.62, 0.32 }, { 0.32, 0.28 } }) do
		local sh = h * stage[2]
		Util.deco(model, V3(w * stage[1], sh, d * stage[1]), CFrame.new(cx, y + sh / 2, cz), colour, M.CorrodedMetal)
		y += sh
	end
	local n = math.max(0.4, math.min(w, d) * 0.08)
	Util.deco(model, V3(n, h * 0.1, n), CFrame.new(cx, y + h * 0.05, cz), colour, M.Metal)
end

local function build(model, building, block, retail, rng, exposure)
	local st = STYLES[building.style] or STYLES.concrete
	local body = building.colour and C(building.colour[1], building.colour[2], building.colour[3]) or st.body[hash(building.id) % #st.body + 1]
	local top = 0
	for _, b in ipairs(building.boxes) do
		if b[7] ~= "^" then
			top = math.max(top, b[6])
		end
	end
	for _, b in ipairs(building.boxes) do
		if b[7] == "^" then
			spire(model, b, st.spire or Util.shade(body, 0.85))
			continue
		end
		local w, d, h = b[3] - b[1], b[4] - b[2], b[6] - b[5]
		local cx, cz = (b[1] + b[3]) / 2, (b[2] + b[4]) / 2
		local core = Util.solid(model, V3(w, h, d), CFrame.new(cx, b[5] + h / 2, cz), body, st.material)
		if st.reflect then
			core.Reflectance = st.reflect
		end
		-- Brick and stone textures only on a building's own wall colour (a
		-- tagged colour is paint or another brick: the red-brick image would hide it).
		if st.texture and b[6] < 140 and not building.colour then
			for _, id in ipairs(FACE_IDS) do
				Util.texture(core, id, st.texture, 12, 12)
			end
		end
		local n = storeysIn(b, building, top)
		if st.facade == "strips" then
			strips(model, b, st)
		elseif st.facade == "punched" then
			punched(model, b, st, n, body, openSides(b, building.boxes, exposure))
		else
			bands(model, b, st, n)
		end
		-- Roofs on the box that is the building's top (or its low wings).
		if b[6] >= top - 0.5 or not building.roof then
			roofOf(model, b, st, building, body)
		end
		if b[5] < 1 then
			streetLevel(model, b, st, building, block, retail, rng)
			table.insert(Buildings.footprints, { cx, cz, w, d, 0 })
		end
	end
end

---------------------------------------------------------------------------
-- Plazas: the cells of a block still open once the buildings are placed.
---------------------------------------------------------------------------
local function inParks(parks, x, z)
	for _, p in ipairs(parks) do
		if x >= p[1] and x <= p[3] and z >= p[2] and z <= p[4] then
			return true
		end
	end
	return false
end

-- Plazas and lawns: the cells of a block still open once the buildings are
-- placed. Cells inside the area's park rectangles become grass with trees.
-- The open cells are claimed in the grid as before, but the slabs follow the
-- real edges: out to the block line (the back of the sidewalk) and up to the
-- building boxes, so no bare slot is left beside a sidewalk or a building.
-- Cells someone else took (subway entrances) stay clear, whole. ground: the
-- buildings' ground boxes (optional; without them their cells stay clear too).
local function pave(folder, block, parks, ground)
	local boxes = {}
	for _, b in ipairs(ground or {}) do
		if b[1] < block.maxX and b[3] > block.minX and b[2] < block.maxZ and b[4] > block.minZ then
			table.insert(boxes, b)
		end
	end
	local function inBoxes(list, x, z)
		for _, b in ipairs(list) do
			if x > b[1] and x < b[3] and z > b[2] and z < b[4] then
				return true
			end
		end
		return false
	end
	-- Every cell touching the block: open cells inside become PARK; cells taken
	-- by anything but this block's buildings (or, on the block line, by
	-- anything but a sidewalk) are kept clear.
	local foreign = {}
	local foreignCells = {} -- the same cells, by grid key, for an O(1) test
	local function cellKey(x, z)
		return math.floor(x / CELL) .. ":" .. math.floor(z / CELL)
	end
	local cx = math.floor(block.minX / CELL) * CELL + CELL / 2
	while cx - CELL / 2 < block.maxX do
		breathe()
		local cz = math.floor(block.minZ / CELL) * CELL + CELL / 2
		while cz - CELL / 2 < block.maxZ do
			local v = Util.get(cx, cz)
			local inside = cx > block.minX and cx < block.maxX and cz > block.minZ and cz < block.maxZ
			if inside and v == Util.FREE then
				Util.set(cx, cz, Util.PARK)
			elseif not (v == Util.BUILT and inBoxes(boxes, cx, cz)) and (inside or (v ~= Util.WALK and v ~= Util.FREE and v ~= Util.PARK)) then
				table.insert(foreign, { cx - CELL / 2, cz - CELL / 2, cx + CELL / 2, cz + CELL / 2 })
				foreignCells[cellKey(cx, cz)] = true
			end
			cz += CELL
		end
		cx += CELL
	end
	-- Split the block at every box, cell and park edge; each piece that no box
	-- or taken cell covers is plaza or lawn.
	local xs, zs = { block.minX, block.maxX }, { block.minZ, block.maxZ }
	for _, list in ipairs({ boxes, foreign, parks }) do
		for _, r in ipairs(list) do
			for k, v in ipairs({ r[1], r[2], r[3], r[4] }) do
				local into, lo, hi = xs, block.minX, block.maxX
				if k % 2 == 0 then
					into, lo, hi = zs, block.minZ, block.maxZ
				end
				if v > lo and v < hi then
					table.insert(into, v)
				end
			end
		end
	end
	local function sorted(list)
		table.sort(list)
		local out = {}
		for _, v in ipairs(list) do
			if #out == 0 or v - out[#out] > 1e-3 then
				table.insert(out, v)
			end
		end
		return out
	end
	xs, zs = sorted(xs), sorted(zs)
	-- Pieces of one kind: runs along x, stacked where consecutive rows have the
	-- same run.
	local function pieces(isKind)
		local rects, open = {}, {} -- open: "x0:x1" -> rect { x0, z0, x1, z1 }
		for j = 1, #zs - 1 do
			breathe()
			local z0, z1 = zs[j], zs[j + 1]
			local zc = (z0 + z1) / 2
			local runs, start = {}, nil
			for i = 1, #xs do
				local ok = i < #xs and isKind((xs[i] + xs[i + 1]) / 2, zc)
				if ok and not start then
					start = xs[i]
				elseif not ok and start then
					runs[start .. ":" .. xs[i]] = { start, xs[i] }
					start = nil
				end
			end
			local nextOpen = {}
			for key, run in pairs(runs) do
				local r = open[key]
				if r and math.abs(r[4] - z0) < 1e-3 then
					r[4] = z1
				else
					r = { run[1], z0, run[2], z1 }
					table.insert(rects, r)
				end
				nextOpen[key] = r
			end
			open = nextOpen
		end
		return rects
	end
	local function isOpen(x, z)
		return not foreignCells[cellKey(x, z)] and not inBoxes(boxes, x, z)
	end
	local paved = pieces(function(x, z)
		return isOpen(x, z) and not inParks(parks, x, z)
	end)
	local green = pieces(function(x, z)
		return isOpen(x, z) and inParks(parks, x, z)
	end)
	local function slabs(rects, colour, material)
		local out = {}
		for _, r in ipairs(rects) do
			local x0, z0, x1, z1 = r[1], r[2], r[3], r[4]
			if x1 - x0 > 0.05 and z1 - z0 > 0.05 then
				Util.solid(folder, V3(x1 - x0, Util.WALK_TOP, z1 - z0), CFrame.new((x0 + x1) / 2, Util.WALK_TOP / 2, (z0 + z1) / 2), colour, material)
				table.insert(out, r)
			end
		end
		return out
	end
	slabs(paved, C(176, 172, 164), M.Pavement)
	-- Trees on the lawns: about one per 260 square studs, at most 6 a lawn,
	-- from a stream seeded by the lawn's position (the same on every server).
	for _, r in ipairs(slabs(green, C(98, 128, 70), M.Grass)) do
		local w, d = r[3] - r[1], r[4] - r[2]
		if w >= 10 and d >= 10 then
			local trng = Random.new(math.floor(r[1] * 7 + r[2] * 13))
			for _ = 1, math.min(6, math.floor(w * d / 260)) do
				local p = Vector2.new(trng:NextNumber(r[1] + 4, r[3] - 4), trng:NextNumber(r[2] + 4, r[4] - 4))
				Props.tree(folder, p, trng, trng:NextNumber(1, 1.3))
			end
		end
	end
end

---------------------------------------------------------------------------
local active = {}

function RealBlocks.contains(x, z)
	for _, area in ipairs(active) do
		for _, b in ipairs(area.blocks) do
			if x >= b.minX and x <= b.maxX and z >= b.minZ and z <= b.maxZ then
				return true
			end
		end
	end
	return false
end

function RealBlocks.build(folder, rng)
	local before = Util.totalParts()
	local count = 0
	for _, area in ipairs(AREAS) do
		if matches(area) then
			table.insert(active, area)
			local areaFolder = Instance.new("Folder")
			areaFolder.Name = area.name
			areaFolder.Parent = folder
			-- Claim every lot first (so neighbours cut back from subway entrances,
			-- not from each other), then build.
			local plans = {}
			for _, building in ipairs(area.buildings) do
				breathe()
				local boxes, cut = {}, false
				for _, b in ipairs(building.boxes) do
					if b[5] < 1 then
						local kept = clear(b)
						if kept then
							table.insert(boxes, kept)
						end
						cut = cut or kept ~= b
					end
				end
				-- Raised boxes stand on the ground ones: if any of those was cut
				-- back, they would hang in the air, so they go too.
				if not cut then
					for _, b in ipairs(building.boxes) do
						if b[5] >= 1 then
							table.insert(boxes, b)
						end
					end
				end
				if #boxes > 0 then
					for _, b in ipairs(boxes) do
						if b[5] < 1 then
							mark(b, Util.BUILT)
						end
					end
					table.insert(plans, { building = building, boxes = boxes })
				end
			end
			for _, plan in ipairs(plans) do
				breathe()
				local building = plan.building
				local model = Util.buildingModel(areaFolder, "Real")
				model:SetAttribute("RealId", building.id)
				build(model, {
					id = building.id, style = building.style, levels = building.levels, boxes = plan.boxes,
					colour = building.colour, roof = building.roof, roofColour = building.roofColour,
				}, area.blocks[building.block], area.retail or RETAIL, rng, area.exposure)
				count += 1
			end
			local plaza = Instance.new("Folder")
			plaza.Name = "Plazas"
			plaza.Parent = areaFolder
			local ground = {}
			for _, plan in ipairs(plans) do
				for _, b in ipairs(plan.boxes) do
					if b[5] < 1 and b[7] ~= "^" then
						table.insert(ground, b)
					end
				end
			end
			for _, block in ipairs(area.blocks) do
				breathe()
				pave(plaza, block, area.parks or {}, ground)
			end
		end
	end
	local parts = Util.totalParts() - before
	print(string.format("[RealBlocks] %d real buildings, %d parts", count, parts))
	return count, parts
end

-- The same pieces for other real-building builders (World/Campus): boxes are
-- { x0, z0, x1, z1, y0, y1, faces }, buildings { id, style, levels, boxes }.
RealBlocks.clearBox = clear
RealBlocks.markBox = mark
RealBlocks.buildBuilding = build
RealBlocks.pave = pave

return RealBlocks
