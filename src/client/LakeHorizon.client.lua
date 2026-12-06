-- Lake Ontario to the horizon, cheaply (docs/WATERFRONT_DESIGN.md). The lake near
-- the city is terrain water (World/Waterfront), but terrain only streams in close
-- to the player. Past that, this script lays flat water-coloured planes just
-- under the water line, everywhere south of the dockwall except a square around
-- the player where the real terrain water is. At most four local parts (never
-- replicated), moved only when the player has travelled a fair way.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Regions = require(Shared:WaitForChild("Regions"))
local Config = require(Shared:WaitForChild("Config"))

-- Only once the world is built, and not while the legacy south (with its own
-- water) is: the attribute is set by the server's world build.
local ready = ReplicatedStorage:WaitForChild("WorldReady")
while not ready.Value do
	ready.Changed:Wait()
end
if ReplicatedStorage:GetAttribute("LegacySouth") == true then
	return
end

local player = Players.LocalPlayer
local MAX = 2048
local H = Regions.HORIZON
local LAKE = { minX = -H, maxX = H, minZ = Regions.PROMENADE_Z, maxZ = H }
local TERRAIN = Regions.LAKE_TERRAIN
local Y = Regions.WATER_Y - 0.25 -- just under the terrain water's surface: no flicker where both exist
local MOVE = 128 -- studs the player moves before the planes are redone

-- Half-size of the square left to the real terrain water: a bit inside the
-- streaming radius, so terrain normally fills it.
local function holeHalf()
	local ok, r = pcall(function()
		return Workspace.StreamingTargetRadius
	end)
	if ok and type(r) == "number" and r > 0 then
		return math.clamp(r * 0.85, 256, 1800)
	end
	return 900
end

local folder = Instance.new("Folder")
folder.Name = "LakeHorizon"
folder.Parent = Workspace

local planes = {}
local function plane(i)
	local p = planes[i]
	if not p then
		p = Instance.new("Part")
		p.Name = "Horizon" .. i
		p.Anchored = true
		p.CanCollide = false
		p.CanQuery = false
		p.CanTouch = false
		p.CastShadow = false
		p.Material = Enum.Material.SmoothPlastic
		p.Color = Config.Water.HorizonColor
		p.Reflectance = 0.15
		local mesh = Instance.new("SpecialMesh")
		mesh.MeshType = Enum.MeshType.Brick
		mesh.Parent = p
		p.Parent = folder
		planes[i] = p
	end
	return p
end

-- A plane over [minX, maxX] x [minZ, maxZ]; parts can't be bigger than 2048
-- studs, so the mesh scales it up to size.
local function place(i, minX, maxX, minZ, maxZ)
	local p = plane(i)
	local w, d = maxX - minX, maxZ - minZ
	if w < 1 or d < 1 then
		p.Transparency = 1
		return
	end
	p.Transparency = 0
	local size = Vector3.new(math.min(w, MAX), 0.2, math.min(d, MAX))
	p.Size = size
	p.Mesh.Scale = Vector3.new(w / size.X, 1, d / size.Z)
	p.CFrame = CFrame.new((minX + maxX) / 2, Y - 0.1, (minZ + maxZ) / 2)
end

local function update(centre)
	local r = holeHalf()
	-- The part of the lake that terrain covers near the player...
	local k = {
		minX = math.max(centre.X - r, TERRAIN.minX),
		maxX = math.min(centre.X + r, TERRAIN.maxX),
		minZ = math.max(centre.Z - r, TERRAIN.minZ),
		maxZ = math.min(centre.Z + r, TERRAIN.maxZ),
	}
	if k.minX >= k.maxX or k.minZ >= k.maxZ then
		-- ...none: one plane over the whole lake.
		place(1, LAKE.minX, LAKE.maxX, LAKE.minZ, LAKE.maxZ)
		for i = 2, 4 do
			place(i, 0, 0, 0, 0)
		end
		return
	end
	-- ...else four planes around it.
	place(1, LAKE.minX, LAKE.maxX, LAKE.minZ, k.minZ)
	place(2, LAKE.minX, LAKE.maxX, k.maxZ, LAKE.maxZ)
	place(3, LAKE.minX, k.minX, k.minZ, k.maxZ)
	place(4, k.maxX, LAKE.maxX, k.minZ, k.maxZ)
end

local last = nil
while true do
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	local at = root and root.Position or (Workspace.CurrentCamera and Workspace.CurrentCamera.CFrame.Position)
	if at then
		local snapped = Vector3.new(math.floor(at.X / MOVE + 0.5) * MOVE, 0, math.floor(at.Z / MOVE + 0.5) * MOVE)
		if not last or (snapped - last).Magnitude >= MOVE then
			last = snapped
			update(snapped)
		end
	end
	task.wait(1)
end
