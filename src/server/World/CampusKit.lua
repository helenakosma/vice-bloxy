-- Shared pieces for the true-scale campuses built from OpenStreetMap (World/UofT,
-- World/Campus): holding the campus land while Transit places its entrances,
-- paving the open lots, lawns with trees and footpaths, street-facing sides and
-- the TMU / UofT style name signs.
--
--   local hold = CampusKit.hold(rect, except)  marks the rect's FREE cells BUILT;
--                                              hold() gives them back
--   CampusKit.paving(folder, rect, colour)     slabs over every open cell
--   CampusKit.greens(folder, rng, data, maxTrees)  lawns, turf, trees, paths
--   CampusKit.faces(box)                       "NSWE" sides on a street
--   CampusKit.largest(rects)
--   CampusKit.nameSign(folder, box, text, bg, fg)
local World = script.Parent
local Util = require(World.Util)
local Props = require(World.Props)

local CampusKit = {}

local V3 = Vector3.new
local M = Enum.Material
local C = Color3.fromRGB
local KERB = Util.WALK_TOP
local CELL = Util.CELL

local PATH = C(196, 188, 170)
local GRASS = C(98, 128, 70)
local TURF = C(64, 128, 58)

-- Cell centres inside a rect, row by row (the grid is aligned to multiples of CELL).
local function rows(r, fn)
	local z = math.floor(r.minZ / CELL) * CELL + CELL / 2
	while z < r.maxZ do
		if z > r.minZ then
			fn(z)
		end
		z += CELL
	end
end
CampusKit.rows = rows

local function cells(r, fn)
	rows(r, function(z)
		local x = math.floor(r.minX / CELL) * CELL + CELL / 2
		while x < r.maxX do
			if x > r.minX then
				fn(x, z)
			end
			x += CELL
		end
	end)
end
CampusKit.cells = cells

local function inside(r, x, z)
	return r and x >= r.minX and x <= r.maxX and z >= r.minZ and z <= r.maxZ
end

-- Holds the rect's open land (FREE -> BUILT) so nothing else builds there before
-- the campus does; the returned function gives back what is still held.
function CampusKit.hold(r, except)
	local held = {}
	cells(r, function(x, z)
		if Util.get(x, z) == Util.FREE and not inside(except, x, z) then
			Util.set(x, z, Util.BUILT)
			table.insert(held, Vector2.new(x, z))
		end
	end)
	return function()
		for _, c in ipairs(held) do
			if Util.get(c.X, c.Y) == Util.BUILT then
				Util.set(c.X, c.Y, Util.FREE)
			end
		end
		table.clear(held)
	end
end

-- Marks the rect's remaining FREE cells PARK (open campus ground).
function CampusKit.openToPark(r)
	cells(r, function(x, z)
		if Util.get(x, z) == Util.FREE then
			Util.set(x, z, Util.PARK)
		end
	end)
end

---------------------------------------------------------------------------
-- Ground: paving over every cell of the rect that isn't road or sidewalk, as
-- runs merged down the rows (a few hundred slabs for a whole campus).
---------------------------------------------------------------------------
function CampusKit.paving(folder, r, colour)
	local x0 = math.floor(r.minX / CELL) * CELL + CELL / 2
	local open = {} -- "x0:x1" -> rect
	local count = 0
	local function flush(rect)
		local w, d = rect[3] - rect[1], rect[4] - rect[2]
		Util.solid(folder, V3(w, KERB, d), CFrame.new((rect[1] + rect[3]) / 2, KERB / 2, (rect[2] + rect[4]) / 2), colour or C(176, 172, 164), M.Pavement)
		count += 1
	end
	rows(r, function(z)
		local runs, start = {}, nil
		local x = x0
		while true do
			local v = x < r.maxX and Util.get(x, z) or -1
			local ok = v == Util.FREE or v == Util.BUILT or v == Util.PARK
			if ok and start and x - start >= 2000 then
				runs[#runs + 1] = { start, x - CELL / 2 }
				start = x - CELL / 2
			end
			if ok and not start then
				start = x - CELL / 2
			elseif not ok and start then
				runs[#runs + 1] = { start, x - CELL / 2 }
				start = nil
			end
			if x >= r.maxX then
				break
			end
			x += CELL
		end
		local nextOpen = {}
		for _, run in ipairs(runs) do
			local key = run[1] .. ":" .. run[2]
			local rect = open[key]
			if rect and rect[4] - rect[2] < 2000 then
				rect[4] = z + CELL / 2
			else
				if rect then
					flush(rect)
				end
				rect = { run[1], z - CELL / 2, run[2], z + CELL / 2 }
			end
			nextOpen[key] = rect
			open[key] = nil
		end
		for _, rect in pairs(open) do
			flush(rect)
		end
		open = nextOpen
	end)
	for _, rect in pairs(open) do
		flush(rect)
	end
	return count
end

---------------------------------------------------------------------------
-- Lawns, fields, trees and footpaths (data.lawns, data.turf: { x0, z0, x1, z1 };
-- data.paths: { x0, z0, x1, z1, width })
---------------------------------------------------------------------------
local BUCKET = 64
local function bucketKey(x, z)
	return math.floor(x / BUCKET) .. ":" .. math.floor(z / BUCKET)
end

function CampusKit.greens(folder, rng, data, maxTrees)
	local index = {}
	local function addIndex(r)
		for bx = math.floor(r[1] / BUCKET), math.floor(r[3] / BUCKET) do
			for bz = math.floor(r[2] / BUCKET), math.floor(r[4] / BUCKET) do
				local key = bx .. ":" .. bz
				index[key] = index[key] or {}
				table.insert(index[key], r)
			end
		end
	end
	local function slab(r, colour)
		local w, d = r[3] - r[1], r[4] - r[2]
		local g = Util.solid(folder, V3(w, 0.3, d), CFrame.new((r[1] + r[3]) / 2, KERB - 0.1, (r[2] + r[4]) / 2), colour, M.Grass)
		g.CastShadow = false
		addIndex(r)
	end
	for _, r in ipairs(data.turf or {}) do
		slab(r, TURF)
	end
	local big = {}
	for _, r in ipairs(data.lawns or {}) do
		slab(r, GRASS)
		local w, d = r[3] - r[1], r[4] - r[2]
		if w >= 24 and d >= 24 then
			table.insert(big, r)
		end
	end
	-- Trees: about one per 3,000 square studs of lawn, at most 4 a lawn, at most
	-- maxTrees in all, largest lawns first.
	table.sort(big, function(a, b)
		return (a[3] - a[1]) * (a[4] - a[2]) > (b[3] - b[1]) * (b[4] - b[2])
	end)
	local trees = 0
	for _, r in ipairs(big) do
		local n = math.min(4, math.floor((r[3] - r[1]) * (r[4] - r[2]) / 3000))
		for _ = 1, n do
			if trees >= maxTrees then
				break
			end
			Props.tree(folder, Vector2.new(rng:NextNumber(r[1] + 8, r[3] - 8), rng:NextNumber(r[2] + 8, r[4] - 8)), rng, rng:NextNumber(1.1, 1.5))
			trees += 1
		end
	end
	-- Footpaths, only where they cross grass (on the paving they'd be invisible).
	local paths = 0
	for _, s in ipairs(data.paths or {}) do
		local mx, mz = (s[1] + s[3]) / 2, (s[2] + s[4]) / 2
		local onGreen = false
		for _, r in ipairs(index[bucketKey(mx, mz)] or {}) do
			if mx >= r[1] and mx <= r[3] and mz >= r[2] and mz <= r[4] then
				onGreen = true
				break
			end
		end
		if onGreen then
			local a, b = V3(s[1], KERB + 0.1, s[2]), V3(s[3], KERB + 0.1, s[4])
			local p = Util.deco(folder, V3(s[5], 0.1, (b - a).Magnitude + s[5] * 0.5), CFrame.lookAt((a + b) / 2, b), PATH, M.Pavement)
			p.CastShadow = false
			paths += 1
		end
	end
	return trees, paths
end

---------------------------------------------------------------------------
-- Building helpers
---------------------------------------------------------------------------
-- The sides of a box (RealBlocks box { x0, z0, x1, z1, ... }) that face a road
-- or sidewalk, as face letters.
function CampusKit.faces(r)
	local cx, cz = (r[1] + r[3]) / 2, (r[2] + r[4]) / 2
	local out = ""
	local function street(x, z)
		local v = Util.get(x, z)
		return v == Util.ROAD or v == Util.WALK
	end
	if street(cx, r[2] - 3) then
		out ..= "N"
	end
	if street(cx, r[4] + 3) then
		out ..= "S"
	end
	if street(r[1] - 3, cz) then
		out ..= "W"
	end
	if street(r[3] + 3, cz) then
		out ..= "E"
	end
	return out
end

function CampusKit.largest(rects)
	local best, area = nil, -1
	for _, r in ipairs(rects) do
		local a = (r[3] - r[1]) * (r[4] - r[2])
		if a > area then
			best, area = r, a
		end
	end
	return best
end

function CampusKit.sign(folder, cf, size, text, bg, fg, font)
	local p = Util.deco(folder, size, cf, bg, M.SmoothPlastic)
	p.CastShadow = false
	Util.sign(p, Enum.NormalId.Front, text, fg, font or Enum.Font.GothamBold).LightInfluence = 0.4
	return p
end

-- A name sign on the box's first street side (box[7], else south), 16 studs up.
function CampusKit.nameSign(folder, box, text, bg, fg, font)
	local letter = string.sub(box[7] ~= "" and box[7] or "S", 1, 1)
	local cx, cz = (box[1] + box[3]) / 2, (box[2] + box[4]) / 2
	local out, at, len
	if letter == "N" then
		out, at, len = V3(0, 0, -1), V3(cx, 0, box[2]), box[3] - box[1]
	elseif letter == "S" then
		out, at, len = V3(0, 0, 1), V3(cx, 0, box[4]), box[3] - box[1]
	elseif letter == "W" then
		out, at, len = V3(-1, 0, 0), V3(box[1], 0, cz), box[4] - box[2]
	else
		out, at, len = V3(1, 0, 0), V3(box[3], 0, cz), box[4] - box[2]
	end
	local w = math.min(len * 0.7, #text * 3.2 + 6)
	local p = at + out * 0.7 + V3(0, 16, 0)
	return CampusKit.sign(folder, CFrame.lookAt(p, p + out), V3(w, 4, 0.3), text, bg, fg, font)
end

return CampusKit
