-- Homes (Catalog/Homes): where each character lives, and the inside of it.
--
--   * Every character gets a rent-free starter home when they're made
--     (Housing.assignStarter, from their background). It's theirs for good: the
--     safety net no money trouble can take away.
--   * The front door is in the city, at the home's entrance location id (a
--     residents' intercom post Housing puts there). Only people who live there
--     can go in.
--   * Suite doors (homes with suiteDoors = true, e.g. the TMU residence): the
--     building tags each suite door part "HomeDoor" (attributes HomeId, Suite,
--     FloorY; its Front face looks into the corridor). Each character gets a
--     stable suite (HomeGrid.suiteFor: a hash of the character's key over the
--     sorted suite names) and only that door lets them in; leaving puts them
--     back in the corridor in front of it. No intercom post is built while
--     such doors exist (it's the fallback if none are tagged at start).
--   * Residence lifts ("HomeLift" call panels, World/Campus): residents ride up
--     from the street lobby to the suites floor; anyone rides down.
--   * Inside is instanced: each occupied home gets its own copy of the
--     interior, built when someone goes in and removed shortly after they've
--     left. Copies are stacked high above the building's own street position
--     (so the minimap still shows you "at home"), one slot each.
--   * At home: sleep (energy) and shower (hygiene) through Services/Needs, and
--     decorate (walls, floor, bedding, lights, trim colour, posters; saved per
--     home in housing.layouts, all optional). The room is Services/HomeRoom.
--   * Furniture (Catalog/Furniture): ordered from the phone and delivered to
--     your storage at once (charged with a transaction id per order), then
--     placed on the room's grid (Shared/HomeGrid checks every placement).
--     Placing works from anywhere; the copy rebuilds its furniture if it
--     exists. Seats sit you down; a TV, record player or bookshelf relaxes
--     you (Needs.Home.Relax).
--   * One loop (every LOOP seconds) visits only the copies that exist.
--
-- Profile: housing.lease = { home, name, since, rent, starter, movedIn? },
--          housing.layouts[homeId] = { wall, floor, bedding?, lights?, accent?,
--                                      posters? = { id or "" x3 },
--                                      items = { { f, x, z, r } } },
--          housing.furniture = { [itemId] = owned count }, housing.orders = n
-- Router: "housing.get",
--         "housing.style" { wall?, floor?, bedding?, lights?, accent?,
--                           slot? + poster? (id, or "" to take it down) },
--         "housing.buy" { item }, "housing.place" { item, x, z, r },
--         "housing.move" { i, x, z, r }, "housing.store" { i }.
local CollectionService = game:GetService("CollectionService")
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
local HomeRoom = require(script.Parent.HomeRoom)

local Housing = {}

local BASE_Y = 1600 -- first copy's floor, above the building's street position
local STACK = 30 -- studs between stacked copies
local LOOP = 5
local EMPTY_SECONDS = 20 -- a copy nobody's in is removed after this
local MAX_LIGHTS = 4 -- lamps beyond this glow without casting light
local DOOR_TAG = "HomeDoor"
local DOOR_REACH = 14 -- studs from a suite door you can be to use it
local STYLE_GAP = 0.2 -- seconds between decorating changes per player

local folder = nil
local instances = {} -- key -> { model, slot, owner, homeId, spawn, parts }
local usedSlots = {} -- slot -> key
local inside = {} -- player -> key
local cooldowns = {} -- player -> { sleep = t, shower = t, style = t }
-- Suite doors: homeId -> suite -> { part (nil while unloaded), cframe, size, floorY }.
-- Kept after a door part goes (e.g. unloaded) so suites stay stable.
local suites = {}
local suiteNames = {} -- homeId -> sorted suite names (rebuilt when a suite is added)
local posts = {} -- homeId -> fallback intercom post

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

-- The decor in a saved layout, every field checked (old saves have none).
local function decorOf(data, homeId)
	local def = Homes.list[homeId]
	local saved = data.housing.layouts[homeId]
	local d = Homes.DecorDefaults
	local style = def.style
	local function pick(map, field)
		return (saved and map[saved[field]]) or map[style[field]] or map[d[field]]
	end
	local posters = HomeGrid.posters(saved and saved.posters, Homes.PosterById, #Homes.PosterSlots)
	local defs = {}
	for i, id in ipairs(posters) do
		defs[i] = Homes.PosterById[id] or false
	end
	return {
		bedding = pick(Homes.BeddingById, "bedding"),
		lights = pick(Homes.LightsById, "lights"),
		accent = pick(Homes.AccentById, "accent"),
		posters = defs,
		posterIds = posters,
	}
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
-- The interior: Services/HomeRoom builds it (the "studio" grid in HomeGrid)
---------------------------------------------------------------------------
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
	HomeRoom.paint(inst.parts, wall, floor)
end

local actions -- forward: sleep, shower, leave

---------------------------------------------------------------------------
-- Suites (homes with suiteDoors)
---------------------------------------------------------------------------
local function sortedSuites(homeId)
	local list = suiteNames[homeId]
	if not list then
		list = {}
		for name in pairs(suites[homeId] or {}) do
			table.insert(list, name)
		end
		HomeGrid.sortSuites(list)
		suiteNames[homeId] = list
	end
	return list
end

-- This character's suite in a suite-door home (nil if it has none, or no doors yet).
local function suiteOf(player, data, homeId)
	local def = Homes.list[homeId]
	if not (def and def.suiteDoors) then
		return nil
	end
	return HomeGrid.suiteFor(keyFor(player, data), sortedSuites(homeId))
end

-- Where you stand after leaving through a suite door: in the corridor, 3
-- studs out from its Front face, at FloorY + 3, facing away from the door.
local function outsideDoor(info)
	local look = info.cframe.LookVector
	local flat = Vector3.new(look.X, 0, look.Z)
	flat = flat.Magnitude > 0.01 and flat.Unit or Vector3.new(0, 0, -1)
	local p = info.cframe.Position + flat * (info.size.Z / 2 + 3)
	p = Vector3.new(p.X, info.floorY + 3, p.Z)
	return CFrame.lookAt(p, p + flat)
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
	local model, parts, spawn = HomeRoom.build(origin, "Home_" .. key, { suite = suiteOf(player, data, lease.home) })
	inst = { model = model, slot = slot, owner = player, homeId = lease.home, spawn = spawn, parts = parts, origin = origin }
	paint(inst, styleOf(data, lease.home))
	HomeRoom.decorate(model, parts, decorOf(data, lease.home))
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

-- Moves a character, held in place for a moment so the floor streams in.
-- waitFloor: hold until there's something solid under them (up to 3 s), for
-- floors that may be built on demand (a residence corridor).
local function moveTo(player, cframe, waitFloor)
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
	task.spawn(function()
		task.wait(0.6)
		if waitFloor then
			local params = RaycastParams.new()
			params.FilterType = Enum.RaycastFilterType.Exclude
			params.FilterDescendantsInstances = { character }
			local deadline = os.clock() + 2.4
			while root.Parent and os.clock() < deadline and not Workspace:Raycast(cframe.Position, Vector3.new(0, -8, 0), params) do
				task.wait(0.2)
			end
		end
		if root.Parent then
			root.Anchored = false
		end
	end)
	return true
end

-- door: the suite door used (suite-door homes), or nil for the intercom.
local function enter(player, homeId, door)
	local data = PlayerData.get(player)
	local lease = leaseOf(data)
	if not lease or lease.home ~= homeId then
		Remotes.notify(player, door and "Residents only" or "Residents only · this isn't your building")
		return
	end
	if inside[player] then
		return
	end
	if door then
		local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
		if not (root and door.part and door.part.Parent and (root.Position - door.part.Position).Magnitude <= DOOR_REACH) then
			return
		end
		local mine = suiteOf(player, data, homeId)
		if mine ~= door.suite then
			Remotes.notify(player, string.format("That's suite %s · yours is %s", door.suite, tostring(mine)))
			return
		end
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
	-- Suite-door homes: back out into the corridor in front of your own door.
	local mine = lease and data and suiteOf(player, data, lease.home)
	local info = mine and suites[lease.home][mine]
	if info then
		moveTo(player, outsideDoor(info), true)
		Remotes.Push:FireClient(player, { type = "home", inside = false })
		return
	end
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
	posts[homeId] = post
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

-- A suite door the building tagged "HomeDoor": remember it, put the prompt on
-- it, and drop the fallback intercom. Called again when a door is rebuilt.
local pendingDoors = {} -- part -> attribute listener, until its attributes are set
local function registerDoor(part)
	if not part:IsA("BasePart") then
		return
	end
	local homeId, suite, floorY = part:GetAttribute("HomeId"), part:GetAttribute("Suite"), part:GetAttribute("FloorY")
	if type(suite) == "number" then
		suite = tostring(suite)
	end
	local def = type(homeId) == "string" and Homes.list[homeId]
	if not (def and def.suiteDoors and type(suite) == "string" and #suite > 0 and #suite <= 16) then
		-- attributes may be set just after the tag: try again when they change
		if not pendingDoors[part] then
			pendingDoors[part] = part.AttributeChanged:Connect(function()
				local c = pendingDoors[part]
				if c then
					pendingDoors[part] = nil
					c:Disconnect()
				end
				registerDoor(part)
			end)
		end
		return
	end
	local conn = pendingDoors[part]
	if conn then
		pendingDoors[part] = nil
		conn:Disconnect()
	end
	if type(floorY) ~= "number" then
		floorY = part.Position.Y - part.Size.Y / 2
	end
	suites[homeId] = suites[homeId] or {}
	local info = suites[homeId][suite]
	if not info then
		info = {}
		suites[homeId][suite] = info
		suiteNames[homeId] = nil -- re-sort
	end
	info.part, info.cframe, info.size, info.floorY = part, part.CFrame, part.Size, floorY
	if posts[homeId] then
		posts[homeId]:Destroy()
		posts[homeId] = nil
	end
	if not part:FindFirstChild("SuiteDoorPrompt") then
		local p = prompt(part, "Go inside", "Suite " .. suite, 0.3, function(player)
			enter(player, homeId, { suite = suite, part = part })
		end)
		p.Name = "SuiteDoorPrompt"
		p.MaxActivationDistance = 8
	end
end

local function unregisterDoor(part)
	local conn = pendingDoors[part]
	if conn then
		pendingDoors[part] = nil
		conn:Disconnect()
	end
	local homeId, suite = part:GetAttribute("HomeId"), part:GetAttribute("Suite")
	local info = suites[homeId] and suites[homeId][tostring(suite)]
	if info and info.part == part then
		info.part = nil -- keep the suite and where its door was
	end
end

-- Residence lifts: call panels the building tagged "HomeLift" (attributes
-- HomeId, Level = "street" or "suites", FloorY; the Front face looks into the
-- room the lift opens onto). Going up from the street is for that home's
-- residents only; going down is for anyone. Players land 4 studs in front of
-- the other panel.
local LIFT_TAG = "HomeLift"
local LIFT_GAP = 2 -- seconds between rides per player
local lifts = {} -- homeId -> level -> panel part

local function registerLift(part)
	if not part:IsA("BasePart") then
		return
	end
	local homeId, level = part:GetAttribute("HomeId"), part:GetAttribute("Level")
	if not (type(homeId) == "string" and Homes.list[homeId] and (level == "street" or level == "suites")) then
		return
	end
	lifts[homeId] = lifts[homeId] or {}
	lifts[homeId][level] = part
	if part:FindFirstChild("LiftPrompt") then
		return
	end
	local up = level == "street"
	local p = prompt(part, up and "Up to the suites" or "Down to the lobby", "Lift", 0.3, function(player)
		if inside[player] then
			return
		end
		if up then
			local lease = leaseOf(PlayerData.get(player))
			if not lease or lease.home ~= homeId then
				Remotes.notify(player, "Residents only")
				return
			end
		end
		cooldowns[player] = cooldowns[player] or {}
		local last = cooldowns[player].lift
		if last and os.clock() - last < LIFT_GAP then
			return
		end
		local character = player.Character
		local root = character and character:FindFirstChild("HumanoidRootPart")
		if not root or (root.Position - part.Position).Magnitude > 12 then
			return
		end
		local other = lifts[homeId][up and "suites" or "street"]
		if not (other and other.Parent) then
			Remotes.notify(player, "The lift isn't working right now")
			return
		end
		cooldowns[player].lift = os.clock()
		local floorY = other:GetAttribute("FloorY")
		if type(floorY) ~= "number" then
			floorY = other.Position.Y - 4
		end
		local look = other.CFrame.LookVector
		local out = Vector3.new(look.X, 0, look.Z).Unit
		local pos = Vector3.new(other.Position.X, floorY + 3, other.Position.Z) + out * 4
		moveTo(player, CFrame.lookAt(pos, pos + out), true)
	end)
	p.Name = "LiftPrompt"
	p.MaxActivationDistance = 7
end

local function unregisterLift(part)
	local homeId, level = part:GetAttribute("HomeId"), part:GetAttribute("Level")
	if lifts[homeId] and lifts[homeId][level] == part then
		lifts[homeId][level] = nil
	end
end

---------------------------------------------------------------------------
-- Start
---------------------------------------------------------------------------
function Housing.start()
	folder = Instance.new("Folder")
	folder.Name = "Homes"
	folder.Parent = Workspace
	-- Suite doors first: a suite-door home with doors already tagged gets no
	-- intercom post; later doors (built on demand) are picked up as they come.
	CollectionService:GetInstanceAddedSignal(DOOR_TAG):Connect(registerDoor)
	CollectionService:GetInstanceRemovedSignal(DOOR_TAG):Connect(unregisterDoor)
	for _, part in ipairs(CollectionService:GetTagged(DOOR_TAG)) do
		registerDoor(part)
	end
	CollectionService:GetInstanceAddedSignal(LIFT_TAG):Connect(registerLift)
	CollectionService:GetInstanceRemovedSignal(LIFT_TAG):Connect(unregisterLift)
	for _, part in ipairs(CollectionService:GetTagged(LIFT_TAG)) do
		registerLift(part)
	end
	for homeId, def in pairs(Homes.list) do
		if not (def.suiteDoors and suites[homeId] and next(suites[homeId])) then
			local ok, err = pcall(buildEntrance, homeId, def)
			if not ok then
				warn("[Housing] " .. tostring(err))
			end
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
		local decor = decorOf(data, lease.home)
		-- Suite-door homes: your suite, and its door as the way-finding target.
		local suite = suiteOf(player, data, lease.home)
		local door = suite and suites[lease.home][suite]
		local target = door and door.cframe.Position or (entrance and entrance.position)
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
				target = target and { x = target.X, y = target.Y, z = target.Z },
				suiteDoors = def.suiteDoors == true,
			},
			suite = suite,
			wall = wall.id,
			floor = floor.id,
			bedding = decor.bedding.id,
			lights = decor.lights.id,
			accent = decor.accent.id,
			posters = decor.posterIds,
			inside = inside[player] ~= nil,
		}
	end)

	-- Decorating. Every field is checked against Catalog/Homes (HomeGrid.checkStyle);
	-- changes are saved in the home's layout and shown live in its copy.
	Router.on("housing.style", function(player, args)
		local data = PlayerData.get(player)
		local lease = leaseOf(data)
		if not lease then
			return nil, "You don't have a home yet"
		end
		local change, why = HomeGrid.checkStyle(args, Homes.StyleChoices)
		if not change then
			return nil, why
		end
		cooldowns[player] = cooldowns[player] or {}
		local last = cooldowns[player].style
		if last and os.clock() - last < STYLE_GAP then
			return nil, "Slow down a little"
		end
		cooldowns[player].style = os.clock()
		local wall, floor = styleOf(data, lease.home)
		local saved = layoutOf(data, lease.home) -- keeps the furniture
		saved.wall, saved.floor = change.wall or wall.id, change.floor or floor.id
		for _, field in ipairs({ "bedding", "lights", "accent" }) do
			if change[field] then
				saved[field] = change[field]
			end
		end
		if change.slot then
			local posters = HomeGrid.posters(saved.posters, Homes.PosterById, #Homes.PosterSlots)
			posters[change.slot] = change.poster
			saved.posters = posters
		end
		local inst = instances[keyFor(player, data)]
		if inst then
			if change.wall or change.floor then
				paint(inst, Homes.WallById[saved.wall], Homes.FloorById[saved.floor])
			end
			if change.bedding or change.lights or change.accent or change.slot then
				HomeRoom.decorate(inst.model, inst.parts, decorOf(data, lease.home))
			end
		end
		local decor = decorOf(data, lease.home)
		return {
			wall = saved.wall,
			floor = saved.floor,
			bedding = decor.bedding.id,
			lights = decor.lights.id,
			accent = decor.accent.id,
			posters = decor.posterIds,
		}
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
