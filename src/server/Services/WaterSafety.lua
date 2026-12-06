-- Water safety and recovery (Phase 2; docs/WATERFRONT_DESIGN.md). One loop for
-- the whole server, every Config.Water.CheckEvery seconds:
--
--   * Swimming in Lake Ontario / Toronto Harbour is allowed. After a long swim,
--     one hint to climb out at a dockwall ladder.
--   * Past the swim bounds (Shared/Regions.SWIM_BOUNDS), or on the plain ground
--     past the map's edges: a warning, then after OutOfBoundsGrace seconds a
--     return to the nearest waterfront place (Catalog/Locations.RECOVERY), with
--     that area streamed in first. The bounds are data, so they can grow.
--   * Fallen through the world (below the street with no underground space
--     around, or below FellOutY): straight back to the nearest recovery place.
--
-- Nobody dies in the water any more. Disconnecting while swimming (or, later,
-- aboard a ferry) is safe: positions aren't saved, so a returning player arrives
-- at the arrival place (Catalog/Locations.ARRIVAL).
--
-- While the legacy south is built (World/Layout.LEGACY_SOUTH_ACTIVE) the old rule
-- applies instead: its glass water is fatal, as it always was.
--
--   WaterSafety.start(safeZones)   safeZones: underground boxes { min, max } (Transit, Eaton Centre)
--   WaterSafety.recover(player, reason)
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local Regions = require(ReplicatedStorage.Shared.Regions)
local Catalog = require(ReplicatedStorage.Shared.Catalog.Locations)
local Remotes = require(script.Parent.Parent.Remotes)
local Layout = require(script.Parent.Parent.World.Layout)
local Locations = require(script.Parent.Locations)

local WaterSafety = {}

local S = Config.Water
local state = {} -- player -> { swimSince, hinted, outSince, warned, busy }
local safeZones = {}

local function underground(pos)
	for _, zone in ipairs(safeZones) do
		local a, b = zone.min, zone.max
		if pos.X >= a.X and pos.X <= b.X and pos.Y >= a.Y and pos.Y <= b.Y and pos.Z >= a.Z and pos.Z <= b.Z then
			return true
		end
	end
	return false
end

-- Where to bring someone back to: the nearest recovery place, else the arrival.
local function recoveryPoint(position)
	local _, place = Locations.nearest(Catalog.RECOVERY, position)
	if place then
		return place.cframe, place.name
	end
	local arrival = Locations.arrival()
	return arrival, "the city"
end

function WaterSafety.recover(player, reason)
	local st = state[player]
	if st and st.busy then
		return
	end
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	local root = character and character:FindFirstChild("HumanoidRootPart")
	if not (humanoid and root) then
		return
	end
	local target, name = recoveryPoint(root.Position)
	if not target then
		humanoid.Health = 0 -- nowhere to go: respawn, as before
		return
	end
	if st then
		st.busy = true
	end
	task.spawn(function()
		-- Make sure the shore is there on the client before they land on it.
		pcall(function()
			player:RequestStreamAroundAsync(target.Position, 5)
		end)
		if character.Parent and humanoid.Health > 0 then
			-- Off any seat first (a car, later a boat), so the vehicle stays put.
			local seat = humanoid.SeatPart
			if seat then
				local weld = seat:FindFirstChild("SeatWeld")
				if weld then
					weld:Destroy()
				end
			end
			character:PivotTo(target + Vector3.new(0, 3, 0))
			root.AssemblyLinearVelocity = Vector3.zero
			Remotes.notify(player, string.format("%s · you're back at %s", reason, name))
		end
		local s = state[player]
		if s then
			s.busy = false
			s.outSince, s.warned, s.swimSince, s.hinted = nil, false, nil, false
		end
	end)
end

local function check(player, now)
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	local root = character and character:FindFirstChild("HumanoidRootPart")
	if not (humanoid and root) or humanoid.Health <= 0 then
		return
	end
	local st = state[player]
	if not st then
		st = { hinted = false, warned = false }
		state[player] = st
	end
	if st.busy then
		return
	end
	local pos = root.Position
	if underground(pos) then
		st.outSince, st.warned, st.swimSince = nil, false, nil
		return
	end
	if pos.Y < S.FellOutY then
		WaterSafety.recover(player, "You fell out of the city")
		return
	end

	local inWater = Regions.isWater(pos.X, pos.Z)
	local swimming = humanoid:GetState() == Enum.HumanoidStateType.Swimming or (inWater and pos.Y < Regions.WATER_Y + 0.5)
	-- Below street level with no water and no underground space: fell through.
	if not swimming and not inWater and pos.Y < -4 then
		WaterSafety.recover(player, "You fell out of the city")
		return
	end

	-- A long swim: one hint about the ladders.
	if swimming then
		st.swimSince = st.swimSince or now
		if not st.hinted and now - st.swimSince > S.LongSwimNotice then
			st.hinted = true
			Remotes.notify(player, "Ladders up the dockwall are every few blocks along the waterfront")
		end
	else
		st.swimSince, st.hinted = nil, false
	end

	-- Soft boundary: past the swim bounds, or off the map's land.
	local allowed = (swimming or inWater) and Regions.inSwimBounds(pos.X, pos.Z) or Regions.inPlayBounds(pos.X, pos.Z)
	if allowed then
		st.outSince, st.warned = nil, false
		return
	end
	st.outSince = st.outSince or now
	if not st.warned then
		st.warned = true
		Remotes.notify(player, swimming and "You're swimming out too far · head back to shore" or "You're leaving the city · turn back")
	end
	if now - st.outSince > S.OutOfBoundsGrace then
		WaterSafety.recover(player, swimming and "You swam out too far" or "You left the city")
	end
end

-- The legacy south's rule: its glass water is fatal.
local function legacyCheck(player)
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	local root = character and character:FindFirstChild("HumanoidRootPart")
	if humanoid and root and humanoid.Health > 0 then
		local pos = root.Position
		if (pos.Y < -4 and not underground(pos)) or pos.Y < -70 then
			humanoid.Health = 0
			Remotes.notify(player, "You fell in the water")
		end
	end
end

function WaterSafety.start(zones)
	safeZones = zones or {}
	Players.PlayerRemoving:Connect(function(player)
		state[player] = nil
	end)
	task.spawn(function()
		while true do
			task.wait(S.CheckEvery)
			local now = os.clock()
			for _, player in ipairs(Players:GetPlayers()) do
				local ok, err = pcall(Layout.LEGACY_SOUTH_ACTIVE and legacyCheck or check, player, now)
				if not ok then
					warn("[WaterSafety] " .. tostring(err))
				end
			end
		end
	end)
end

return WaterSafety
