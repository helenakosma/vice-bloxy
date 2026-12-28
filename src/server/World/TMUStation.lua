-- TMU (Dundas) station parts kept apart from Transit: the passenger lift.
local Util = require(script.Parent.Util)
local Kit = require(script.Parent.StationKit)
local TMU = {}
local V = Vector3.new
local floorColour = Color3.fromRGB(179, 177, 169)
local railColour = Color3.fromRGB(236, 198, 68)
local wallColour = Color3.fromRGB(185, 179, 156)

-- A server-owned servo carries standing characters using the physics floor.
-- Landing doors stay closed whenever the car is away or travelling.
local function buildLift(folder, x, z, stops)
	local base = stops[1].y
	local anchor = Util.solid(folder, V(1,1,1), CFrame.new(x,base-0.5,z), wallColour, Enum.Material.Metal)
	anchor.CanCollide = false
	anchor.Transparency = 1
	local car = Util.solid(folder,V(9,1,10),anchor.CFrame,floorColour,Enum.Material.Metal)
	car.Name = "PassengerLift"
	local guide = Instance.new("Attachment")
	guide.Axis = Vector3.yAxis
	guide.SecondaryAxis = Vector3.zAxis
	guide.Parent = anchor
	local carriage = guide:Clone()
	carriage.Parent = car
	local drive = Instance.new("PrismaticConstraint")
	drive.Attachment0 = guide
	drive.Attachment1 = carriage
	drive.ActuatorType = Enum.ActuatorType.Servo
	drive.Speed = 7
	drive.ServoMaxForce = 1000000
	drive.Parent = car
	car.Anchored = false
	car:SetNetworkOwner(nil)
	local active, moving = 1, false
	local gates = {}
	local function travel(i)
		if moving or active == i then return end
		moving = true
		gates[active].CanCollide = true
		gates[active].Transparency = 0.25
		drive.TargetPosition = stops[i].y - base
		repeat task.wait(0.1) until not car.Parent or math.abs(car.Position.Y + 0.5 - stops[i].y) < 0.12
		if not car.Parent then return end
		active, moving = i, false
		gates[i].CanCollide = false
		gates[i].Transparency = 1
	end
	local height = stops[#stops].y + 9 - base
	for _, dx in ipairs({-4.8,4.8}) do
		Util.solid(folder,V(0.4,height,10),CFrame.new(x+dx,base+height/2,z),wallColour,Enum.Material.Concrete)
	end
	Util.solid(folder,V(10,height,0.4),CFrame.new(x,base+height/2,z-5.2),wallColour,Enum.Material.Concrete)
	for i, stop in ipairs(stops) do
		local gate = Util.solid(folder,V(9.2,8,0.35),CFrame.new(x,stop.y+4,z+5.2),wallColour,Enum.Material.Glass)
		gates[i] = gate
		gate.CanCollide = i ~= active
		gate.Transparency = i == active and 1 or 0.25
		local call = Instance.new("ProximityPrompt")
		call.ActionText = "Call elevator"
		call.ObjectText = stop.name
		call.MaxActivationDistance = 7
		call.RequiresLineOfSight = false
		call.Parent = gate
		call.Triggered:Connect(function() travel(i) end)
		local button = Instance.new("Attachment")
		button.Position = V(-3.5,3.5+i,0)
		button.Parent = car
		local selectFloor = call:Clone()
		selectFloor.ActionText = stop.name
		selectFloor.ObjectText = "Elevator"
		selectFloor.KeyboardKeyCode = ({Enum.KeyCode.R,Enum.KeyCode.T,Enum.KeyCode.Y})[i]
		selectFloor.UIOffset = Vector2.new(0,45*(i-2))
		selectFloor.Parent = button
		selectFloor.Triggered:Connect(function() travel(i) end)
	end
end

-- A lift between the given stops ({ y, name }, lowest first), for the
-- station's elevators (chunk S2 of docs/TMU_STATION_PLAN.md). The old side
-- halls, mezzanine and deep underpass that used this were removed in S1
-- (2026-12-27); Transit now lays out and builds the station (buildTMU).
TMU.lift = buildLift

return TMU
