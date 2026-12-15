-- Home app: where you live (Services/Housing), how to get there (and your
-- suite, in a residence with suite doors), and decorating: wall colour,
-- floor, bedding, lights, trim colour, posters and furniture. "Show the way" puts a marker
-- over your front door (drawn on this client only). Furniture: a plan of the
-- room seen from above (back wall and window at the top, the door at the
-- bottom); tap a piece to move, turn or put it away, or place one from
-- storage (each row of the order list has Place when one is waiting); order
-- more below. The server checks and decides everything.
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local UI = require(script.Parent.Parent.PhoneUI)
local Shared = ReplicatedStorage:WaitForChild("Shared")
local Homes = require(Shared:WaitForChild("Catalog"):WaitForChild("Homes"))
local Furniture = require(Shared.Catalog:WaitForChild("Furniture"))
local HomeGrid = require(Shared:WaitForChild("HomeGrid"))
local Prices = require(Shared:WaitForChild("Economy")).Furniture.Prices

local CELL = 16 -- px per grid cell in the plan
local FACING = { [0] = "↓", "←", "↑", "→" }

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
		-- Furniture editing: nil, { new = itemId } or { move = index }; rot 0-3.
		local mode, rot = nil, 0
		local posterSlot = 1 -- which wall spot the poster picker changes
		local planCard = nil
		local function showPlan()
			-- after the layout has updated, scroll the plan to the top
			RunService.Heartbeat:Wait()
			if planCard and planCard.Parent then
				local y = planCard.AbsolutePosition.Y - scroll.AbsolutePosition.Y + scroll.CanvasPosition.Y - 6
				scroll.CanvasPosition = Vector2.new(0, math.max(0, y))
			end
		end

		local function furniture(r, order)
			local room = HomeGrid.Interiors[r.interior or "studio"]
			local items = r.items or {}
			local owned = r.furniture or {}
			local counts = HomeGrid.counts(items)
			local card = UI.card(scroll, theme, order)
			planCard = card
			UI.text(card, "Furniture", 15, theme.text, { Font = Enum.Font.GothamBold })
			local function send(action, args, okText)
				local res = api.request(action, args)
				if res.ok then
					mode = nil
					if okText then
						api.toast(okText)
					end
				else
					api.toast(res.error or "Couldn't do that")
				end
				render()
			end

			-- What to do now.
			local hint
			if mode and mode.new then
				hint = string.format("%s: tap where it goes (its top-left corner) · facing %s", Furniture.items[mode.new].name, FACING[rot])
			elseif mode and mode.move then
				hint = string.format("%s: tap a new spot · facing %s", Furniture.items[items[mode.move].f].name, FACING[rot])
			else
				hint = "Tap a piece to move it, or place one from storage. Window at the top, door at the bottom."
			end
			UI.text(card, hint, 11, mode and theme.good or theme.muted, { AutomaticSize = Enum.AutomaticSize.Y })

			-- The plan.
			local plan = UI.frame(card, { BackgroundColor3 = theme.line, Size = UDim2.fromOffset(room.cols * CELL, room.rows * CELL) })
			local blocked = HomeGrid.blocked(room)
			for cx = 1, room.cols do
				for cz = 1, room.rows do
					local b = Instance.new("TextButton")
					b.Text = ""
					b.AutoButtonColor = mode ~= nil
					-- Full-size cells with an inset border for the grid lines, so taps between cells still land.
					b.BorderSizePixel = 1
					b.BorderMode = Enum.BorderMode.Inset
					b.BorderColor3 = theme.line
					b.Position = UDim2.fromOffset((cx - 1) * CELL, (cz - 1) * CELL)
					b.Size = UDim2.fromOffset(CELL, CELL)
					b.BackgroundColor3 = blocked[HomeGrid.key(cx, cz)] and theme.muted or theme.bg
					b.BackgroundTransparency = blocked[HomeGrid.key(cx, cz)] and 0.6 or 0
					b.ZIndex = 1
					b.Parent = plan
					b.Activated:Connect(function()
						if mode and mode.new then
							send("housing.place", { item = mode.new, x = cx, z = cz, r = rot }, "Placed")
						elseif mode and mode.move then
							send("housing.move", { i = mode.move, x = cx, z = cz, r = rot }, "Moved")
						end
					end)
				end
			end
			for i, entry in ipairs(items) do
				local item = Furniture.items[entry.f]
				if not item then
					continue
				end
				local w, d = HomeGrid.size(item, entry.r)
				-- While placing, pieces don't catch taps (the cells under them do).
				local piece = Instance.new(mode and "Frame" or "TextButton")
				piece.BorderSizePixel = 0
				piece.Position = UDim2.fromOffset((entry.x - 1) * CELL + 1, (entry.z - 1) * CELL + 1)
				piece.Size = UDim2.fromOffset(w * CELL - 2, d * CELL - 2)
				piece.BackgroundColor3 = item.colour
				piece.BackgroundTransparency = item.flat and 0.45 or (mode and mode.move == i and 0.5 or 0.05)
				piece.ZIndex = item.flat and 2 or 3
				if piece:IsA("TextButton") then
					piece.AutoButtonColor = true
					piece.Text = ""
					piece.Activated:Connect(function()
						mode, rot = { move = i }, entry.r
						render()
						showPlan()
					end)
				end
				piece.Parent = plan
				UI.corner(piece, 3)
				-- A bar on its front edge.
				local bar = Instance.new("Frame")
				bar.BorderSizePixel = 0
				bar.BackgroundColor3 = Color3.fromRGB(255, 255, 255)
				bar.BackgroundTransparency = 0.2
				bar.ZIndex = piece.ZIndex
				local f = entry.r % 4
				if f == 0 then
					bar.Size, bar.Position = UDim2.new(1, -4, 0, 2), UDim2.new(0, 2, 1, -3)
				elseif f == 1 then
					bar.Size, bar.Position = UDim2.new(0, 2, 1, -4), UDim2.new(0, 1, 0, 2)
				elseif f == 2 then
					bar.Size, bar.Position = UDim2.new(1, -4, 0, 2), UDim2.new(0, 2, 0, 1)
				else
					bar.Size, bar.Position = UDim2.new(0, 2, 1, -4), UDim2.new(1, -3, 0, 2)
				end
				bar.Parent = piece
			end

			-- Controls while placing or moving.
			if mode then
				local row = UI.frame(card, { BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, 30) })
				local layout = UI.list(row, 6, true)
				layout.FillDirection = Enum.FillDirection.Horizontal
				local function small(text, colour, fn)
					local b = UI.button(row, text, colour, nil, { Size = UDim2.fromOffset(72, 28), TextSize = 12 })
					b.Activated:Connect(fn)
				end
				small("Turn", theme.accent, function()
					rot = (rot + 1) % 4
					if mode.move then
						-- turn it where it stands; stay on it to keep turning or move it
						local e = items[mode.move]
						local res = api.request("housing.move", { i = mode.move, x = e.x, z = e.z, r = rot })
						if not res.ok then
							rot = e.r
							api.toast((res.error or "Couldn't turn it") .. ": try moving it first")
						end
					end
					render()
				end)
				if mode.move then
					small("Put away", theme.bad, function()
						send("housing.store", { i = mode.move }, "Put in storage")
					end)
				end
				small("Done", theme.line, function()
					mode = nil
					render()
				end)
			end

			local waiting = 0
			for id, n in pairs(owned) do
				waiting += math.max(0, n - (counts[id] or 0))
			end
			UI.text(card, string.format("%d of %d placed  ·  %d waiting in storage (Place, below)", #items, r.maxPlaced or 0, waiting), 11, theme.muted, { AutomaticSize = Enum.AutomaticSize.Y })

			-- Ordering.
			local shop = UI.card(scroll, theme, order + 1)
			UI.text(shop, "Your furniture", 15, theme.text, { Font = Enum.Font.GothamBold })
			UI.text(shop, "Orders are delivered to your home at once; Place puts a waiting one in the room. Seats sit you down; a TV, record player or bookshelf gives you a break.", 11, theme.muted, { AutomaticSize = Enum.AutomaticSize.Y })
			for _, id in ipairs(Furniture.order) do
				local item = Furniture.items[id]
				local price = Prices[item.tier] or 0
				local extra = item.use and Furniture.Uses[item.use].action or (item.flat and "Rug" or nil)
				for _, p in ipairs(item.parts) do
					if p.seat then
						extra = "Seat"
						break
					end
				end
				local spare = (owned[id] or 0) - (counts[id] or 0)
				local label = string.format("%s · %d×%d%s%s", item.name, item.cells[1], item.cells[2], extra and (" · " .. extra) or "", (owned[id] or 0) > 0 and (" · have " .. owned[id]) or "")
				local row = UI.frame(shop, { BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, 30) })
				UI.text(row, label, 11, theme.text, { Size = UDim2.new(1, -124, 1, 0), TextWrapped = true })
				if spare > 0 then
					local place = UI.button(row, "Place", theme.good, nil, { AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -66, 0, 1), Size = UDim2.fromOffset(54, 28), TextSize = 12 })
					place.Activated:Connect(function()
						mode, rot = { new = id }, 0
						render()
						showPlan()
					end)
				end
				local buy = UI.button(row, "$" .. price, theme.accent, nil, { AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, 0, 0, 1), Size = UDim2.fromOffset(60, 28), TextSize = 12 })
				buy.Activated:Connect(function()
					buy.Active = false
					send("housing.buy", { item = id }, item.name .. " delivered")
				end)
			end
		end

		-- field: the housing.style field to set to the option's id, or a
		-- function(option) returning the request's args.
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
					local args = type(field) == "function" and field(option) or { [field] = option.id }
					local r = api.request("housing.style", args)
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
			if r.suite then
				UI.text(card, "🔑 Suite " .. r.suite, 15, theme.text, { Font = Enum.Font.GothamBold, AutomaticSize = Enum.AutomaticSize.Y })
			end
			if r.inside then
				UI.text(card, "You're home. Sleep in the bed, shower, and use the door to go out.", 12, theme.good, { AutomaticSize = Enum.AutomaticSize.Y })
			elseif not lease.movedIn then
				local how = r.suite and ("You haven't been in yet: your key opens suite " .. r.suite .. "'s door on the residence floor.")
					or "You haven't been in yet: your keys work at the residents' intercom by the door."
				UI.text(card, how, 12, theme.good, { AutomaticSize = Enum.AutomaticSize.Y })
			end

			if not r.inside and lease.target then
				local how = UI.card(scroll, theme, 2)
				UI.text(how, "Getting there", 15, theme.text, { Font = Enum.Font.GothamBold })
				local door = r.suite and string.format("suite %s, %s", r.suite, lease.entrance or "the residence") or (lease.entrance or "by the street")
				UI.text(how, string.format("Door: %s. Nearest subway: %s (Line 1).", door, lease.station or "?"), 12, theme.text, { AutomaticSize = Enum.AutomaticSize.Y })
				local go = UI.button(how, marker and "Hide the way" or "Show the way", theme.accent)
				go.Activated:Connect(function()
					if marker then
						clearMarker()
					else
						showMarker(lease.target, r.suite and ("Suite " .. r.suite) or lease.entrance or "Home")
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
			UI.text(deco, "Bedding", 12, theme.muted)
			swatches(deco, Homes.Bedding, r.bedding, "bedding")
			UI.text(deco, "Lights", 12, theme.muted)
			swatches(deco, Homes.Lights, r.lights, "lights")
			UI.text(deco, "Trim and headboard", 12, theme.muted)
			swatches(deco, Homes.Accents, r.accent, "accent")

			-- Posters: pick a wall spot, then what hangs there.
			local posters = r.posters or {}
			UI.text(deco, "Posters", 12, theme.muted)
			local tabs = UI.frame(deco, { BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, 28) })
			UI.list(tabs, 6, true)
			for i, slot in ipairs(Homes.PosterSlots) do
				local tab = UI.button(tabs, slot.name, i == posterSlot and theme.accent or theme.line, nil, { Size = UDim2.new(1 / #Homes.PosterSlots, -4, 0, 26), TextSize = 11, LayoutOrder = i })
				tab.Activated:Connect(function()
					posterSlot = i
					render()
				end)
			end
			local options = { { id = "", name = "None", colour = theme.line } }
			for _, poster in ipairs(Homes.Posters) do
				table.insert(options, poster)
			end
			local slotNow = posterSlot
			swatches(deco, options, posters[slotNow] or "", function(option)
				return { slot = slotNow, poster = option.id }
			end)

			furniture(r, 4)
		end

		api.onPush("home", function()
			if page.Visible then
				render()
			end
		end)
		return { refresh = render }
	end,
}
