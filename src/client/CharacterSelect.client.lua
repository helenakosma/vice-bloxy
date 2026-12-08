-- The character screen: choose who to play, make a new character, or delete
-- one (Services/Characters decides everything; this only shows and asks).
--
-- Shown when the server sets the player attribute ChooseCharacter (joining
-- with no character, or with several), and from the phone's Profile app
-- ("Switch character", through the local OpenCharacters event) as an overlay
-- that can be closed.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local UI = require(script.Parent:WaitForChild("Phone"):WaitForChild("PhoneUI"))
local Shared = ReplicatedStorage:WaitForChild("Shared")
local Rules = require(Shared:WaitForChild("Characters"))
local Backgrounds = require(Shared:WaitForChild("Catalog"):WaitForChild("Backgrounds"))

local player = Players.LocalPlayer
local Request = ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("Request")

local C = Color3.fromRGB
local T = {
	bg = C(16, 17, 22), panel = C(26, 28, 36), card = C(36, 39, 50), cardOn = C(44, 70, 120),
	text = C(244, 242, 238), muted = C(160, 164, 176), accent = C(64, 150, 255), good = C(80, 205, 130), bad = C(255, 110, 110),
}

local function request(action, args)
	local ok, result = pcall(function()
		return Request:InvokeServer(action, args)
	end)
	if not ok or type(result) ~= "table" then
		return { ok = false, error = "No connection, try again" }
	end
	return result
end

---------------------------------------------------------------------------
-- Frame
---------------------------------------------------------------------------
local gui = Instance.new("ScreenGui")
gui.Name = "CharacterSelect"
gui.IgnoreGuiInset = true
gui.ResetOnSpawn = false
gui.DisplayOrder = 50
gui.Enabled = false

local shade = UI.frame(gui, { Size = UDim2.fromScale(1, 1), BackgroundColor3 = T.bg, BackgroundTransparency = 0.05 })
local panel = UI.frame(shade, { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromScale(0.94, 0.9), BackgroundColor3 = T.panel })
UI.corner(panel, 18)
local limit = Instance.new("UISizeConstraint")
limit.MaxSize = Vector2.new(900, 640)
limit.Parent = panel

local title = UI.text(panel, "TORONTO", 30, T.text, { Font = Enum.Font.GothamBlack, Position = UDim2.fromOffset(24, 16), Size = UDim2.new(1, -150, 0, 34) })
local subtitle = UI.text(panel, "One city. Countless lives.", 14, T.muted, { Position = UDim2.fromOffset(24, 52), Size = UDim2.new(1, -150, 0, 20) })
local closeButton = UI.button(panel, "Close", T.card, T.text, { AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -20, 0, 20), Size = UDim2.fromOffset(100, 36), Visible = false })
local body = UI.frame(panel, { BackgroundTransparency = 1, Position = UDim2.fromOffset(0, 84), Size = UDim2.new(1, 0, 1, -84) })
local message = UI.text(panel, "", 13, T.bad, { AnchorPoint = Vector2.new(0, 1), Position = UDim2.new(0, 24, 1, -8), Size = UDim2.new(1, -48, 0, 20), TextXAlignment = Enum.TextXAlignment.Center })

gui.Parent = player:WaitForChild("PlayerGui")

local state = { overlay = false, list = nil, busy = false }

local waitToken = 0 -- bumped on each redraw, so only the newest countdown runs

local function clear()
	waitToken += 1
	for _, c in ipairs(body:GetChildren()) do
		c:Destroy()
	end
	message.Text = ""
end

local function say(text, good)
	message.TextColor3 = good and T.good or T.bad
	message.Text = text or ""
end

local function scroll()
	local s = Instance.new("ScrollingFrame")
	s.BackgroundTransparency = 1
	s.BorderSizePixel = 0
	s.Size = UDim2.new(1, 0, 1, -28)
	s.CanvasSize = UDim2.new()
	s.AutomaticCanvasSize = Enum.AutomaticSize.Y
	s.ScrollBarThickness = 4
	s.Parent = body
	local pad = Instance.new("UIPadding")
	pad.PaddingLeft, pad.PaddingRight = UDim.new(0, 24), UDim.new(0, 24)
	pad.PaddingTop, pad.PaddingBottom = UDim.new(0, 4), UDim.new(0, 12)
	pad.Parent = s
	UI.list(s, 12)
	return s
end

local function grid(parent, cell, order)
	local g = UI.frame(parent, { BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, 0), AutomaticSize = Enum.AutomaticSize.Y, LayoutOrder = order })
	local layout = Instance.new("UIGridLayout")
	layout.CellSize = cell
	layout.CellPadding = UDim2.fromOffset(12, 12)
	layout.SortOrder = Enum.SortOrder.LayoutOrder
	layout.Parent = g
	return g
end

local function cardIn(parent, order, colour)
	local c = UI.frame(parent, { BackgroundColor3 = colour or T.card, LayoutOrder = order or 0 })
	UI.corner(c, 14)
	UI.pad(c, 12)
	UI.list(c, 4)
	return c
end

local function ago(t)
	if not t then
		return "never"
	end
	return UI.ago(t)
end

local show -- forward: show the list or the creator

---------------------------------------------------------------------------
-- Making a character
---------------------------------------------------------------------------
local function showCreate(list)
	clear()
	title.Text = "New character"
	subtitle.Text = "Who are you in Toronto? You can change jobs, homes and plans any time."
	local s = scroll()
	local choice = { background = nil, look = "own" }

	UI.text(s, "Name", 15, T.text, { Font = Enum.Font.GothamBold, LayoutOrder = 1 })
	local name = Instance.new("TextBox")
	name.LayoutOrder = 2
	name.Size = UDim2.new(1, 0, 0, 40)
	name.BackgroundColor3 = T.card
	name.TextColor3 = T.text
	name.PlaceholderText = "A first name, or first and last (made up, not your real one)"
	name.PlaceholderColor3 = T.muted
	name.Font = Enum.Font.GothamMedium
	name.TextSize = 16
	name.ClearTextOnFocus = false
	name.Text = ""
	name.TextXAlignment = Enum.TextXAlignment.Left
	name.Parent = s
	UI.corner(name, 10)
	UI.pad(name, 10)

	UI.text(s, "Background", 15, T.text, { Font = Enum.Font.GothamBold, LayoutOrder = 3 })
	local bgGrid = grid(s, UDim2.new(0.5, -6, 0, 196), 4)
	local bgCards = {}
	for i, id in ipairs(Backgrounds.order) do
		local bg = Backgrounds.list[id]
		local b = Instance.new("TextButton")
		b.Text = ""
		b.AutoButtonColor = true
		b.BackgroundColor3 = T.card
		b.LayoutOrder = i
		b.Parent = bgGrid
		UI.corner(b, 14)
		UI.pad(b, 12)
		UI.list(b, 3)
		local funds = list and list.funds and list.funds[id]
		UI.text(b, bg.icon .. "  " .. bg.name, 15, T.text, { Font = Enum.Font.GothamBlack, LayoutOrder = 1 })
		UI.text(b, bg.blurb, 12, T.muted, { LayoutOrder = 2, Size = UDim2.new(1, 0, 0, 46) })
		for j, line in ipairs(bg.strengths) do
			UI.text(b, "+ " .. line, 12, T.good, { LayoutOrder = 2 + j, Size = UDim2.new(1, 0, 0, 16), TextTruncate = Enum.TextTruncate.AtEnd, TextWrapped = false })
		end
		for j, line in ipairs(bg.tradeoffs) do
			UI.text(b, "– " .. line, 12, T.muted, { LayoutOrder = 10 + j, Size = UDim2.new(1, 0, 0, 16), TextTruncate = Enum.TextTruncate.AtEnd, TextWrapped = false })
		end
		if funds then
			UI.text(b, "Starts with " .. UI.money(funds), 12, T.text, { Font = Enum.Font.GothamBold, LayoutOrder = 20 })
		end
		bgCards[id] = b
		b.Activated:Connect(function()
			choice.background = id
			for other, card in pairs(bgCards) do
				card.BackgroundColor3 = other == id and T.cardOn or T.card
			end
		end)
	end

	UI.text(s, "Look", 15, T.text, { Font = Enum.Font.GothamBold, LayoutOrder = 5 })
	local lookGrid = grid(s, UDim2.fromOffset(104, 64), 6)
	local lookButtons = {}
	for i, look in ipairs(Rules.Looks) do
		local b = Instance.new("TextButton")
		b.Text = ""
		b.BackgroundColor3 = T.card
		b.LayoutOrder = i
		b.Parent = lookGrid
		UI.corner(b, 12)
		if look.top then
			local top = UI.frame(b, { Position = UDim2.fromOffset(10, 10), Size = UDim2.fromOffset(26, 18), BackgroundColor3 = look.top })
			UI.corner(top, 4)
			local bottom = UI.frame(b, { Position = UDim2.fromOffset(13, 30), Size = UDim2.fromOffset(20, 20), BackgroundColor3 = look.bottom })
			UI.corner(bottom, 4)
		else
			UI.text(b, "🙂", 26, T.text, { Position = UDim2.fromOffset(8, 12), Size = UDim2.fromOffset(32, 32) })
		end
		UI.text(b, look.name, 12, T.text, { Font = Enum.Font.GothamBold, Position = UDim2.fromOffset(42, 22), Size = UDim2.new(1, -46, 0, 18) })
		lookButtons[look.id] = b
		b.Activated:Connect(function()
			choice.look = look.id
			for other, button in pairs(lookButtons) do
				button.BackgroundColor3 = other == look.id and T.cardOn or T.card
			end
		end)
	end
	lookButtons.own.BackgroundColor3 = T.cardOn
	UI.text(s, "“My avatar” keeps your Roblox look; the others dress it in plain clothes of those colours.", 12, T.muted, { LayoutOrder = 7, AutomaticSize = Enum.AutomaticSize.Y })

	local row = UI.frame(s, { BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, 44), LayoutOrder = 8 })
	local start = UI.button(row, "Start my life in Toronto", T.accent, nil, { Size = UDim2.new(0.6, -6, 1, 0) })
	local back = UI.button(row, "Back", T.card, T.text, { Position = UDim2.new(0.6, 6, 0, 0), Size = UDim2.new(0.4, -6, 1, 0), Visible = list ~= nil and #list.characters > 0 })
	back.Activated:Connect(function()
		show()
	end)
	start.Activated:Connect(function()
		if state.busy then
			return
		end
		local clean, why = Rules.cleanName(name.Text)
		if not clean then
			say(why)
			return
		end
		if not choice.background then
			say("Choose a background")
			return
		end
		state.busy = true
		start.Text = "Moving in…"
		local r = request("chars.create", { name = clean, background = choice.background, look = choice.look })
		state.busy = false
		start.Text = "Start my life in Toronto"
		if r.ok then
			gui.Enabled = false
		else
			say(r.error)
		end
	end)
	if list and not list.canCreate then
		start.Active = false
		start.AutoButtonColor = false
		start.BackgroundColor3 = T.card
		say(list.createWhy or "You can't make a new character right now")
	end
end

---------------------------------------------------------------------------
-- Choosing
---------------------------------------------------------------------------
local function confirmDelete(c)
	clear()
	title.Text = "Delete " .. c.name .. "?"
	subtitle.Text = "Their money, job, home, items and history go with them. This can't be undone from the game."
	local s = scroll()
	UI.text(s, "Type their name to confirm", 15, T.text, { Font = Enum.Font.GothamBold, LayoutOrder = 1 })
	local box = Instance.new("TextBox")
	box.LayoutOrder = 2
	box.Size = UDim2.new(1, 0, 0, 40)
	box.BackgroundColor3 = T.card
	box.TextColor3 = T.text
	box.PlaceholderText = c.name
	box.PlaceholderColor3 = T.muted
	box.Font = Enum.Font.GothamMedium
	box.TextSize = 16
	box.Text = ""
	box.ClearTextOnFocus = false
	box.Parent = s
	UI.corner(box, 10)
	local row = UI.frame(s, { BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, 44), LayoutOrder = 3 })
	local yes = UI.button(row, "Delete", C(200, 60, 60), nil, { Size = UDim2.new(0.5, -6, 1, 0) })
	local no = UI.button(row, "Keep them", T.card, T.text, { Position = UDim2.new(0.5, 6, 0, 0), Size = UDim2.new(0.5, -6, 1, 0) })
	no.Activated:Connect(function()
		show()
	end)
	yes.Activated:Connect(function()
		local r = request("chars.delete", { id = c.id, confirm = box.Text })
		if r.ok then
			show(r)
		else
			say(r.error)
		end
	end)
end

local function showList(list)
	clear()
	title.Text = "TORONTO"
	subtitle.Text = state.overlay and "Your characters. Each has their own life: money, job, home and history." or "One city. Countless lives. Who are you today?"
	local s = scroll()
	if list.savingOff then
		UI.text(s, "Saving is off in this place: characters won't be kept.", 12, T.bad, { LayoutOrder = 0 })
	end
	local g = grid(s, UDim2.new(1 / 3, -8, 0, 210), 1)
	for i, c in ipairs(list.characters) do
		local card = cardIn(g, i, c.id == list.active and T.cardOn or T.card)
		UI.text(card, c.icon .. "  " .. c.name, 18, T.text, { Font = Enum.Font.GothamBlack, TextTruncate = Enum.TextTruncate.AtEnd, TextWrapped = false })
		UI.text(card, c.backgroundName, 12, T.muted)
		UI.text(card, "💼  " .. (c.job or "Looking for work"), 12, T.text, { TextTruncate = Enum.TextTruncate.AtEnd, TextWrapped = false })
		UI.text(card, "🏠  " .. (c.home or "No home"), 12, T.text, { TextTruncate = Enum.TextTruncate.AtEnd, TextWrapped = false })
		UI.text(card, "💵  " .. UI.money(c.balance or 0) .. "   ·   played " .. ago(c.lastPlayed), 12, T.muted)
		local row = UI.frame(card, { BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, 34) })
		if c.id == list.active then
			UI.text(row, "Playing now", 13, T.good, { Font = Enum.Font.GothamBold, Size = UDim2.new(1, 0, 1, 0) })
		else
			local play = UI.button(row, i == 1 and not list.active and "Continue" or "Play", T.accent, nil, { Size = UDim2.new(0.68, -4, 1, 0) })
			play.Activated:Connect(function()
				if state.busy then
					return
				end
				state.busy = true
				play.Text = "…"
				local r = request("chars.select", { id = c.id })
				state.busy = false
				if r.ok then
					gui.Enabled = false
				else
					play.Text = "Play"
					say(r.error)
				end
			end)
			local del = UI.button(row, "Delete", T.panel, T.muted, { Position = UDim2.new(0.68, 4, 0, 0), Size = UDim2.new(0.32, -4, 1, 0), TextSize = 12 })
			del.Activated:Connect(function()
				confirmDelete(c)
			end)
		end
	end
	if #list.characters < (list.slots or Rules.Slots) then
		local new = Instance.new("TextButton")
		new.Text = ""
		new.BackgroundColor3 = T.card
		new.LayoutOrder = 99
		new.Parent = g
		UI.corner(new, 14)
		UI.text(new, "＋", 40, T.accent, { Size = UDim2.new(1, 0, 0.6, 0), TextXAlignment = Enum.TextXAlignment.Center })
		UI.text(new, list.canCreate and "New character" or (list.createWhy or "Not right now"), 13, list.canCreate and T.text or T.muted, {
			Position = UDim2.fromScale(0, 0.6), Size = UDim2.new(1, 0, 0.3, 0), TextXAlignment = Enum.TextXAlignment.Center, Font = Enum.Font.GothamBold,
		})
		new.Activated:Connect(function()
			if list.canCreate then
				showCreate(list)
			else
				say(list.createWhy)
			end
		end)
	end
	UI.text(s, string.format("%d of %d character slots. Characters don't share money, items, homes or jobs.", #list.characters, list.slots or Rules.Slots), 12, T.muted, { LayoutOrder = 2, AutomaticSize = Enum.AutomaticSize.Y })
	waitToken += 1
	if state.overlay and (list.switchWait or 0) > 0 then
		local token, ends = waitToken, os.clock() + list.switchWait
		task.spawn(function()
			while token == waitToken and gui.Enabled do
				local left = math.ceil(ends - os.clock())
				if left <= 0 then
					say("You can switch characters now", true)
					break
				end
				say(string.format("You can switch characters again in %d s", left))
				task.wait(1)
			end
		end)
	end
end

show = function(list)
	list = list or request("chars.list")
	if not list.ok then
		clear()
		say(list.error or "Couldn't load your characters")
		task.delay(2, function()
			if gui.Enabled then
				show()
			end
		end)
		return
	end
	state.list = list
	if #list.characters == 0 then
		showCreate(list)
	else
		showList(list)
	end
end

local function open(overlay)
	state.overlay = overlay
	closeButton.Visible = overlay
	gui.Enabled = true
	show()
end

closeButton.Activated:Connect(function()
	if state.overlay and not player:GetAttribute("ChooseCharacter") then
		gui.Enabled = false
	end
end)

-- The phone's Profile app opens it with this (client-only) event.
local openEvent = Instance.new("BindableEvent")
openEvent.Name = "OpenCharacters"
openEvent.Parent = player
openEvent.Event:Connect(function()
	open(true)
end)

-- Fit small screens.
local scale = Instance.new("UIScale")
scale.Parent = panel
local function fit()
	local v = Workspace.CurrentCamera and Workspace.CurrentCamera.ViewportSize or Vector2.new(1280, 720)
	scale.Scale = math.clamp(math.min(v.X / 760, v.Y / 560), 0.6, 1)
end
fit()
if Workspace.CurrentCamera then
	Workspace.CurrentCamera:GetPropertyChangedSignal("ViewportSize"):Connect(fit)
end

-- Joining: once the city is ready, if the server asks for a choice.
local ready = ReplicatedStorage:WaitForChild("WorldReady", 300)
while ready and not ready.Value do
	ready.Changed:Wait()
end
local function check()
	if player:GetAttribute("ChooseCharacter") then
		open(false)
	elseif not state.overlay then
		gui.Enabled = false
	end
end
player:GetAttributeChangedSignal("ChooseCharacter"):Connect(check)
check()
