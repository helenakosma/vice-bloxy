-- Street furniture and landmarks: streetlights, traffic signals, trees, hydrants,
-- steam stacks, the park, the river and parked cars.
local Util = require(script.Parent.Util)
local Roads = require(script.Parent.Roads)
local Billboards = require(script.Parent.Billboards)

local Props = {}

local V3 = Vector3.new
local M = Enum.Material
local POLE = Color3.fromRGB(58, 64, 60)
local LAMP_COLOR = Color3.fromRGB(255, 196, 128)

local function onSidewalk(p)
	return Util.get(p.X, p.Y) == Util.WALK
end

---------------------------------------------------------------------------
-- Streetlights
---------------------------------------------------------------------------
local lightCount = 0
local function streetlight(folder, p, towardRoad)
	local base = Util.groundCF(p, towardRoad, 0.25)
	Util.cylinder(folder, 17, 0.6, base * CFrame.new(0, 8.5, 0), POLE, M.Metal, true)
	Util.deco(folder, V3(0.35, 0.35, 5), base * CFrame.new(0, 16.6, -2.5), POLE, M.Metal)
	local head = Util.deco(folder, V3(1.4, 0.5, 2.4), base * CFrame.new(0, 16.4, -5), POLE, M.Metal)
	Util.deco(folder, V3(1.1, 0.12, 1.9), base * CFrame.new(0, 16.1, -5), LAMP_COLOR, M.Neon)
	lightCount = lightCount + 1
	if lightCount % 2 == 0 then
		local light = Instance.new("SpotLight")
		light.Face = Enum.NormalId.Bottom
		light.Range = 60 -- wide, soft pools that overlap into a continuous glow
		light.Angle = 150
		light.Brightness = 2.4
		light.Color = LAMP_COLOR
		light.Parent = head
	end
end

Props.streetlight = streetlight

local function tree(folder, p, rng, scale)
	scale = scale or 1
	local h = rng:NextNumber(8, 12) * scale
	Util.cylinder(folder, h, 0.9 * scale, CFrame.new(p.X, 0.25 + h / 2, p.Y), Color3.fromRGB(70, 56, 44), M.Wood, true)
	local leaf = Color3.fromRGB(rng:NextInteger(62, 84), rng:NextInteger(86, 104), rng:NextInteger(46, 58))
	local s1 = rng:NextNumber(7, 9) * scale
	local canopy = Util.deco(folder, V3(s1, s1, s1), CFrame.new(p.X, h + s1 * 0.25, p.Y), leaf, M.LeafyGrass, Enum.PartType.Ball)
	canopy.CastShadow = true
	local s2 = s1 * 0.75
	Util.deco(folder, V3(s2, s2, s2), CFrame.new(p.X + rng:NextNumber(-2, 2), h + s1 * 0.55, p.Y + rng:NextNumber(-2, 2)), Util.shade(leaf, 1.1), M.LeafyGrass, Enum.PartType.Ball)
end

-- Palm tree with a gently curving trunk and drooping fronds.
local function palm(folder, p, rng, scale)
	scale = scale or 1
	local height = rng:NextNumber(18, 28) * scale
	local angle = rng:NextNumber(0, math.pi * 2)
	local lean = V3(math.cos(angle), 0, math.sin(angle))
	local curve = rng:NextNumber(0.15, 0.35) * height
	local base = V3(p.X, 0.2, p.Y)
	local prev = base
	for k = 1, 4 do
		local f = k / 4
		local point = base + V3(0, height * f, 0) + lean * (curve * f * f)
		Util.beam(folder, prev, point, 1.5 - 0.15 * k, Color3.fromRGB(132, 104, 76), M.Wood)
		prev = point
	end
	local top = prev
	local leaf = Color3.fromRGB(rng:NextInteger(56, 76), rng:NextInteger(128, 150), rng:NextInteger(60, 74))
	for i = 1, 8 do
		local yaw = i / 8 * math.pi * 2 + rng:NextNumber(-0.2, 0.2)
		local droop = math.rad(rng:NextNumber(20, 42))
		local cf = CFrame.new(top) * CFrame.Angles(0, yaw, 0) * CFrame.Angles(-droop, 0, 0) * CFrame.new(0, 0, -5.5 * scale)
		Util.deco(folder, V3(1.8 * scale, 0.3, 11 * scale), cf, leaf, M.LeafyGrass)
	end
end
Props.palm = palm

local function hydrant(folder, p)
	Util.cylinder(folder, 2.4, 1, CFrame.new(p.X, 1.45, p.Y), Color3.fromRGB(170, 40, 30), M.Metal, true)
	Util.deco(folder, V3(1.6, 0.4, 0.4), CFrame.new(p.X, 2, p.Y), Color3.fromRGB(170, 40, 30), M.Metal)
end

local function trashCan(folder, p)
	Util.cylinder(folder, 3, 1.8, CFrame.new(p.X, 1.75, p.Y), Color3.fromRGB(44, 70, 50), M.DiamondPlate, true)
end

local function newsBox(folder, p, dir, rng)
	local colors = { Color3.fromRGB(30, 60, 140), Color3.fromRGB(180, 40, 40), Color3.fromRGB(220, 200, 40) }
	Util.solid(folder, V3(2, 3.6, 1.8), Util.groundCF(p, dir, 0.25) * CFrame.new(0, 1.8, 0), Util.pick(rng, colors), M.Metal)
end

local function steamStack(folder, p)
	Util.cylinder(folder, 5, 1.6, CFrame.new(p.X, 2.8, p.Y), Color3.fromRGB(230, 110, 30), M.SmoothPlastic, true)
	for i = 0, 1 do
		Util.cylinder(folder, 0.6, 1.65, CFrame.new(p.X, 1.6 + i * 2, p.Y), Color3.fromRGB(240, 240, 240), M.SmoothPlastic, false)
	end
	local emitterPart = Util.deco(folder, V3(1, 0.2, 1), CFrame.new(p.X, 5.4, p.Y), Color3.new(1, 1, 1), M.SmoothPlastic)
	emitterPart.Transparency = 1
	local steam = Instance.new("ParticleEmitter")
	steam.Rate = 14
	steam.Lifetime = NumberRange.new(2, 3.5)
	steam.Speed = NumberRange.new(5, 8)
	steam.SpreadAngle = Vector2.new(12, 12)
	steam.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 1.5), NumberSequenceKeypoint.new(1, 9) })
	steam.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.35), NumberSequenceKeypoint.new(1, 1) })
	steam.Color = ColorSequence.new(Color3.fromRGB(235, 235, 235))
	steam.LightInfluence = 1
	steam.Parent = emitterPart
end

local function busStop(folder, p, dir)
	local cf = Util.groundCF(p, dir, 0.25)
	Util.deco(folder, V3(10, 0.3, 4), cf * CFrame.new(0, 8, 0), Color3.fromRGB(50, 50, 52), M.Metal)
	local back = Util.solid(folder, V3(10, 7.5, 0.2), cf * CFrame.new(0, 4, 1.9), Color3.fromRGB(180, 200, 205), M.Glass)
	back.Transparency = 0.6
	-- Lit ad panel at the end of the shelter (rotates with the city's other ads).
	local ad = Util.deco(folder, V3(0.25, 6, 3.6), cf * CFrame.new(4.9, 4, 0), Color3.fromRGB(240, 240, 240), M.SmoothPlastic)
	Billboards.face(ad, Enum.NormalId.Right, Billboards.pick(nil), false)
	Util.solid(folder, V3(7, 0.4, 1.4), cf * CFrame.new(0, 2, 1.1), Color3.fromRGB(60, 60, 62), M.Metal)
end

---------------------------------------------------------------------------
-- Traffic signals (cycled by a single loop).
---------------------------------------------------------------------------
local signals = {} -- { red, yellow, green }
local SIGNAL_COLORS = {
	red = Color3.fromRGB(255, 40, 30),
	yellow = Color3.fromRGB(255, 180, 20),
	green = Color3.fromRGB(40, 255, 110),
}

local function trafficSignal(folder, pole, armDir, armLength, faceDir)
	Util.cylinder(folder, 19, 0.8, CFrame.new(pole.X, 0.25 + 9.5, pole.Y), Color3.fromRGB(30, 30, 30), M.Metal, true)
	local armMid = pole + armDir * (armLength / 2)
	Util.deco(folder, V3(0.5, 0.5, armLength), Util.groundCF(armMid, armDir, 18.5), Color3.fromRGB(30, 30, 30), M.Metal)
	local headPos = pole + armDir * (armLength - 2)
	local head = Util.groundCF(headPos, faceDir, 16)
	Util.deco(folder, V3(1.6, 4.6, 1.2), head, Color3.fromRGB(196, 160, 30), M.Metal)
	local lamps = {}
	for i, name in ipairs({ "red", "yellow", "green" }) do
		lamps[name] = Util.deco(folder, V3(1, 1, 0.2), head * CFrame.new(0, 1.5 - (i - 1) * 1.5, -0.7), Util.shade(SIGNAL_COLORS[name], 0.25), M.SmoothPlastic)
	end
	table.insert(signals, lamps)
end

local function setSignals(active)
	for _, lamps in ipairs(signals) do
		for name, lamp in pairs(lamps) do
			if name == active then
				lamp.Color = SIGNAL_COLORS[name]
				lamp.Material = M.Neon
			else
				lamp.Color = Util.shade(SIGNAL_COLORS[name], 0.25)
				lamp.Material = M.SmoothPlastic
			end
		end
	end
end

function Props.startSignals()
	task.spawn(function()
		while true do
			setSignals("green")
			task.wait(9)
			setSignals("yellow")
			task.wait(3)
			setSignals("red")
			task.wait(9)
		end
	end)
end

---------------------------------------------------------------------------
-- Placement
---------------------------------------------------------------------------
local function placeFurniture(folder, inRoad, rng, roads, opts)
	local tropical = opts.tropical == true
	Roads.eachSegment(function(road, a, _, dir, normal, length)
		if road.kind == "alley" then
			return
		end
		local half = road.width / 2
		for _, side in ipairs({ -1, 1 }) do
			local towardRoad = normal * -side
			-- Streetlights near the kerb.
			local spacing = road.main and 55 or 60
			local t = rng:NextNumber(5, spacing)
			while t < length do
				local p = a + dir * t + normal * side * (half + 1.6)
				if onSidewalk(p) then
					streetlight(folder, p, towardRoad)
				end
				t = t + spacing
			end
			-- Trees on side streets, clutter everywhere.
			t = rng:NextNumber(4, 14)
			while t < length do
				local kerbSide = a + dir * t + normal * side * (half + 2)
				local midWalk = a + dir * t + normal * side * (half + road.walk * 0.55)
				local r = rng:NextNumber()
				if opts.skip and opts.skip(midWalk) then
					r = 2 -- curated area: leave the clutter to the hand-placed kit
				end
				-- Pick the item first, then check its spot: a spot that fails leaves
				-- the gap empty. (Checking as part of the choice let every failed
				-- hydrant, bin or news box fall through to a bus shelter: 592 of 718
				-- shelters came from that, fixed 2026-12-15.)
				if tropical and r < 0.4 then
					if onSidewalk(midWalk) then
						palm(folder, midWalk, rng, 0.8)
					end
				elseif not tropical and not road.main and r < 0.35 then
					if onSidewalk(midWalk) then
						tree(folder, midWalk, rng)
					end
				elseif r < 0.45 then
					if onSidewalk(kerbSide) then
						hydrant(folder, kerbSide)
					end
				elseif r < 0.58 then
					if onSidewalk(kerbSide) then
						trashCan(folder, kerbSide)
					end
				elseif r < 0.64 then
					if onSidewalk(kerbSide) then
						newsBox(folder, kerbSide, towardRoad, rng)
					end
				elseif road.main and r < 0.665 then
					if onSidewalk(midWalk) then
						busStop(folder, midWalk, towardRoad)
					end
				end
				t = t + rng:NextNumber(14, 26)
			end
		end
	end, roads)

	if tropical then
		return
	end

	-- Steam stacks in the middle of a few avenues: a New York sight, so only
	-- with opts.steam. The random draws happen either way, so everything placed
	-- after this from the same stream stays where it was.
	local stacks = 0
	Roads.eachSegment(function(road, a, _, dir, normal, length)
		if road.kind == "avenue" and stacks < 8 and rng:NextNumber() < 0.08 then
			local p = a + dir * (length / 2) + normal * (road.width / 4)
			if not Util.isJunction(p.X, p.Y) then
				if opts.steam then
					steamStack(inRoad, p)
				end
				stacks = stacks + 1
			end
		end
	end, roads)

	-- One signal per downtown avenue crossing, on a corner, hanging over the avenue.
	if not opts.signals then
		return
	end
	for _, x in ipairs(Roads.intersections) do
		local mainDir = x.mainDir
		local mainNormal = Vector2.new(-mainDir.Y, mainDir.X)
		for _, s in ipairs({ { 1, 1 }, { -1, -1 }, { 1, -1 }, { -1, 1 } }) do
			local pole = x.position + mainNormal * s[1] * (x.mainWidth / 2 + 2.5) + mainDir * s[2] * (x.crossWidth / 2 + 2.5)
			if onSidewalk(pole) then
				trafficSignal(folder, pole, mainNormal * -s[1], x.mainWidth / 2 + 1, mainDir * s[2])
				break
			end
		end
	end
end

-- opts.tropical: palms instead of street trees, no steam stacks.
-- opts.steam: New York steam stacks in a few avenues (off unless asked for).
-- opts.signals: also place traffic signals at downtown's avenue crossings.
-- opts.skip(point) -> true: no clutter there (streetlights still go in).
function Props.placeStreetFurniture(folder, rng, roads, opts)
	opts = opts or {}
	local inRoad = Instance.new("Folder")
	inRoad.Name = "InRoad"
	inRoad.Parent = folder
	placeFurniture(folder, inRoad, rng, roads, opts)
	-- Everything except the in-road props stands on the raised sidewalk.
	local lift = Vector3.new(0, Util.WALK_TOP - 0.25, 0)
	for _, item in ipairs(folder:GetDescendants()) do
		if item:IsA("BasePart") and not item:IsDescendantOf(inRoad) then
			item.CFrame = item.CFrame + lift
		end
	end
end

-- Parked cars along kerbs of side streets.
-- Kerbside spots along roads: free stretches of road edge (no junction within
-- 9 studs), facing with traffic on that side (drive on the right).
--   opts: kinds = { street = true, ... } (default: streets), cap, chance (0..1 per
--   step), gap = { min, max } studs between tries, avoid = { Vector2 } spots taken
-- Returns { { p = Vector2, facing = Vector2 } }.
function Props.kerbSpots(rng, roads, opts)
	opts = opts or {}
	local kinds = opts.kinds or { street = true }
	local cap = opts.cap or 120
	local chance = opts.chance or 0.5
	local gap = opts.gap or { 20, 45 }
	local taken = opts.avoid or {}
	local spots = {}
	local function clear(q)
		for _, t in ipairs(taken) do
			if (t - q).Magnitude < 18 then
				return false
			end
		end
		return true
	end
	Roads.eachSegment(function(road, a, _, dir, normal, length)
		if not kinds[road.kind] then
			return
		end
		local t = rng:NextNumber(10, 30)
		while t < length - 10 and #spots < cap do
			if rng:NextNumber() < chance then
				local side = rng:NextNumber() < 0.5 and 1 or -1
				local p = a + dir * t + normal * side * (road.width / 2 - 4)
				local ok = clear(p)
				for _, off in ipairs({ -9, 0, 9 }) do
					local q = p + dir * off
					if Util.isJunction(q.X, q.Y) or Util.get(q.X, q.Y) ~= Util.ROAD then
						ok = false
					end
				end
				if ok then
					table.insert(spots, { p = p, facing = side == 1 and dir or dir * -1 })
					table.insert(taken, p)
				end
			end
			t = t + rng:NextNumber(gap[1], gap[2])
		end
	end, roads)
	return spots
end

-- Parked cars along the kerbs (cheap, anchored). opts as for Props.kerbSpots.
function Props.placeParkedCars(folder, rng, Cars, roads, opts)
	local count = 0
	for _, s in ipairs(Props.kerbSpots(rng, roads, opts)) do
		local car = Cars.spawnParked(Util.groundCF(s.p, s.facing, 0.3), folder, rng)
		Util.tick(#car:GetChildren())
		count = count + 1
	end
	return count
end

---------------------------------------------------------------------------
-- Park and river
---------------------------------------------------------------------------
function Props.buildPark(folder, rng)
	local r = Roads.PARK
	local cx, cz = (r.minX + r.maxX) / 2, (r.minZ + r.maxZ) / 2
	local w, d = r.maxX - r.minX, r.maxZ - r.minZ
	Util.solid(folder, V3(w, 1, d), CFrame.new(cx, -0.15, cz), Color3.fromRGB(84, 104, 60), M.Grass)
	-- Low stone wall with gaps for paths.
	local stone = Color3.fromRGB(120, 112, 100)
	for _, sz in ipairs({ -1, 1 }) do
		local z = cz + sz * d / 2
		Util.solid(folder, V3(w / 2 - 6, 2.2, 1.4), CFrame.new(r.minX + (w / 2 - 6) / 2, 1.1, z), stone, M.Cobblestone)
		Util.solid(folder, V3(w / 2 - 6, 2.2, 1.4), CFrame.new(r.maxX - (w / 2 - 6) / 2, 1.1, z), stone, M.Cobblestone)
	end
	for _, sx in ipairs({ -1, 1 }) do
		local x = cx + sx * w / 2
		Util.solid(folder, V3(1.4, 2.2, d / 2 - 6), CFrame.new(x, 1.1, r.minZ + (d / 2 - 6) / 2), stone, M.Cobblestone)
		Util.solid(folder, V3(1.4, 2.2, d / 2 - 6), CFrame.new(x, 1.1, r.maxZ - (d / 2 - 6) / 2), stone, M.Cobblestone)
	end
	-- Paths: a cross through the middle and a loop.
	local path = Color3.fromRGB(150, 140, 125)
	Util.deco(folder, V3(10, 0.2, d), CFrame.new(cx, 0.4, cz), path, M.Pavement)
	Util.deco(folder, V3(w, 0.2, 10), CFrame.new(cx, 0.41, cz), path, M.Pavement)
	-- Pond.
	local pondX, pondZ = cx + w * 0.22, cz - d * 0.22
	local pond = Util.cylinder(folder, 0.3, 60, CFrame.new(pondX, 0.3, pondZ), Color3.fromRGB(60, 84, 88), M.Glass, false)
	pond.Reflectance = 0.35
	-- Trees, benches and lamps.
	for _ = 1, 70 do
		local p = Vector2.new(rng:NextNumber(r.minX + 6, r.maxX - 6), rng:NextNumber(r.minZ + 6, r.maxZ - 6))
		local nearPath = math.abs(p.X - cx) < 9 or math.abs(p.Y - cz) < 9
		local inPond = (p - Vector2.new(pondX, pondZ)).Magnitude < 36
		if not nearPath and not inPond then
			tree(folder, p, rng, rng:NextNumber(1, 1.5))
		end
	end
	for i = -3, 3 do
		if i ~= 0 then
			local p = Vector2.new(cx + 7, cz + i * (d / 8))
			Util.solid(folder, V3(1.6, 1.6, 5), CFrame.new(p.X, 1.1, p.Y), Color3.fromRGB(70, 50, 34), M.Wood)
			streetlight(folder, Vector2.new(cx - 6.5, cz + i * (d / 8) + 6), Vector2.new(1, 0))
		end
	end
end

-- gaps: list of { minZ, maxZ } where a road crosses the river (no railing or wall).
function Props.buildRiver(folder, gaps)
	gaps = gaps or {}
	-- Railing and invisible wall run in pieces between the gaps.
	local pieces = {}
	local z = Util.MIN_Z
	table.sort(gaps, function(a, b)
		return a.minZ < b.minZ
	end)
	for _, gap in ipairs(gaps) do
		table.insert(pieces, { z, gap.minZ })
		z = gap.maxZ
	end
	table.insert(pieces, { z, Util.MAX_Z })
	-- Promenade along the water's edge.
	Util.solid(folder, V3(10, 1, Util.MAX_Z - Util.MIN_Z), CFrame.new(Util.RIVER_X - 3, -0.25, 0), Color3.fromRGB(150, 144, 134), M.Pavement)
	for _, piece in ipairs(pieces) do
		local length = piece[2] - piece[1]
		if length > 1 then
			local mid = (piece[1] + piece[2]) / 2
			Util.solid(folder, V3(0.4, 3.4, length), CFrame.new(Util.RIVER_X + 1.6, 1.9, mid), Color3.fromRGB(40, 44, 42), M.Metal)
			local wall = Util.solid(folder, V3(2, 80, length), CFrame.new(Util.RIVER_X + 3, 40, mid), Color3.new(), M.SmoothPlastic)
			wall.Transparency = 1
			Util.solid(folder, V3(40, 6, length), CFrame.new(Util.RIVER_X + 22, -5, mid), Color3.fromRGB(96, 90, 82), M.Concrete) -- embankment
		end
	end
	-- Piers.
	for _, pierZ in ipairs({ -480, -140, 220, 520 }) do
		Util.deco(folder, V3(120, 1, 26), CFrame.new(Util.RIVER_X + 70, 0.2, pierZ), Color3.fromRGB(110, 92, 70), M.WoodPlanks)
		for x = 20, 120, 25 do
			Util.cylinder(folder, 14, 1.2, CFrame.new(Util.RIVER_X + x, -6, pierZ - 12), Color3.fromRGB(70, 60, 50), M.Wood, false)
			Util.cylinder(folder, 14, 1.2, CFrame.new(Util.RIVER_X + x, -6, pierZ + 12), Color3.fromRGB(70, 60, 50), M.Wood, false)
		end
	end
end

-- Shared with the hand-built street kit.
Props.tree = tree
Props.hydrant = hydrant
Props.trashCan = trashCan
Props.newsBox = newsBox
Props.busStop = busStop

return Props
