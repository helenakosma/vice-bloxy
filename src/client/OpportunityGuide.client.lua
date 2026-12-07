-- Guides the active opportunity (Services/Opportunities) in the world: a
-- marker over the place you're headed (name and distance, visible through
-- walls) with a soft light column, and, on a dog walk, the dog trotting at
-- your side. All local presentation: the server decides when a step is done.
--
-- The dog is drawn on this client only for now (other players don't see it);
-- a shared, server-owned pet comes with the pets system.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local player = Players.LocalPlayer
local remotes = ReplicatedStorage:WaitForChild("Remotes")
local Request = remotes:WaitForChild("Request")
local Push = remotes:WaitForChild("Push")

local C = Color3.fromRGB
local active = nil

---------------------------------------------------------------------------
-- The marker
---------------------------------------------------------------------------
local folder = Instance.new("Folder")
folder.Name = "OpportunityGuide"
folder.Parent = Workspace

local anchor = Instance.new("Part")
anchor.Name = "Target"
anchor.Anchored = true
anchor.CanCollide = false
anchor.CanQuery = false
anchor.CanTouch = false
anchor.Transparency = 1
anchor.Size = Vector3.new(1, 1, 1)
anchor.Parent = nil

local column = Instance.new("Part")
column.Name = "Beacon"
column.Anchored = true
column.CanCollide = false
column.CanQuery = false
column.CanTouch = false
column.Material = Enum.Material.Neon
column.Color = C(255, 190, 90)
column.Transparency = 0.75
column.Shape = Enum.PartType.Cylinder
column.Size = Vector3.new(26, 2.4, 2.4)
column.CastShadow = false

local gui = Instance.new("BillboardGui")
gui.Size = UDim2.fromOffset(220, 56)
gui.StudsOffsetWorldSpace = Vector3.new(0, 9, 0)
gui.AlwaysOnTop = true
gui.LightInfluence = 0
gui.MaxDistance = 100000
gui.Parent = anchor
local pill = Instance.new("Frame")
pill.AnchorPoint = Vector2.new(0.5, 0.5)
pill.Position = UDim2.fromScale(0.5, 0.5)
pill.Size = UDim2.fromScale(1, 1)
pill.BackgroundColor3 = C(24, 24, 28)
pill.BackgroundTransparency = 0.15
pill.Parent = gui
Instance.new("UICorner", pill).CornerRadius = UDim.new(0, 14)
local title = Instance.new("TextLabel")
title.BackgroundTransparency = 1
title.Size = UDim2.new(1, -16, 0, 26)
title.Position = UDim2.fromOffset(8, 4)
title.Font = Enum.Font.GothamBold
title.TextScaled = true
title.TextColor3 = C(255, 210, 140)
title.Parent = pill
local sub = Instance.new("TextLabel")
sub.BackgroundTransparency = 1
sub.Size = UDim2.new(1, -16, 0, 20)
sub.Position = UDim2.fromOffset(8, 30)
sub.Font = Enum.Font.GothamMedium
sub.TextScaled = true
sub.TextColor3 = C(235, 235, 235)
sub.Parent = pill

local function targetPos()
	local t = active and active.target
	return t and Vector3.new(t.x, t.y, t.z) or nil
end

local function placeMarker()
	local pos = targetPos()
	if not pos then
		anchor.Parent = nil
		column.Parent = nil
		return
	end
	anchor.CFrame = CFrame.new(pos + Vector3.new(0, 2, 0))
	anchor.Parent = folder
	column.CFrame = CFrame.new(pos + Vector3.new(0, 13, 0)) * CFrame.Angles(0, 0, math.rad(90))
	column.Parent = folder
	title.Text = active.targetName or active.title
end

---------------------------------------------------------------------------
-- The dog (a few smooth shapes; follows at your side)
---------------------------------------------------------------------------
local dog = nil
local function part(model, size, colour, shape, mesh)
	local p = Instance.new("Part")
	p.Anchored = true
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.CastShadow = false
	p.Size = size
	p.Color = colour
	p.Material = Enum.Material.SmoothPlastic
	if shape then
		p.Shape = shape
	end
	if mesh then
		local m = Instance.new("SpecialMesh")
		m.MeshType = mesh
		m.Parent = p
	end
	p.Parent = model
	return p
end

local function makeDog()
	local model = Instance.new("Model")
	model.Name = "Biscuit"
	local fur, dark = C(196, 150, 96), C(120, 84, 54)
	local parts = {
		body = { part(model, Vector3.new(1.2, 1.1, 2.4), fur, nil, Enum.MeshType.Sphere), CFrame.new(0, 1.35, 0) },
		chest = { part(model, Vector3.new(1.1, 1.1, 1.0), fur:Lerp(C(255, 255, 255), 0.4), nil, Enum.MeshType.Sphere), CFrame.new(0, 1.3, -0.9) },
		head = { part(model, Vector3.new(0.95, 0.9, 1.0), fur, nil, Enum.MeshType.Sphere), CFrame.new(0, 2.0, -1.35) },
		snout = { part(model, Vector3.new(0.5, 0.42, 0.6), fur:Lerp(C(255, 255, 255), 0.3), nil, Enum.MeshType.Sphere), CFrame.new(0, 1.85, -1.85) },
		nose = { part(model, Vector3.new(0.2, 0.16, 0.16), C(30, 24, 22), Enum.PartType.Ball), CFrame.new(0, 1.92, -2.14) },
		earL = { part(model, Vector3.new(0.18, 0.55, 0.35), dark, nil, Enum.MeshType.Sphere), CFrame.new(-0.42, 2.05, -1.25) * CFrame.Angles(0, 0, math.rad(18)) },
		earR = { part(model, Vector3.new(0.18, 0.55, 0.35), dark, nil, Enum.MeshType.Sphere), CFrame.new(0.42, 2.05, -1.25) * CFrame.Angles(0, 0, math.rad(-18)) },
		tail = { part(model, Vector3.new(0.18, 0.18, 0.9), fur, nil, Enum.MeshType.Sphere), CFrame.new(0, 1.75, 1.3) * CFrame.Angles(math.rad(35), 0, 0) },
		collar = { part(model, Vector3.new(0.1, 0.82, 0.82), C(200, 40, 50), Enum.PartType.Cylinder), CFrame.new(0, 1.7, -1.05) * CFrame.Angles(math.rad(70), 0, math.rad(90)) },
	}
	local legs = {}
	for i, off in ipairs({ { -0.38, -0.75 }, { 0.38, -0.75 }, { -0.38, 0.8 }, { 0.38, 0.8 } }) do
		local leg = part(model, Vector3.new(0.3, 0.95, 0.3), fur, nil, Enum.MeshType.Sphere)
		legs[i] = { leg, Vector3.new(off[1], 0.5, off[2]) }
	end
	model.Parent = folder
	return { model = model, parts = parts, legs = legs, cf = nil, t = 0 }
end

local function updateDog(dt)
	local want = active and active.companion == "dog"
	if not want then
		if dog then
			dog.model:Destroy()
			dog = nil
		end
		return
	end
	local char = player.Character
	local root = char and char:FindFirstChild("HumanoidRootPart")
	if not root then
		return
	end
	if not dog then
		dog = makeDog()
	end
	-- a spot beside and a little behind you, on the ground
	local side = root.CFrame * CFrame.new(2.4, 0, 1.2)
	local ground = side.Position - Vector3.new(0, 3, 0)
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = { char, folder }
	local hit = Workspace:Raycast(side.Position + Vector3.new(0, 2, 0), Vector3.new(0, -12, 0), params)
	if hit then
		ground = hit.Position
	end
	local goal = CFrame.lookAt(ground, ground + root.CFrame.LookVector * Vector3.new(1, 0, 1))
	if not dog.cf or (dog.cf.Position - goal.Position).Magnitude > 40 then
		dog.cf = goal
	end
	local prev = dog.cf.Position
	dog.cf = dog.cf:Lerp(goal, math.clamp(dt * 6, 0, 1))
	local speed = (dog.cf.Position - prev).Magnitude / math.max(dt, 1e-3)
	dog.t += dt * (2 + speed * 0.8)
	local bob = math.sin(dog.t * 2) * math.min(speed, 12) * 0.006
	for _, p in pairs(dog.parts) do
		p[1].CFrame = dog.cf * CFrame.new(0, bob, 0) * p[2]
	end
	for i, l in ipairs(dog.legs) do
		local swing = math.sin(dog.t * 2 + (i % 2) * math.pi) * math.min(speed, 12) * 0.05
		l[1].CFrame = dog.cf * CFrame.new(l[2]) * CFrame.Angles(swing, 0, 0)
	end
	dog.parts.tail[1].CFrame = dog.cf * CFrame.new(0, 1.75, 1.3) * CFrame.Angles(math.rad(35), math.sin(dog.t * 5) * 0.6, 0)
end

---------------------------------------------------------------------------
-- Wiring
---------------------------------------------------------------------------
local function set(summary)
	active = summary
	placeMarker()
end

Push.OnClientEvent:Connect(function(msg)
	if type(msg) == "table" and msg.type == "opp" then
		set(msg.active)
	end
end)

task.spawn(function()
	local ok, r = pcall(function()
		return Request:InvokeServer("opps.get", {})
	end)
	if ok and type(r) == "table" and r.ok then
		set(r.active)
	end
end)

local acc = 0
RunService.RenderStepped:Connect(function(dt)
	updateDog(dt)
	acc += dt
	if acc < 0.25 then
		return
	end
	acc = 0
	local pos = targetPos()
	if pos and anchor.Parent then
		local char = player.Character
		local root = char and char:FindFirstChild("HumanoidRootPart")
		-- Flat walking metres (0.28 m a stud, as the subway guide): a home's
		-- interior sits high above the street, and its height isn't a walk.
		local d = root and (Vector2.new(root.Position.X, root.Position.Z) - Vector2.new(pos.X, pos.Z)).Magnitude * 0.28
		local line = active.text or ""
		if d then
			line = string.format("%d m · %s", math.floor(d), line)
		end
		if active.stayLeft then
			line = string.format("%d s to go · stay here", active.stayLeft)
		end
		sub.Text = line
	end
end)
