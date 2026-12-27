-- Builds the world and returns spawn points for players and cars.
--
-- Each district is a module in World/Districts with:
--   name    : folder name under Workspace.City
--   bounds  : { minX, maxX, minZ, maxZ } in studs (north is -Z)
--   budget  : part budget; going over prints a warning
--   layout(ctx)          : claim land and lay out roads (no buildings yet)
--   build(ctx) -> result : buildings, props, etc. result = { carSpawns, jobCFrame? }
-- Every district lays out first, so later roads (bridges, extensions) are known
-- before anything is built next to them.
local Workspace = game:GetService("Workspace")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Util = require(script.Util)
local Atmosphere = require(script.Atmosphere)
local Highways = require(script.Highways)
local Buildings = require(script.Buildings)
local Transit = require(script.Transit)
local Layout = require(script.Layout)
local TorontoLayout = require(script.TorontoLayout)
local Waterfront = require(script.Waterfront)
local Regions = require(ReplicatedStorage.Shared.Regions)

local World = {}

local SEED = 1986

-- Order matters: later districts connect to roads from earlier ones. Each one's
-- random seed comes from its fixed `seed` slot, not its place in the list, so
-- switching a district off (Layout.LEGACY_SOUTH_ACTIVE, VICE_BEACH_ACTIVE)
-- changes nothing about how the others are generated.
local ALL_DISTRICTS = {
	{ module = require(script.Districts.Downtown), seed = 0, active = Layout.LEGACY_SOUTH_ACTIVE },
	{ module = require(script.Districts.Toronto), seed = 1, active = true },
	{ module = require(script.Districts.Industrial), seed = 2, active = Layout.LEGACY_SOUTH_ACTIVE },
	{ module = require(script.Districts.Suburbs), seed = 3, active = Layout.LEGACY_SOUTH_ACTIVE },
	-- Vice Beach (Miami-inspired) is inactive while the game is Toronto-only.
	{ module = require(script.Districts.ViceBeach), seed = 4, active = Layout.VICE_BEACH_ACTIVE },
	-- Harbourfront's promenade and beaches, the shoreline and Lake Ontario. It
	-- builds where the legacy south's harbour channel and bridges were.
	{ module = Waterfront, seed = 5, active = not Layout.LEGACY_SOUTH_ACTIVE },
}
local DISTRICTS, SEEDS = {}, {}
for _, entry in ipairs(ALL_DISTRICTS) do
	if entry.active then
		table.insert(DISTRICTS, entry.module)
		table.insert(SEEDS, entry.seed)
	end
end

local function makeFolder(parent, name)
	local f = Instance.new("Folder")
	f.Name = name
	f.Parent = parent
	return f
end

-- Water everywhere, tiled because parts can't exceed 2048 studs. The water is
-- registered now and built with the land (so stairwells can cut through it); the
-- riverbed sits deep, below the subway tunnels.
local function buildWater(folder)
	local tile = 2000
	for x = -8000, 6000, tile do
		for z = -13000, 3000, tile do
			Util.waterBox(folder, Vector3.new(x - tile / 2, -3, z - tile / 2), Vector3.new(x + tile / 2, -2, z + tile / 2))
			local bed = Util.solid(folder, Vector3.new(tile, 2, tile), CFrame.new(x, -63, z), Color3.fromRGB(40, 38, 34), Enum.Material.Mud)
			bed.CastShadow = false
		end
	end
end

local function reportDistrict(folder, name, budget, started)
	local count = Util.partCounts[name]
	folder:SetAttribute("PartCount", count)
	folder:SetAttribute("PartBudget", budget)
	print(string.format("[World] %s: %d parts (budget %d) in %.1fs", name, count, budget or 0, os.clock() - started))
	if budget and count > budget then
		warn(string.format("[World] %s is over its part budget by %d", name, count - budget))
	end
end

function World.build(Cars)
	for _, child in ipairs(Workspace:GetChildren()) do
		if child.Name == "Baseplate" or child:IsA("SpawnLocation") then
			child:Destroy()
		end
	end
	Atmosphere.apply()
	-- Clients name places from Shared/Regions only once the legacy south is gone.
	ReplicatedStorage:SetAttribute("LegacySouth", Layout.LEGACY_SOUTH_ACTIVE)

	local root = makeFolder(Workspace, "City")
	local shared = makeFolder(root, "Shared")
	Util.beginDistrict("Shared")
	local buildStart = os.clock()
	-- The legacy south sat in a sea of glass water tiles; the mainland has Lake
	-- Ontario to the south instead (terrain water, built by World/Waterfront).
	if Layout.LEGACY_SOUTH_ACTIVE then
		buildWater(shared)
	end
	-- The shared region registry must agree with the map it describes.
	local mainland = Regions.get("mainland").bounds
	local tb = TorontoLayout.BOUNDS
	if mainland.minX ~= tb.minX or mainland.maxX ~= tb.maxX or mainland.minZ ~= tb.minZ or mainland.maxZ ~= tb.maxZ then
		warn(string.format("[World] Shared/Regions mainland (%d..%d, %d..%d) doesn't match TorontoLayout.BOUNDS (%d..%d, %d..%d)",
			mainland.minX, mainland.maxX, mainland.minZ, mainland.maxZ, tb.minX, tb.maxX, tb.minZ, tb.maxZ))
	end

	local spawnCF = nil
	local function setSpawn(cframe)
		if spawnCF then
			return -- the first district to offer a spawn keeps it
		end
		spawnCF = cframe
		local spawn = Instance.new("SpawnLocation")
		spawn.Name = "Spawn"
		spawn.Anchored = true
		spawn.Size = Vector3.new(6, 1, 6)
		spawn.CFrame = cframe
		spawn.Transparency = 1
		spawn.CanCollide = false
		spawn.Neutral = true
		spawn.Duration = 0
		spawn.Parent = Workspace
	end

	-- 1. Layout: land and roads for every district, then the highways.
	local sharedState = {}
	local contexts = {}
	for i, district in ipairs(DISTRICTS) do
		Util.beginDistrict(district.name)
		local ctx = {
			folder = makeFolder(root, district.name),
			rng = Random.new(SEED + SEEDS[i] * 1000),
			Cars = Cars,
			makeFolder = makeFolder,
			setSpawn = setSpawn,
			shared = sharedState,
			started = os.clock(),
		}
		contexts[i] = ctx
		district.layout(ctx)
	end
	Util.beginDistrict("Highways")
	local highwayStart = os.clock()
	Highways.layout(sharedState)
	Util.beginDistrict("Transit")
	local transitStart = os.clock()
	Transit.layout(sharedState)
	-- Now that all underground space is known, build the land and water.
	Util.beginDistrict("Shared")
	Util.buildGround()

	-- No district offered a spawn (the legacy Downtown used to): put one at Yonge &
	-- Dundas. Main moves it to the arrival place (Catalog/Locations) anyway.
	if not spawnCF then
		local s = TorontoLayout.SANKOFA
		setSpawn(CFrame.new((s.minX + s.maxX) / 2, Util.WALK_TOP + 0.5, (s.minZ + s.maxZ) / 2))
	end

	-- 2. Build: buildings and props per district, then highways and the skyline.
	local info = { carSpawns = {}, jobCFrame = nil }
	for i, district in ipairs(DISTRICTS) do
		Util.beginDistrict(district.name)
		local ctx = contexts[i]
		-- One district failing must never stop the rest of the city (or the subway) from building.
		local ok, built = pcall(district.build, ctx)
		if not ok then
			warn("[World] " .. district.name .. " failed to build: " .. tostring(built))
		end
		local result = (ok and built) or {}
		for _, carSpawn in ipairs(result.carSpawns or {}) do
			table.insert(info.carSpawns, carSpawn)
		end
		info.jobCFrame = info.jobCFrame or result.jobCFrame
		reportDistrict(ctx.folder, district.name, district.budget, ctx.started)
	end

	Util.beginDistrict("Highways")
	local highways = makeFolder(root, "Highways")
	Highways.build(highways)
	Util.beginDistrict("Transit")
	local transitFolder = makeFolder(root, "Transit")
	local transitInfo = Transit.build(transitFolder)
	reportDistrict(transitFolder, "Transit", 70000, transitStart)
	info.safeZones = transitInfo.safeZones
	-- The Eaton Centre's concourse is underground too.
	for _, zone in ipairs(require(script.EatonCentre).safeZones) do
		table.insert(info.safeZones, zone)
	end
	reportDistrict(highways, "Highways", 6000, highwayStart)

	Util.beginDistrict("Shared")
	Buildings.background(makeFolder(shared, "Skyline"), Random.new(SEED - 1))

	-- Map data for the minimap (the legacy south extension's stations too, while
	-- that is built; Line 1 otherwise ends at Union).
	require(script.Minimap).publish(Layout.LEGACY_SOUTH_ACTIVE and {
		{ "HARBOUR", 100, -560 },
		{ "CENTRAL", 100, 0 },
		{ "PORTLANDS", 100, 962 },
	} or {})

	root:SetAttribute("PartCount", Util.totalParts())
	root:SetAttribute("BuildSeconds", os.clock() - buildStart)
	print(string.format("[World] Total: %d parts in %.1fs (legacy south %s)", Util.totalParts(), os.clock() - buildStart,
		Layout.LEGACY_SOUTH_ACTIVE and "ON" or "off"))

	info.spawnCFrame = spawnCF or CFrame.new(0, 5, 0)
	info.jobCFrame = info.jobCFrame or info.spawnCFrame * CFrame.new(0, -0.75, 14)
	return info
end

return World
