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
-- Treatments. body: the box itself; bands: one per storey (or per few storeys on
-- tall boxes, at most `cap`) wrapped round the box: windows on masonry, spandrels
-- on curtain walls. ratio: band height as a share of the storey.
---------------------------------------------------------------------------
local STYLES = {
	glass = {
		body = { C(78, 100, 114), C(92, 108, 116), C(70, 86, 92), C(84, 98, 104) }, material = M.Glass, reflect = 0.35,
		band = C(70, 74, 80), bandMaterial = M.Metal, ratio = 0.12, cap = 14, roof = "plant",
	},
	mies = { -- black steel, bronze glass
		body = { C(58, 50, 42) }, material = M.Glass, reflect = 0.22,
		band = C(22, 22, 24), bandMaterial = M.Metal, ratio = 0.22, cap = 18, roof = "flat", base = C(22, 22, 24),
	},
	ribbed = { -- white marble piers with dark glass strips
		body = { C(232, 230, 224) }, material = M.Marble, strips = C(40, 46, 54), roof = "flat",
	},
	gold = {
		body = { C(198, 160, 70) }, material = M.Glass, reflect = 0.55,
		band = C(150, 118, 50), bandMaterial = M.Metal, ratio = 0.1, cap = 12, roof = "flat",
	},
	steel = {
		body = { C(186, 190, 196) }, material = M.Metal,
		band = C(46, 54, 62), bandMaterial = M.Glass, ratio = 0.5, cap = 16, windows = true, roof = "plant",
	},
	granite = {
		body = { C(124, 46, 42) }, material = M.Granite,
		band = C(40, 40, 46), bandMaterial = M.Glass, ratio = 0.5, cap = 16, windows = true, roof = "plant",
	},
	deco = {
		body = { C(198, 186, 160) }, material = M.Limestone,
		band = C(44, 46, 52), bandMaterial = M.Glass, ratio = 0.45, cap = 14, windows = true, cornice = true, texture = "limestone",
	},
	chateau = {
		body = { C(184, 166, 136) }, material = M.Limestone,
		band = C(44, 46, 52), bandMaterial = M.Glass, ratio = 0.45, cap = 14, windows = true, cornice = true, roof = "copper", texture = "limestone",
	},
	stone = {
		body = { C(196, 184, 160), C(176, 168, 152), C(160, 150, 135), C(205, 195, 175) }, material = M.Limestone,
		band = C(44, 46, 52), bandMaterial = M.Glass, ratio = 0.45, cap = 14, windows = true, cornice = true, texture = "limestone",
	},
	concrete = {
		body = { C(168, 166, 160), C(150, 148, 142), C(186, 182, 172) }, material = M.Concrete,
		band = C(52, 58, 66), bandMaterial = M.Glass, ratio = 0.42, cap = 16, windows = true, roof = "plant",
	},
	brick = {
		body = { C(122, 64, 48), C(140, 78, 58), C(105, 58, 44), C(150, 95, 70) }, material = M.Brick,
		band = C(40, 44, 50), bandMaterial = M.Glass, ratio = 0.45, cap = 10, windows = true, cornice = true, texture = "brick_red",
	},
	victorian = { -- 1890s red brick with a copper roof (the flatiron)
		body = { C(146, 66, 48) }, material = M.Brick,
		band = C(40, 44, 50), bandMaterial = M.Glass, ratio = 0.5, cap = 8, windows = true, cornice = true, roof = "copper", texture = "brick_red",
	},
	buff = { -- 1960s buff brick with stone trim (TMU's Kerr Hall and its neighbours)
		body = { C(204, 182, 138), C(194, 172, 130) }, material = M.Brick,
		band = C(46, 52, 58), bandMaterial = M.Glass, ratio = 0.42, cap = 10, windows = true, cornice = true, texture = "limestone",
	},
	brutalist = { -- board-formed and precast concrete, deep vertical slots (TMU's Library, Podium, Jorgenson)
		body = { C(172, 168, 158), C(160, 156, 146) }, material = M.Concrete, strips = C(44, 48, 54), roof = "plant", texture = "concrete_stained",
	},
	gothic = { -- buff brick church, few tall windows, green copper roof and spire
		body = { C(206, 188, 146) }, material = M.Brick,
		band = C(52, 58, 70), bandMaterial = M.Glass, ratio = 0.3, cap = 3, windows = true, roof = "copper", spire = COPPER,
	},
}
STYLES.chateau.spire = COPPER
STYLES.victorian.spire = COPPER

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

local function bands(model, b, st, n)
	if not st.band then
		return
	end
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
	local h = math.max(0.5, step * (st.ratio or 0.45))
	local cx, cz = (b[1] + b[3]) / 2, (b[2] + b[4]) / 2
	for i = 0, count - 1 do
		local y = from + step * (i + 0.55)
		local band = Util.deco(model, V3(w + 0.3, h, d + 0.3), CFrame.new(cx, y, cz), st.band, st.bandMaterial)
		band.CastShadow = false
		if st.windows then
			band.Reflectance = 0.18
			Util.nightWindow(band, 0.35)
		end
	end
end

-- Vertical dark glass strips between marble piers (the white tower's look).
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

local function roofOf(model, b, st, rng)
	local w, d = b[3] - b[1], b[4] - b[2]
	local cx, cz = (b[1] + b[3]) / 2, (b[2] + b[4]) / 2
	local top = b[6]
	if st.cornice then
		Util.deco(model, V3(w + 1.2, 1.2, d + 1.2), CFrame.new(cx, top + 0.6, cz), Util.shade(st.body[1], 0.78), M.Concrete)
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
	for letter in string.gmatch(b[7] or "", "%a") do
		local out, centre, length = face(b, letter)
		local street = block[string.lower(letter)]
		if length >= 12 then
			local low = building.levels <= 8 and (st == STYLES.brick or st == STYLES.stone or st == STYLES.concrete or st == STYLES.victorian)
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

local function build(model, building, block, retail, rng)
	local st = STYLES[building.style] or STYLES.concrete
	local body = st.body[hash(building.id) % #st.body + 1]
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
		if st.texture and b[6] < 140 then
			for _, id in ipairs(FACE_IDS) do
				Util.texture(core, id, st.texture, 12, 12)
			end
		end
		if st.strips then
			strips(model, b, st)
		else
			bands(model, b, st, storeysIn(b, building, top))
		end
		roofOf(model, b, st, rng)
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
				build(model, { id = building.id, style = building.style, levels = building.levels, boxes = plan.boxes }, area.blocks[building.block], area.retail or RETAIL, rng)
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
