local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

-- Nobody gets an avatar until the world is built, the spawn point is at the
-- arrival place (Yonge & Dundas for now) and they've chosen which of their
-- characters to play (Services/Characters loads and respawns avatars, so
-- CharacterAutoLoads stays off). The client shows a loading screen until
-- WorldReady is set (Client/Loading), then the character screen if needed
-- (Client/CharacterSelect).
Players.CharacterAutoLoads = false
local worldReady = Instance.new("BoolValue")
worldReady.Name = "WorldReady"
worldReady.Value = false
worldReady.Parent = ReplicatedStorage

local Remotes = require(script.Parent.Remotes)
require(script.Parent.Fares) -- transit card, fare gates, bus fares
local Cars = require(script.Parent.Cars)
local World = require(script.Parent.World)

-- The society's services start before the (slow) world build, so players who join
-- early get their profiles loaded straight away.
local Services = script.Parent.Services
require(Services.PlayerData).start()
-- Game time and the shared scheduler (one loop for timed jobs).
require(Services.Clock).start()
require(Services.Economy).start()
require(Services.Phone).start()
require(Services.Employment).start()
-- Accounts' characters: the character screen works while the city builds.
local Characters = require(Services.Characters)
Characters.start()
require(Services.History).start(require(Services.Router))
require(Services.Router).start()

Cars.init()
local info = World.build(Cars)
-- Work puts its prompts on the workplaces the world just built.
local workOk, workErr = pcall(function()
	require(Services.Work).start()
end)
if not workOk then
	warn("[Work] failed to start: " .. tostring(workErr))
end

-- Places by id (Services/Locations), and where new players arrive (Catalog/Locations
-- ARRIVAL: Yonge & Dundas for now).
-- The world's own spawn point (the first district that offers one) is moved there,
-- so respawns land there too; anyone who already spawned at the old point while
-- the world was building is brought over.
local locOk, locErr = pcall(function()
	local Locations = require(Services.Locations)
	Locations.start()
	local arrival = Locations.arrival()
	local spawn = workspace:FindFirstChild("Spawn")
	if arrival and spawn and spawn:IsA("SpawnLocation") then
		local old = spawn.Position
		spawn.CFrame = arrival + Vector3.new(0, 0.5, 0)
		for _, player in ipairs(Players:GetPlayers()) do
			local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
			if root and (root.Position - old).Magnitude < 80 then
				player.Character:PivotTo(arrival + Vector3.new(0, 3, 0))
			end
		end
		print(string.format("[Locations] new players arrive at (%.0f, %.0f, %.0f)", arrival.X, arrival.Y, arrival.Z))
	elseif not arrival then
		warn("[Locations] no arrival point; players keep the district spawn")
	end
end)
if not locOk then
	warn("[Locations] failed to start: " .. tostring(locErr))
end

-- The spawn point is where it belongs: avatars of players who have chosen a
-- character load now, and respawns use it from here on.
worldReady.Value = true
Characters.worldIsReady()

-- Shopping in the Eaton Centre's stores (prompts on the displays and tills the
-- world just built), the cashiers and shoppers near players, and opportunities
-- (favours, invitations, pet walks: they place their steps through Locations).
-- Store contents are built only where players are (World/EatonCentre/Lazy).
do
	local ok, err = pcall(function()
		require(script.Parent.World.EatonCentre.Lazy).start()
	end)
	if not ok then
		warn("[Lazy] failed to start: " .. tostring(err))
	end
end
-- Homes (Services/Housing): front doors in the city, instanced interiors.
for _, name in ipairs({ "Needs", "Housing", "Shopping", "ShopNPCs", "Opportunities" }) do
	local ok, err = pcall(function()
		require(Services[name]).start()
	end)
	if not ok then
		warn("[" .. name .. "] failed to start: " .. tostring(err))
	end
end
require(script.Parent.World.Atmosphere).startCycle()

for _, spawn in ipairs(info.carSpawns) do
	Cars.spawn(spawn.cframe, { taxi = spawn.taxi })
end

-- Water and the map's edges (Services/WaterSafety): swimming in the lake is
-- allowed, swimming out too far or leaving the map brings you back to the
-- waterfront, and falling through the world brings you back too. The subway's and
-- the Eaton Centre's underground spaces (info.safeZones) are left alone.
do
	local ok, err = pcall(function()
		require(Services.WaterSafety).start(info.safeZones or {})
	end)
	if not ok then
		warn("[WaterSafety] failed to start: " .. tostring(err))
	end
end
