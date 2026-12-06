-- Real buildings for downtown blocks (docs/TORONTO_BLOCKS.md).
--
-- Each area's data (RealBlocks/Data/<Area>.lua) is generated offline by
-- tools/geo/toronto_blocks.py from OpenStreetMap buildings (ODbL 1.0): the real
-- buildings of every block, fitted to the in-game block they stand in, with real
-- heights through one height curve for the whole map. This module turns that
-- data into parts. It runs from Districts/Toronto's build, before the random
-- frontage buildings, so those skip the lots taken here:
--
--   RealBlocks.build(folder, rng) -> buildings, parts
--   RealBlocks.contains(x, z)     -> true inside a real-data block
--
-- Rules:
--   * An area is skipped (with a warning) if its streets no longer match
--     TorontoLayout and Roads.KINDS: the data would stand in the road.
--   * Lots already taken before this runs (subway entrances from World/Transit)
--     win: a box over one is cut back to the larger free side, or dropped.
--   * Whatever stays open inside a block becomes paved plaza (PARK), not random
--     filler: the real Financial District has its plazas and courtyards.
--   * Every building is its own Model (streaming swaps in low detail far away).
--   * Nothing in game shows a real building's name; `ref` is for reference only.
local World = script.Parent
local Util = require(World.Util)
local Roads = require(World.Roads)
local Stores = require(World.Stores)
local TorontoLayout = require(World.TorontoLayout)
local Buildings = require(World.Buildings)

local RealBlocks = {}

local V3 = Vector3.new
local M = Enum.Material
local C = Color3.fromRGB

local AREAS = {
	require(script.Data.FinancialDistrict),
}

local GROUND_H = 13 -- ground-floor height (shopfronts, lobbies), as Buildings' walk-ups
local RETAIL = { ["Yonge St"] = true, ["King St"] = true, ["Queen St"] = true, ["Bay St"] = true }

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
}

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
-- The in-game centre and lot half-width of a named street, from TorontoLayout.
local function streetInGame(name, axis)
	if axis == "z" then
		for _, s in ipairs(TorontoLayout.EAST_WEST) do
			if s[1] == name then
				local k = Roads.KINDS[s[3]]
				return s[2], k and (k.width / 2 + k.walk)
			end
		end
	else
		for _, s in ipairs(TorontoLayout.NORTH_SOUTH) do
			if s[1] == name then
				local k = Roads.KINDS[s[2]]
				return s[3][1][1], k and (k.width / 2 + k.walk)
			end
		end
	end
	return nil
end

local function matches(area)
	for _, s in ipairs(area.streets) do
		local at, lot = streetInGame(s.name, s.axis)
		if not at or math.abs(at - s.at) > 0.5 or not lot or math.abs(lot - s.lot) > 0.5 then
			warn(string.format("[RealBlocks] %s skipped: %s is at %s (lot %s) in game but %s (lot %s) in the data; rerun tools/geo/toronto_blocks.py",
				area.name, s.name, tostring(at), tostring(lot), tostring(s.at), tostring(s.lot)))
			return false
		end
	end
	return true
end

---------------------------------------------------------------------------
-- Lots
---------------------------------------------------------------------------
local CELL = Util.CELL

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

local function mark(b, value)
	local c = Vector2.new((b[1] + b[3]) / 2, (b[2] + b[4]) / 2)
	Util.rectMark(c, Vector2.new(0, -1), Vector2.new(1, 0), b[3] - b[1], b[4] - b[2], value)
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
		local copper = C(92, 140, 118)
		Util.deco(model, V3(w - 1, 5, d - 1), CFrame.new(cx, top + 2.5, cz), copper, M.CorrodedMetal)
		Util.deco(model, V3(w * 0.6, 5, d * 0.6), CFrame.new(cx, top + 7.5, cz), copper, M.CorrodedMetal)
		Util.deco(model, V3(math.min(6, w * 0.3), 7, math.min(6, d * 0.3)), CFrame.new(cx, top + 13.5, cz), copper, M.CorrodedMetal)
	end
end

-- Street level: shopfronts on the retail streets for low masonry buildings,
-- otherwise a lit lobby across the face.
local function streetLevel(model, b, st, building, block, rng)
	for letter in string.gmatch(b[7] or "", "%a") do
		local out, centre, length = face(b, letter)
		local street = block[string.lower(letter)]
		if length >= 12 then
			local low = building.levels <= 8 and (st == STYLES.brick or st == STYLES.stone or st == STYLES.concrete)
			if low and RETAIL[street] then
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

local function build(model, building, block, rng)
	local st = STYLES[building.style] or STYLES.concrete
	local body = st.body[hash(building.id) % #st.body + 1]
	local top = 0
	for _, b in ipairs(building.boxes) do
		top = math.max(top, b[6])
	end
	for _, b in ipairs(building.boxes) do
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
			streetLevel(model, b, st, building, block, rng)
			table.insert(Buildings.footprints, { cx, cz, w, d, 0 })
		end
	end
end

---------------------------------------------------------------------------
-- Plazas: the cells of a block still open once the buildings are placed.
---------------------------------------------------------------------------
local function pave(folder, block)
	local rows = {}
	eachCell(block.minX, block.maxX, block.minZ, block.maxZ, function(x, z)
		if Util.get(x, z) == Util.FREE then
			Util.set(x, z, Util.PARK)
			rows[z] = rows[z] or {}
			table.insert(rows[z], x)
		end
	end)
	-- Runs along each row, then stack equal runs of consecutive rows.
	local zs = {}
	for z in pairs(rows) do
		table.insert(zs, z)
	end
	table.sort(zs)
	local open = {} -- "x0:x1" -> rect { x0, x1, z0, z1 }
	local rects = {}
	for _, z in ipairs(zs) do
		local xs = rows[z]
		table.sort(xs)
		local runs = {}
		local i = 1
		while i <= #xs do
			local j = i
			while j < #xs and xs[j + 1] - xs[j] < CELL + 0.1 do
				j += 1
			end
			runs[xs[i] .. ":" .. xs[j]] = { xs[i] - CELL / 2, xs[j] + CELL / 2 }
			i = j + 1
		end
		local nextOpen = {}
		for key, run in pairs(runs) do
			local r = open[key]
			if r and math.abs(r[4] - (z - CELL / 2)) < 0.1 then
				r[4] = z + CELL / 2
			else
				r = { run[1], run[2], z - CELL / 2, z + CELL / 2 }
				table.insert(rects, r)
			end
			nextOpen[key] = r
		end
		open = nextOpen
	end
	local stone = C(176, 172, 164)
	for _, r in ipairs(rects) do
		local x0, x1 = math.max(r[1], block.minX), math.min(r[2], block.maxX)
		local z0, z1 = math.max(r[3], block.minZ), math.min(r[4], block.maxZ)
		if x1 - x0 > 0.5 and z1 - z0 > 0.5 then
			Util.solid(folder, V3(x1 - x0, Util.WALK_TOP, z1 - z0), CFrame.new((x0 + x1) / 2, Util.WALK_TOP / 2, (z0 + z1) / 2), stone, M.Pavement)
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
				local building = plan.building
				local model = Util.buildingModel(areaFolder, "Real")
				model:SetAttribute("RealId", building.id)
				build(model, { id = building.id, style = building.style, levels = building.levels, boxes = plan.boxes }, area.blocks[building.block], rng)
				count += 1
			end
			local plaza = Instance.new("Folder")
			plaza.Name = "Plazas"
			plaza.Parent = areaFolder
			for _, block in ipairs(area.blocks) do
				pave(plaza, block)
			end
		end
	end
	local parts = Util.totalParts() - before
	print(string.format("[RealBlocks] %d real buildings, %d parts", count, parts))
	return count, parts
end

return RealBlocks
