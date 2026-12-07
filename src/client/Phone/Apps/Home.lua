-- Home app: where you live (Services/Housing), how to get there, and
-- decorating: wall colour and floor. "Show the way" puts a marker over your
-- front door (drawn on this client only). The server decides everything.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local UI = require(script.Parent.Parent.PhoneUI)
local Homes = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Catalog"):WaitForChild("Homes"))

local player = Players.LocalPlayer
local marker = nil

local function clearMarker()
	if marker then
		marker:Destroy()
		marker = nil
	end
end

local function showMarker(target, name)
	clearMarker()
	local part = Instance.new("Part")
	part.Name = "HomeMarker"
	part.Anchored = true
	part.CanCollide, part.CanQuery, part.CanTouch = false, false, false
	part.Transparency = 1
	part.Size = Vector3.new(1, 1, 1)
	part.Position = Vector3.new(target.x, target.y + 6, target.z)
	local gui = Instance.new("BillboardGui")
	gui.Size = UDim2.fromOffset(200, 40)
	gui.AlwaysOnTop = true
	gui.MaxDistance = 100000
	gui.LightInfluence = 0
	gui.Parent = part
	local label = Instance.new("TextLabel")
	label.Size = UDim2.fromScale(1, 1)
	label.BackgroundColor3 = Color3.fromRGB(30, 110, 80)
	label.TextColor3 = Color3.fromRGB(255, 255, 255)
	label.Font = Enum.Font.GothamBold
	label.TextScaled = true
	label.Parent = gui
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, 12)
	corner.Parent = label
	part.Parent = Workspace
	marker = part
	-- Update the distance; gone once you're at the door.
	task.spawn(function()
		while marker == part do
			local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
			if root then
				local d = (Vector3.new(root.Position.X, 0, root.Position.Z) - Vector3.new(target.x, 0, target.z)).Magnitude
				label.Text = string.format("🏠 %s · %d m", name, math.floor(d * 0.28))
				if d < 14 then
					clearMarker()
					break
				end
			end
			task.wait(0.5)
		end
	end)
end

return {
	id = "home",
	name = "Home",
	icon = "🏠",
	colour = Color3.fromRGB(70, 130, 180),
	build = function(page, api)
		local theme = api.theme()
		local scroll = UI.scroll(page, theme)

		local function clear()
			for _, child in ipairs(scroll:GetChildren()) do
				if child:IsA("GuiObject") then
					child:Destroy()
				end
			end
		end

		local render
		local function swatches(card, list, current, field)
			local row = UI.frame(card, { BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, 0), AutomaticSize = Enum.AutomaticSize.Y })
			local layout = Instance.new("UIGridLayout")
			layout.CellSize = UDim2.fromOffset(56, 44)
			layout.CellPadding = UDim2.fromOffset(6, 6)
			layout.Parent = row
			for _, option in ipairs(list) do
				local b = Instance.new("TextButton")
				b.Text = option.name
				b.TextSize = 10
				b.Font = Enum.Font.GothamBold
				b.TextYAlignment = Enum.TextYAlignment.Bottom
				b.TextColor3 = theme.text
				b.BackgroundColor3 = option.colour
				b.Parent = row
				UI.corner(b, 8)
				local stroke = Instance.new("UIStroke")
				stroke.Thickness = option.id == current and 3 or 1
				stroke.Color = option.id == current and theme.accent or theme.line
				stroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
				stroke.Parent = b
				UI.text(b, option.name, 10, Color3.fromRGB(255, 255, 255), {
					Font = Enum.Font.GothamBold, AnchorPoint = Vector2.new(0, 1), Position = UDim2.new(0, 0, 1, 0), Size = UDim2.new(1, 0, 0, 14),
					BackgroundTransparency = 0.4, BackgroundColor3 = Color3.fromRGB(0, 0, 0), TextXAlignment = Enum.TextXAlignment.Center,
				})
				b.Text = ""
				b.Activated:Connect(function()
					local r = api.request("housing.style", { [field] = option.id })
					if r.ok then
						api.toast(option.name .. " · saved")
						render()
					else
						api.toast(r.error or "Couldn't change that")
					end
				end)
			end
		end

		render = function()
			local r = api.request("housing.get")
			clear()
			if not r.ok then
				UI.text(scroll, r.error or "Couldn't load", 13, theme.muted)
				return
			end
			local lease = r.lease
			if not lease then
				local none = UI.card(scroll, theme, 1)
				UI.text(none, "No home yet", 17, theme.text, { Font = Enum.Font.GothamBlack })
				return
			end
			local card = UI.card(scroll, theme, 1)
			UI.text(card, lease.name, 17, theme.text, { Font = Enum.Font.GothamBlack, AutomaticSize = Enum.AutomaticSize.Y })
			UI.text(card, lease.area .. (lease.starter and " · starter home, rent-free" or ""), 12, theme.muted, { AutomaticSize = Enum.AutomaticSize.Y })
			UI.text(card, lease.about or "", 12, theme.text, { AutomaticSize = Enum.AutomaticSize.Y })
			if r.inside then
				UI.text(card, "You're home. Sleep in the bed, shower, and use the door to go out.", 12, theme.good, { AutomaticSize = Enum.AutomaticSize.Y })
			elseif not lease.movedIn then
				UI.text(card, "You haven't been in yet: your keys work at the residents' intercom by the door.", 12, theme.good, { AutomaticSize = Enum.AutomaticSize.Y })
			end

			if not r.inside and lease.target then
				local how = UI.card(scroll, theme, 2)
				UI.text(how, "Getting there", 15, theme.text, { Font = Enum.Font.GothamBold })
				UI.text(how, string.format("Door: %s. Nearest subway: %s (Line 1).", lease.entrance or "by the street", lease.station or "?"), 12, theme.text, { AutomaticSize = Enum.AutomaticSize.Y })
				local go = UI.button(how, marker and "Hide the way" or "Show the way", theme.accent)
				go.Activated:Connect(function()
					if marker then
						clearMarker()
					else
						showMarker(lease.target, lease.entrance or "Home")
						api.toast("Marker set on your front door")
					end
					render()
				end)
			end

			local deco = UI.card(scroll, theme, 3)
			UI.text(deco, "Decorate", 15, theme.text, { Font = Enum.Font.GothamBold })
			UI.text(deco, "Walls", 12, theme.muted)
			swatches(deco, Homes.Walls, r.wall, "wall")
			UI.text(deco, "Floor", 12, theme.muted)
			swatches(deco, Homes.Floors, r.floor, "floor")
			UI.text(deco, "Furniture you can move and buy is coming next.", 11, theme.muted, { AutomaticSize = Enum.AutomaticSize.Y })
		end

		api.onPush("home", function()
			if page.Visible then
				render()
			end
		end)
		return { refresh = render }
	end,
}
