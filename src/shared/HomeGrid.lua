-- Furniture placement rules for home interiors. Pure Luau (no Roblox
-- services), shared by the server (Services/Housing checks every request) and
-- the phone's Home app (draws the room plan), and tested offline:
--   luau tools/tests/homegrid_test.luau
--
-- A room is a grid of square cells seen from above: column 1 is the left
-- wall, row 1 the back wall (the window), the last row the front door. A
-- placed item is { f = <Catalog/Furniture id>, x = column, z = row, r = 0-3 }:
-- (x, z) is its top-left cell, r quarter-turns clockwise seen from above
-- (r = 0 faces the door). An item covers cells[1] x cells[2] cells, swapped
-- when it's turned sideways.
--
-- Built-in fittings (bed, shower, kitchenette, desk, wardrobe) and a clear
-- path from the door are blocked. "flat" items (rugs) can go under other
-- things but not on top of each other.
--
-- Also here, pure and tested: decorating request checks (checkStyle,
-- posters) and residence suite assignment (suiteFor).
local HomeGrid = {}

-- Interiors, in studs from the floor's centre (Services/HomeRoom builds them;
-- keep these rectangles in step with HomeRoom.build). Saved furniture is
-- checked against these, so changing them can strand placed pieces.
HomeGrid.Interiors = {
	studio = {
		cols = 14,
		rows = 11,
		cell = 2,
		fixtures = {
			{ -14, -11, -7, -1 }, -- bed and nightstand
			{ 8.6, -11, 14, -5.7 }, -- shower
			{ 11.3, -1, 14, 11 }, -- kitchenette and fridge
			{ -14, 2.2, -9.4, 7.8 }, -- desk and chair
			{ -14, 8.3, -11.7, 11 }, -- wardrobe (was a plant)
			{ -3, 6, 3, 11 }, -- the way in from the door
		},
	},
}

local EPS = 0.01

local function key(cx, cz)
	return cx .. "," .. cz
end
HomeGrid.key = key

-- Width and depth in cells once turned.
function HomeGrid.size(item, r)
	local w, d = item.cells[1], item.cells[2]
	if r % 2 == 1 then
		return d, w
	end
	return w, d
end

-- The cells an item covers.
function HomeGrid.cellsOf(item, x, z, r)
	local w, d = HomeGrid.size(item, r)
	local out = {}
	for cx = x, x + w - 1 do
		for cz = z, z + d - 1 do
			table.insert(out, { cx, cz })
		end
	end
	return out
end

-- Where an item's centre is, in studs from the floor's centre.
function HomeGrid.centre(room, item, x, z, r)
	local w, d = HomeGrid.size(item, r)
	local left = -room.cols * room.cell / 2
	local back = -room.rows * room.cell / 2
	return left + (x - 1 + w / 2) * room.cell, back + (z - 1 + d / 2) * room.cell
end

-- Cells taken by built-in fittings (worked out once per room).
local blockedCache = {}
function HomeGrid.blocked(room)
	if blockedCache[room] then
		return blockedCache[room]
	end
	local out = {}
	local left = -room.cols * room.cell / 2
	local back = -room.rows * room.cell / 2
	for cx = 1, room.cols do
		local x0 = left + (cx - 1) * room.cell
		local x1 = x0 + room.cell
		for cz = 1, room.rows do
			local z0 = back + (cz - 1) * room.cell
			local z1 = z0 + room.cell
			for _, f in ipairs(room.fixtures) do
				if x0 < f[3] - EPS and x1 > f[1] + EPS and z0 < f[4] - EPS and z1 > f[2] + EPS then
					out[key(cx, cz)] = true
					break
				end
			end
		end
	end
	blockedCache[room] = out
	return out
end

local function isInt(n, lo, hi)
	return type(n) == "number" and n == math.floor(n) and n >= lo and n <= hi
end

-- Can `entry` go in this room alongside `placed` (ignoring placed[skip], the
-- item being moved)? Returns true, or false and a reason for the player.
function HomeGrid.check(room, catalog, placed, entry, skip)
	local item = catalog[entry.f]
	if not item then
		return false, "Unknown item"
	end
	if not (isInt(entry.r, 0, 3) and isInt(entry.x, 1, room.cols) and isInt(entry.z, 1, room.rows)) then
		return false, "That's not a place in the room"
	end
	local w, d = HomeGrid.size(item, entry.r)
	if entry.x + w - 1 > room.cols or entry.z + d - 1 > room.rows then
		return false, "It doesn't fit there"
	end
	local blocked = HomeGrid.blocked(room)
	local taken = {}
	for i, other in ipairs(placed) do
		local otherItem = catalog[other.f]
		if i ~= skip and otherItem and (otherItem.flat or false) == (item.flat or false) then
			for _, c in ipairs(HomeGrid.cellsOf(otherItem, other.x, other.z, other.r)) do
				taken[key(c[1], c[2])] = true
			end
		end
	end
	for _, c in ipairs(HomeGrid.cellsOf(item, entry.x, entry.z, entry.r)) do
		local k = key(c[1], c[2])
		if blocked[k] then
			return false, "Something's already built in there"
		end
		if taken[k] then
			return false, "Something's already there"
		end
	end
	return true
end

---------------------------------------------------------------------------
-- Decorating (Services/Housing "housing.style")
---------------------------------------------------------------------------
-- choices = { wall, floor, bedding, lights, accent = { [id] = def },
--             posters = { [id] = def }, slots = number of poster spots }
-- (Catalog/Homes.StyleChoices; passed in so this stays pure).
-- args: any of wall/floor/bedding/lights/accent (ids), and/or slot (1..slots)
-- with poster (an id, or "" to take it down). Returns the changes, or nil and
-- a reason for the player. Nothing from the client is trusted.
HomeGrid.STYLE_FIELDS = { "wall", "floor", "bedding", "lights", "accent" }
local STYLE_ERRORS = {
	wall = "Unknown colour",
	floor = "Unknown floor",
	bedding = "Unknown bedding",
	lights = "Unknown lighting",
	accent = "Unknown trim colour",
}
local MAX_ID = 32

local function known(map, v)
	return type(v) == "string" and #v <= MAX_ID and type(map) == "table" and map[v] ~= nil
end

function HomeGrid.checkStyle(args, choices)
	if type(args) ~= "table" then
		return nil, "Bad request"
	end
	local out, any = {}, false
	for _, field in ipairs(HomeGrid.STYLE_FIELDS) do
		local v = args[field]
		if v ~= nil then
			if not known(choices[field], v) then
				return nil, STYLE_ERRORS[field]
			end
			out[field] = v
			any = true
		end
	end
	if args.slot ~= nil or args.poster ~= nil then
		if not isInt(args.slot, 1, choices.slots or 0) then
			return nil, "That's not a poster spot"
		end
		if not (args.poster == "" or known(choices.posters, args.poster)) then
			return nil, "Unknown poster"
		end
		out.slot, out.poster = args.slot, args.poster
		any = true
	end
	if not any then
		return nil, "Nothing to change"
	end
	return out
end

-- Saved posters, cleaned: exactly `slots` strings, each a known id or "".
-- (Saved as a full list, never with holes, so it stores as a plain array.)
function HomeGrid.posters(saved, byId, slots)
	local out = {}
	for i = 1, slots do
		local v = type(saved) == "table" and saved[i] or nil
		out[i] = (type(v) == "string" and byId[v] ~= nil) and v or ""
	end
	return out
end

---------------------------------------------------------------------------
-- Residence suites
---------------------------------------------------------------------------
-- A stable number for a string (djb2, kept to 32 bits; exact in doubles).
function HomeGrid.hash(s)
	local h = 5381
	for i = 1, #s do
		h = (h * 33 + string.byte(s, i)) % 4294967296
	end
	return h
end

-- Sorts suite names in place: numbers by value (then as text), numbers
-- before other names, the rest as text.
function HomeGrid.sortSuites(list)
	table.sort(list, function(a, b)
		local na, nb = tonumber(a), tonumber(b)
		na = (na and na == na) and na or nil
		nb = (nb and nb == nb) and nb or nil
		if na and nb then
			if na ~= nb then
				return na < nb
			end
			return a < b
		end
		if na or nb then
			return na ~= nil
		end
		return a < b
	end)
	return list
end

-- A character's suite: hash of its key, modulo the suites (sorted). The same
-- key and the same doors always give the same suite. nil if there are none.
function HomeGrid.suiteFor(key, sorted)
	if type(key) ~= "string" or type(sorted) ~= "table" or #sorted == 0 then
		return nil
	end
	return sorted[HomeGrid.hash(key) % #sorted + 1]
end

-- How many of each item are placed.
function HomeGrid.counts(placed)
	local out = {}
	for _, p in ipairs(placed) do
		out[p.f] = (out[p.f] or 0) + 1
	end
	return out
end

return HomeGrid
