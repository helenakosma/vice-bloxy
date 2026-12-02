-- Wellbeing app: your six personal needs (Services/Needs), what helps each one,
-- and the food and drink you're carrying, to eat or drink right here. The
-- server decides everything; the app only shows and asks.
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local UI = require(script.Parent.Parent.PhoneUI)
local Config = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Needs"))

local DRINKS = { coffee = true, latte = true, bubbletea = true, juice = true, water = true }

local function restoresText(r)
	local parts = {}
	for _, k in ipairs(Config.order) do
		if r[k] then
			table.insert(parts, string.format("%s +%d", Config.info[k].name:lower(), r[k]))
		end
	end
	return table.concat(parts, " · ")
end

return {
	id = "needs",
	name = "Wellbeing",
	icon = "💚",
	colour = Color3.fromRGB(70, 170, 120),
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

		local function bar(parent, key, value, order)
			local info = Config.info[key]
			local row = UI.frame(parent, { BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, 38), LayoutOrder = order })
			UI.text(row, info.icon .. "  " .. info.name, 13, theme.text, { Font = Enum.Font.GothamBold, Size = UDim2.new(1, -44, 0, 18) })
			UI.text(row, tostring(value), 13, value < Config.Low and theme.bad or theme.muted, {
				Font = Enum.Font.GothamBold, AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, 0, 0, 0),
				Size = UDim2.fromOffset(40, 18), TextXAlignment = Enum.TextXAlignment.Right,
			})
			local track = UI.frame(row, { BackgroundColor3 = theme.line, Position = UDim2.fromOffset(0, 24), Size = UDim2.new(1, 0, 0, 8) })
			UI.corner(track, 4)
			local fill = UI.frame(track, { BackgroundColor3 = value < Config.Low and theme.bad or info.colour, Size = UDim2.new(math.clamp(value / 100, 0, 1), 0, 1, 0) })
			UI.corner(fill, 4)
		end

		local render
		local generation = 0
		local function show(r)
			clear()
			if not r.ok then
				UI.text(scroll, r.error or "Couldn't load", 13, theme.muted)
				return
			end
			local now = UI.card(scroll, theme, 1)
			UI.text(now, "How you're doing", 17, theme.text, { Font = Enum.Font.GothamBlack })
			if r.resting then
				UI.text(now, "Resting · energy coming back", 12, theme.good)
			end
			local low = {}
			for i, k in ipairs(Config.order) do
				bar(now, k, r.v[k] or 0, 10 + i)
				if (r.v[k] or 0) < Config.Low then
					table.insert(low, k)
				end
			end
			if #low > 0 then
				local tips = UI.card(scroll, theme, 2)
				UI.text(tips, "What would help", 15, theme.text, { Font = Enum.Font.GothamBold })
				for _, k in ipairs(low) do
					UI.text(tips, Config.info[k].icon .. "  " .. Config.info[k].hint, 12, theme.text, { AutomaticSize = Enum.AutomaticSize.Y })
				end
			end
			UI.text(scroll, "Food and drink you have", 15, theme.text, { Font = Enum.Font.GothamBold, LayoutOrder = 3 })
			if #r.food == 0 then
				local none = UI.card(scroll, theme, 4)
				UI.text(none, "Nothing on you. Cafés, the food hall and the Urban Eatery sell food and drink.", 12, theme.muted, { AutomaticSize = Enum.AutomaticSize.Y })
			end
			for i, f in ipairs(r.food) do
				local card = UI.card(scroll, theme, 4 + i)
				UI.text(card, string.format("%s  ×%d", f.name, f.n), 14, theme.text, { Font = Enum.Font.GothamBold })
				UI.text(card, restoresText(f.restores), 12, theme.good, { AutomaticSize = Enum.AutomaticSize.Y })
				local use = UI.button(card, DRINKS[f.id] and "Drink" or "Eat", Color3.fromRGB(70, 170, 120), nil, { Size = UDim2.new(1, 0, 0, 32) })
				use.MouseButton1Click:Connect(function()
					generation += 1
					local res = api.request("needs.use", { id = f.id })
					if res.ok then
						api.toast((DRINKS[f.id] and "Drank " or "Ate ") .. (res.used or f.name))
						show(res)
					else
						api.toast(res.error or "Couldn't do that")
						render()
					end
				end)
			end
		end

		render = function()
			generation += 1
			local mine = generation
			local r = api.request("needs.get")
			if mine ~= generation then
				return
			end
			show(r)
		end

		api.onPush("needs", function()
			if page.Visible then
				render()
			end
		end)
		return { refresh = render }
	end,
}
