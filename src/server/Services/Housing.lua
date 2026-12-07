-- Homes (Catalog/Homes): where each character lives, and the inside of it.
--
--   * Every character gets a rent-free starter home when they're made
--     (Housing.assignStarter, from their background). It's theirs for good: the
--     safety net no money trouble can take away.
--   * The front door is in the city, at the home's entrance location id (a
--     residents' intercom post Housing puts there). Only people who live there
--     can go in.
--   * Inside is instanced: each occupied home gets its own copy of the
--     interior, built when someone goes in and removed shortly after they've
--     left. Copies are stacked high above the building's own street position
--     (so the minimap still shows you "at home"), one slot each.
--   * At home: sleep (energy) and shower (hygiene) through Services/Needs, and
--     decorate (wall colour and floor, saved per home in housing.layouts).
--   * Furniture (Catalog/Furniture): ordered from the phone and delivered to
--     your storage at once (charged with a transaction id per order), then
--     placed on the room's grid (Shared/HomeGrid checks every placement).
--     Placing works from anywhere; the copy rebuilds its furniture if it
--     exists. Seats sit you down; a TV, record player or bookshelf relaxes
--     you (Needs.Home.Relax).
--   * One loop (every LOOP seconds) visits only the copies that exist.
--
-- Profile: housing.lease = { home, name, since, rent, starter, movedIn? },
--          housing.layouts[homeId] = { wall, floor, items = { { f, x, z, r } } },
--          housing.furniture = { [itemId] = owned count }, housing.orders = n
-- Router: "housing.get", "housing.style" { wall?, floor? },
--         "housing.buy" { item }, "housing.place" { item, x, z, r },
--         "housing.move" { i, x, z, r }, "housing.store" { i }.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Homes = require(ReplicatedStorage.Shared.Catalog.Homes)
local Furniture = require(ReplicatedStorage.Shared.Catalog.Furniture)
local HomeGrid = require(ReplicatedStorage.Shared.HomeGrid)
local FurnitureSettings = require(ReplicatedStorage.Shared.Economy).Furniture
local NeedsConfig = require(ReplicatedStorage.Shared.Needs)
local PlayerData = require(script.Parent.PlayerData)
local Locations = require(script.Parent.Locations)
local Needs = require(script.Parent.Needs)
local History = require(script.Parent.History)
local Router = require(script.Parent.Router)
local Economy = require(script.Parent.Economy)
local Notify = require(script.Parent.Notify)
local Remotes = require(script.Parent.Parent.Remotes)

local Housing = {}

local BASE_Y = 1600 -- first copy's floor, above the building's street position
local STACK = 30 -- studs between stacked copies
local LOOP = 5
local EMPTY_SECONDS = 20 -- a copy nobody's in is removed after this
local MAX_LIGHTS = 4 -- lamps beyond this glow without casting light

local folder = nil
local instances = {} -- key -> { model, slot, owner, homeId, spawn, parts }
local usedSlots = {} -- slot -> key
local inside = {} -- player -> key
local cooldowns = {} -- player -> { sleep = t, shower = t }

local C = Color3.fromRGB

local function keyFor(player, data)
	return player.UserId .. ":" .. (data.character and data.character.id or "?")
end

local function styleOf(data, homeId)
	local def = Homes.list[homeId]
	local saved = data.housing.layouts[homeId]
	local wall = saved and Homes.WallById[saved.wall] or Homes.WallById[def.style.wall]
	local floor = saved and Homes.FloorById[saved.floor] or Homes.FloorById[def.style.floor]
	return wall, floor
end

-- A home's saved layout (style and furniture), made if missing.
local function layoutOf(data, homeId)
	local layout = data.housing.layouts[homeId]
	if not layout then
		layout = {}
		data.housing.layouts[homeId] = layout
	end
	layout.items = layout.items or {}
	data.housing.furniture = data.housing.furniture or {}
	return layout
end

local function roomOf(homeId)
	local def = Homes.list[homeId]
	return def and HomeGrid.Interiors[def.interior]
end

---------------------------------------------------------------------------
-- Leases
---------------------------------------------------------------------------
-- Gives a character (not yet active) their starter home. Data only.
function Housing.assignStarter(data, homeId)
	local def = Homes.list[homeId]
	assert(def, "unknown home " .. tostring(homeId))
	data.housing.lease = { home = homeId, name = def.name, since = os.time(), rent = def.rent, starter = true }
end

local function leaseOf(data)
	local lease = data and data.housing and data.housing.lease
	return lease and Homes.list[lease.home] and lease or nil
end

---------------------------------------------------------------------------
-- The interior ("studio": 28 x 22, 12 high; local origin at the floor's centre)
---------------------------------------------------------------------------
local function part(model, name, size, at, colour, material, props)
	local p = Instance.new("Part")
	p.Name = name
	p.Anchored = true
	p.Size = size
	p.CFrame = at
	p.Color = colour
	p.Material = material or Enum.Material.SmoothPlastic
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	for k, v in pairs(props or {}) do
		p[k] = v
	end
	p.Parent = model
	return p
end

local function prompt(parent, action, object, hold, fn)
	local p = Instance.new("ProximityPrompt")
	p.ActionText = action
	p.ObjectText = object
	p.HoldDuration = hold or 0
	p.MaxActivationDistance = 9
	p.RequiresLineOfSight = false
	p.Parent = parent
	p.Triggered:Connect(fn)
	return p
end

local function paint(inst, wall, floor)
	for _, p in ipairs(inst.parts.walls) do
		p.Color = wall.colour
	end
	inst.parts.floor.Color = floor.colour
	inst.parts.floor.Material = floor.material
end

local actions -- forward: sleep, shower, leave

local function buildStudio(origin, name)
	local model = Instance.new("Model")
	model.Name = name
	local function at(x, y, z, ry)
		return origin * CFrame.new(x, y, z) * CFrame.Angles(0, math.rad(ry or 0), 0)
	end
	local walls = {}
	local wallMat = Enum.Material.Plaster
	local floor = part(model, "Floor", Vector3.new(28, 1, 22), at(0, -0.5, 0), C(176, 132, 88), Enum.Material.WoodPlanks)
	part(model, "Ceiling", Vector3.new(28, 1, 22), at(0, 12.5, 0), C(245, 245, 242))
	table.insert(walls, part(model, "WallBack", Vector3.new(30, 14, 1), at(0, 6, -11.5), C(236, 236, 232), wallMat))
	table.insert(walls, part(model, "WallLeft", Vector3.new(1, 14, 22), at(-14.5, 6, 0), C(236, 236, 232), wallMat))
	table.insert(walls, part(model, "WallRight", Vector3.new(1, 14, 22), at(14.5, 6, 0), C(236, 236, 232), wallMat))
	table.insert(walls, part(model, "WallFrontL", Vector3.new(13, 14, 1), at(-8.5, 6, 11.5), C(236, 236, 232), wallMat))
	table.insert(walls, part(model, "WallFrontR", Vector3.new(13, 14, 1), at(8.5, 6, 11.5), C(236, 236, 232), wallMat))
	table.insert(walls, part(model, "Lintel", Vector3.new(4, 5, 1), at(0, 10.5, 11.5), C(236, 236, 232), wallMat))
	-- Window onto a city evening (a lit panel; the real skyline is far below).
	part(model, "WindowView", Vector3.new(10, 5, 0.2), at(0, 6.5, -10.9), C(120, 150, 200), Enum.Material.Neon, { Transparency = 0.15 })
	for _, f in ipairs({ { 0, 9.2, 10.6, 0.4 }, { 0, 3.8, 10.6, 0.4 }, { -5.2, 6.5, 0.4, 5.8 }, { 5.2, 6.5, 0.4, 5.8 } }) do
		part(model, "WindowFrame", Vector3.new(f[3], f[4], 0.4), at(f[1], f[2], -10.8), C(250, 250, 250))
	end
	-- Door out.
	local door = part(model, "Door", Vector3.new(4, 8, 0.5), at(0, 4, 11.2), C(120, 84, 56), Enum.Material.Wood)
	part(model, "Handle", Vector3.new(0.3, 0.3, 0.6), at(1.4, 4, 10.9), C(200, 200, 205), Enum.Material.Metal)
	-- Bed (sleep).
	part(model, "BedFrame", Vector3.new(6, 1.4, 9), at(-10, 0.7, -5.5), C(150, 112, 80), Enum.Material.Wood)
	local mattress = part(model, "Mattress", Vector3.new(5.6, 0.9, 8.4), at(-10, 1.85, -5.5), C(240, 240, 240), Enum.Material.Fabric)
	part(model, "Blanket", Vector3.new(5.8, 0.3, 5), at(-10, 2.4, -3.8), C(70, 100, 150), Enum.Material.Fabric)
	part(model, "Pillow", Vector3.new(4, 0.6, 1.6), at(-10, 2.6, -8.6), C(250, 250, 250), Enum.Material.Fabric)
	part(model, "Nightstand", Vector3.new(2, 2.4, 2), at(-13, 1.2, -9.4), C(150, 112, 80), Enum.Material.Wood)
	-- Shower (back right corner).
	part(model, "ShowerTray", Vector3.new(5, 0.3, 5), at(11.3, 0.15, -8.3), C(240, 242, 245), Enum.Material.Marble)
	part(model, "ShowerGlass", Vector3.new(5, 8, 0.2), at(11.3, 4.3, -5.8), C(200, 230, 240), Enum.Material.Glass, { Transparency = 0.6 })
	part(model, "ShowerGlass2", Vector3.new(0.2, 8, 3), at(8.8, 4.3, -7.3), C(200, 230, 240), Enum.Material.Glass, { Transparency = 0.6 })
	local head = part(model, "ShowerHead", Vector3.new(1.2, 0.3, 1.2), at(12.4, 9, -9.6), C(200, 200, 205), Enum.Material.Metal)
	-- Kitchenette (right wall) and fridge.
	part(model, "Counter", Vector3.new(2.6, 3.4, 8), at(12.7, 1.7, 3), C(235, 235, 230))
	part(model, "Worktop", Vector3.new(2.8, 0.3, 8.2), at(12.6, 3.55, 3), C(60, 60, 66), Enum.Material.Granite)
	part(model, "Sink", Vector3.new(1.6, 0.2, 2), at(12.6, 3.6, 1.5), C(190, 192, 196), Enum.Material.Metal)
	part(model, "Fridge", Vector3.new(2.6, 6.4, 2.6), at(12.7, 3.2, 9), C(225, 228, 232), Enum.Material.Metal)
	-- Desk, chair, rug, plant, light.
	part(model, "Desk", Vector3.new(2.6, 0.4, 5.5), at(-12.6, 3, 5), C(150, 112, 80), Enum.Material.Wood)
	part(model, "DeskLegs", Vector3.new(2.2, 2.8, 5), at(-12.6, 1.4, 5), C(60, 60, 66), Enum.Material.Metal, { Transparency = 0.2 })
	part(model, "Chair", Vector3.new(2, 2, 2), at(-10.4, 1, 5), C(60, 70, 90), Enum.Material.Fabric)
	part(model, "Rug", Vector3.new(9, 0.1, 6), at(-1, 0.05, 1), C(170, 80, 70), Enum.Material.Fabric)
	part(model, "Pot", Vector3.new(1.6, 1.6, 1.6), at(-13, 0.8, 9.6), C(170, 100, 70))
	part(model, "Leaves", Vector3.new(2.6, 2.6, 2.6), at(-13, 2.6, 9.6), C(70, 140, 80), Enum.Material.Grass, { Shape = Enum.PartType.Ball })
	local lamp = part(model, "Lamp", Vector3.new(3, 0.4, 3), at(0, 11.8, 0), C(255, 244, 220), Enum.Material.Neon)
	local light = Instance.new("PointLight")
	light.Range = 30
	light.Brightness = 1.3
	light.Color = C(255, 236, 210)
	light.Shadows = false
	light.Parent = lamp
	for _, p in ipairs(model:GetChildren()) do
		if p:IsA("BasePart") and p.Size.Magnitude < 6 then
			p.CastShadow = false
		end
	end
	return model, { walls = walls, floor = floor, door = door, bed = mattress, shower = head }, at(0, 3, 7, 0)
end

-- Builds (or rebuilds) the placed furniture inside a copy.
local function buildFurniture(inst, items)
	if inst.furniture then
		inst.furniture:Destroy()
		inst.furniture = nil
	end
	local room = roomOf(inst.homeId)
	if not room then
		return
	end
	local model = Instance.new("Model")
	model.Name = "Furniture"
	local lights = 0
	for _, entry in ipairs(items) do
		local item = Furniture.items[entry.f]
		if not item then
			continue
		end
		local lx, lz = HomeGrid.centre(room, item, entry.x, entry.z, entry.r)
		-- r quarter-turns clockwise seen from above (the plan in the phone)
		local base = inst.origin * CFrame.new(lx, 0, lz) * CFrame.Angles(0, -entry.r * math.pi / 2, 0)
		local first = nil
		for _, spec in ipairs(item.parts) do
			local p = Instance.new(spec.seat and "Seat" or "Part")
			p.Name = entry.f
			p.Anchored = true
			p.Size = spec.size
			p.CFrame = base * CFrame.new(spec.at)
			p.Color = spec.colour
			p.Material = spec.neon and Enum.Material.Neon or spec.material or Enum.Material.SmoothPlastic
			p.TopSurface = Enum.SurfaceType.Smooth
			p.BottomSurface = Enum.SurfaceType.Smooth
			if spec.ball then
				p.Shape = Enum.PartType.Ball
			end
			if spec.clear then
				p.Transparency = spec.clear == true and 1 or spec.clear
			end
			if p.Size.Magnitude < 6 then
				p.CastShadow = false
			end
			if spec.light and lights < MAX_LIGHTS then
				lights += 1
				local light = Instance.new("PointLight")
				light.Range = 14
				light.Brightness = 0.9
				light.Color = C(255, 226, 180)
				light.Shadows = false
				light.Parent = p
			end
			p.Parent = model
			first = first or p
		end
		local use = item.use and Furniture.Uses[item.use]
		if use and first then
			prompt(first, use.action, item.name, NeedsConfig.Home.Relax.HoldSeconds, function(p)
				if p == inst.owner then
					actions.use(p, "relax", use.done)
				end
			end)
		end
	end
	model.Parent = inst.model
	inst.furniture = model
end

---------------------------------------------------------------------------
-- Copies
---------------------------------------------------------------------------
local function freeSlot()
	local i = 1
	while usedSlots[i] do
		i += 1
	end
	return i
end

local function release(key)
	local inst = instances[key]
	if not inst then
		return
	end
	instances[key] = nil
	usedSlots[inst.slot] = nil
	if inst.model then
		inst.model:Destroy()
	end
end

local function instanceFor(player, data)
	local key = keyFor(player, data)
	local inst = instances[key]
	if inst then
		return inst, key
	end
	local lease = leaseOf(data)
	local def = Homes.list[lease.home]
	local entrance = Locations.resolve(def.entrance)
	if not entrance then
		return nil
	end
	local slot = freeSlot()
	usedSlots[slot] = key
	local origin = CFrame.new(entrance.position + Vector3.new(0, BASE_Y + slot * STACK, 0))
	local model, parts, spawn = buildStudio(origin, "Home_" .. key)
	inst = { model = model, slot = slot, owner = player, homeId = lease.home, spawn = spawn, parts = parts, origin = origin }
	paint(inst, styleOf(data, lease.home))
	buildFurniture(inst, layoutOf(data, lease.home).items)
	prompt(parts.door, "Leave", "Front door", 0, function(p)
		if p == player then
			actions.leave(p)
		end
	end)
	prompt(parts.bed, "Sleep", "Bed", NeedsConfig.Home.Sleep.HoldSeconds, function(p)
		if p == player then
			actions.use(p, "sleep")
		end
	end)
	prompt(parts.shower, "Shower", "Shower", NeedsConfig.Home.Shower.HoldSeconds, function(p)
		if p == player then
			actions.use(p, "shower")
		end
	end).MaxActivationDistance = 12
	-- Only the person who lives here streams it, and always while it exists.
	pcall(function()
		model.ModelStreamingMode = Enum.ModelStreamingMode.PersistentPerPlayer
	end)
	model.Parent = folder
	pcall(function()
		model:AddPersistentPlayer(player)
	end)
	instances[key] = inst
	return inst, key
end

local function moveTo(player, cframe)
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	if not root then
		return false
	end
	pcall(function()
		player:RequestStreamAroundAsync(cframe.Position, 4)
	end)
	if not (player.Parent and root.Parent) then
		return false
	end
	root.Anchored = true
	character:PivotTo(cframe)
	task.delay(0.6, function()
		if root.Parent then
			root.Anchored = false
		end
	end)
	return true
end

local function enter(player, homeId)
	local data = PlayerData.get(player)
	local lease = leaseOf(data)
	if not lease or lease.home ~= homeId then
		Remotes.notify(player, "Residents only · this isn't your building")
		return
	end
	if inside[player] then
		return
	end
	local inst, key = instanceFor(player, data)
	if not inst then
		Remotes.notify(player, "The door won't open right now, try again")
		return
	end
	inside[player] = key
	inst.emptySince = nil
	if not moveTo(player, inst.spawn) then
		inside[player] = nil
		return
	end
	if not lease.movedIn then
		lease.movedIn = os.time()
		History.first(player, "home", "Moved into " .. lease.name)
		Remotes.notify(player, "🏠 Welcome home · sleep and shower here, and decorate in the phone's Home app")
	end
	Remotes.Push:FireClient(player, { type = "home", inside = true })
end

actions = {}
function actions.leave(player)
	local data = PlayerData.get(player)
	local lease = leaseOf(data)
	inside[player] = nil
	local entrance = lease and Locations.resolve(Homes.list[lease.home].entrance)
	local target = entrance and (entrance.cframe * CFrame.new(0, 3, -4)) or Locations.arrival()
	if target then
		moveTo(player, target)
	end
	Remotes.Push:FireClient(player, { type = "home", inside = false })
end

local USES = {
	sleep = { cfg = NeedsConfig.Home.Sleep, wait = "You're not sleepy yet" },
	shower = { cfg = NeedsConfig.Home.Shower, wait = "You've just showered" },
	relax = { cfg = NeedsConfig.Home.Relax, wait = "You've just had a break: try again in a bit" },
}

function actions.use(player, what, doneText)
	local data = PlayerData.get(player)
	if not data or not inside[player] then
		return
	end
	local cfg = USES[what].cfg
	cooldowns[player] = cooldowns[player] or {}
	local last = cooldowns[player][what]
	if last and os.clock() - last < cfg.CooldownSeconds then
		Remotes.notify(player, USES[what].wait)
		return
	end
	cooldowns[player][what] = os.clock()
	local gains = {}
	for _, k in ipairs(NeedsConfig.order) do
		if cfg[k] then
			gains[k] = cfg[k]
		end
	end
	Needs.add(player, gains)
	if what == "relax" then
		Remotes.notify(player, (doneText or "Had a break") .. " · happiness +" .. cfg.happiness)
	else
		Remotes.notify(player, what == "sleep" and "😴 Slept well · energy +" .. cfg.energy or "🚿 Showered · hygiene +" .. cfg.hygiene)
	end
end

-- The street door: a residents' intercom post at the entrance location.
local function buildEntrance(homeId, def)
	local place = Locations.resolve(def.entrance)
	if not place then
		warn("[Housing] couldn't place the door of " .. homeId)
		return
	end
	local base = place.cframe
	local post = Instance.new("Part")
	post.Name = "Intercom_" .. homeId
	post.Anchored = true
	post.Size = Vector3.new(1, 5, 1)
	post.CFrame = CFrame.new(base.Position + Vector3.new(0, 2.5, 0)) * base.Rotation
	post.Color = C(40, 42, 48)
	post.Material = Enum.Material.Metal
	post.Parent = folder
	local panel = Instance.new("Part")
	panel.Name = "Panel"
	panel.Anchored = true
	panel.CanCollide = false
	panel.Size = Vector3.new(0.8, 1.4, 0.2)
	panel.CFrame = post.CFrame * CFrame.new(0, 1, -0.55)
	panel.Color = C(120, 200, 255)
	panel.Material = Enum.Material.Neon
	panel.Parent = post
	local sign = Instance.new("BillboardGui")
	sign.Size = UDim2.fromOffset(200, 40)
	sign.StudsOffsetWorldSpace = Vector3.new(0, 4.5, 0)
	sign.MaxDistance = 80
	sign.LightInfluence = 0
	sign.Parent = post
	local label = Instance.new("TextLabel")
	label.Size = UDim2.fromScale(1, 1)
	label.BackgroundColor3 = C(20, 22, 28)
	label.BackgroundTransparency = 0.25
	label.TextColor3 = C(255, 255, 255)
	label.Font = Enum.Font.GothamBold
	label.TextScaled = true
	label.Text = "🏠 " .. Locations.resolve(def.entrance).name .. " · residents"
	label.Parent = sign
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, 10)
	corner.Parent = label
	prompt(post, "Go inside", def.name, 0.5, function(player)
		enter(player, homeId)
	end)
end

---------------------------------------------------------------------------
-- Start
---------------------------------------------------------------------------
function Housing.start()
	folder = Instance.new("Folder")
	folder.Name = "Homes"
	folder.Parent = Workspace
	for homeId, def in pairs(Homes.list) do
		local ok, err = pcall(buildEntrance, homeId, def)
		if not ok then
			warn("[Housing] " .. tostring(err))
		end
	end

	-- Switching character or leaving: the copy goes.
	PlayerData.onLeaving(function(player, data)
		if inside[player] then
			inside[player] = nil
		end
		release(keyFor(player, data))
	end)
	Players.PlayerRemoving:Connect(function(player)
		inside[player], cooldowns[player] = nil, nil
		for key, inst in pairs(instances) do
			if inst.owner == player then
				release(key)
			end
		end
	end)

	Router.on("housing.get", function(player)
		local data = PlayerData.get(player)
		local lease = leaseOf(data)
		if not lease then
			return { lease = nil }
		end
		local def = Homes.list[lease.home]
		local entrance = Locations.resolve(def.entrance)
		local station = nil
		if entrance then
			local id = Locations.nearestStation(entrance.position)
			local place = id and Locations.resolve(id)
			station = place and place.name
		end
		local wall, floor = styleOf(data, lease.home)
		local layout = layoutOf(data, lease.home)
		return {
			furniture = data.housing.furniture,
			items = layout.items,
			interior = def.interior,
			maxOwned = FurnitureSettings.MaxOwned,
			maxPlaced = FurnitureSettings.MaxPlaced,
			lease = {
				home = lease.home,
				name = lease.name,
				area = def.area,
				about = def.about,
				rent = lease.rent,
				starter = lease.starter,
				since = lease.since,
				movedIn = lease.movedIn,
				entrance = entrance and entrance.name,
				station = station,
				target = entrance and { x = entrance.position.X, y = entrance.position.Y, z = entrance.position.Z },
			},
			wall = wall.id,
			floor = floor.id,
			inside = inside[player] ~= nil,
		}
	end)

	Router.on("housing.style", function(player, args)
		local data = PlayerData.get(player)
		local lease = leaseOf(data)
		if not lease then
			return nil, "You don't have a home yet"
		end
		if args.wall ~= nil and not (type(args.wall) == "string" and Homes.WallById[args.wall]) then
			return nil, "Unknown colour"
		end
		if args.floor ~= nil and not (type(args.floor) == "string" and Homes.FloorById[args.floor]) then
			return nil, "Unknown floor"
		end
		local wall, floor = styleOf(data, lease.home)
		local saved = layoutOf(data, lease.home) -- keeps the furniture
		saved.wall, saved.floor = args.wall or wall.id, args.floor or floor.id
		local inst = instances[keyFor(player, data)]
		if inst then
			paint(inst, Homes.WallById[saved.wall], Homes.FloorById[saved.floor])
		end
		return { wall = saved.wall, floor = saved.floor }
	end)

	-- Furniture ------------------------------------------------------------
	local function furnitureState(data, lease)
		return { furniture = data.housing.furniture, items = layoutOf(data, lease.home).items }
	end
	local function rebuild(player, data, lease)
		local inst = instances[keyFor(player, data)]
		if inst then
			buildFurniture(inst, layoutOf(data, lease.home).items)
		end
	end
	local function placement(args, item)
		if type(args.x) ~= "number" or type(args.z) ~= "number" or (args.r ~= nil and type(args.r) ~= "number") then
			return nil
		end
		return { f = item, x = args.x, z = args.z, r = args.r or 0 }
	end

	Router.on("housing.buy", function(player, args)
		local id = args.item
		if type(id) ~= "string" or #id > 32 then
			return nil, "Bad request"
		end
		local item = Furniture.items[id]
		if not item then
			return nil, "That isn't sold"
		end
		local data = PlayerData.get(player)
		local lease = leaseOf(data)
		if not lease then
			return nil, "You need a home to deliver it to"
		end
		layoutOf(data, lease.home)
		local owned = data.housing.furniture
		local total = 0
		for _, n in pairs(owned) do
			total += n
		end
		if total >= FurnitureSettings.MaxOwned then
			return nil, "Your home can't hold any more furniture"
		end
		local price = FurnitureSettings.Prices[item.tier]
		local n = (data.housing.orders or 0) + 1
		local ok, err = Economy.charge(player, price, "furniture", item.name, "furn:" .. tostring(data.character.id) .. ":" .. n)
		if not ok then
			return nil, err == "insufficient" and string.format("That's $%d; you don't have enough", price) or "The payment didn't go through"
		end
		data.housing.orders = n
		owned[id] = (owned[id] or 0) + 1
		Notify.send(player, { title = "Delivered: " .. item.name, body = "It's waiting in your home. Place it from Home → Furniture.", app = "home", category = "system" })
		return furnitureState(data, lease)
	end)

	Router.on("housing.place", function(player, args)
		local id = args.item
		if type(id) ~= "string" or not Furniture.items[id] then
			return nil, "Unknown item"
		end
		local data = PlayerData.get(player)
		local lease = leaseOf(data)
		if not lease then
			return nil, "You don't have a home yet"
		end
		local layout = layoutOf(data, lease.home)
		if #layout.items >= FurnitureSettings.MaxPlaced then
			return nil, "That's as much as fits: put something away first"
		end
		if (data.housing.furniture[id] or 0) <= (HomeGrid.counts(layout.items)[id] or 0) then
			return nil, "You don't have another one in storage"
		end
		local entry = placement(args, id)
		if not entry then
			return nil, "Bad request"
		end
		local ok, why = HomeGrid.check(roomOf(lease.home), Furniture.items, layout.items, entry)
		if not ok then
			return nil, why
		end
		table.insert(layout.items, entry)
		rebuild(player, data, lease)
		return furnitureState(data, lease)
	end)

	Router.on("housing.move", function(player, args)
		local data = PlayerData.get(player)
		local lease = leaseOf(data)
		if not lease then
			return nil, "You don't have a home yet"
		end
		local layout = layoutOf(data, lease.home)
		local i = args.i
		if type(i) ~= "number" or not layout.items[i] then
			return nil, "That's not in your home"
		end
		local entry = placement(args, layout.items[i].f)
		if not entry then
			return nil, "Bad request"
		end
		local ok, why = HomeGrid.check(roomOf(lease.home), Furniture.items, layout.items, entry, i)
		if not ok then
			return nil, why
		end
		layout.items[i] = entry
		rebuild(player, data, lease)
		return furnitureState(data, lease)
	end)

	Router.on("housing.store", function(player, args)
		local data = PlayerData.get(player)
		local lease = leaseOf(data)
		if not lease then
			return nil, "You don't have a home yet"
		end
		local layout = layoutOf(data, lease.home)
		local i = args.i
		if type(i) ~= "number" or not layout.items[i] then
			return nil, "That's not in your home"
		end
		table.remove(layout.items, i)
		rebuild(player, data, lease)
		return furnitureState(data, lease)
	end)

	-- Copies nobody's in go after EMPTY_SECONDS; someone who left a copy some
	-- other way (reset, fell) no longer counts as inside.
	task.spawn(function()
		while true do
			task.wait(LOOP)
			local now = os.clock()
			for key, inst in pairs(instances) do
				local owner = inst.owner
				local root = owner.Parent and owner.Character and owner.Character:FindFirstChild("HumanoidRootPart")
				local here = root and (root.Position - inst.origin.Position).Magnitude < 40
				if here then
					inst.emptySince = nil
				else
					if inside[owner] == key then
						inside[owner] = nil
						Remotes.Push:FireClient(owner, { type = "home", inside = false })
					end
					inst.emptySince = inst.emptySince or now
					if now - inst.emptySince > EMPTY_SECONDS then
						release(key)
					end
				end
			end
		end
	end)
end

return Housing
