-- Opportunities app: favours, invitations and pet walks from people around the
-- city (Services/Opportunities). Shows what you're doing now (the step, how
-- far, drop it), what people you know have asked you (yes / not now, before
-- it runs out) and what's on offer around the city (accept). Everything is
-- checked on the server; the app only asks.
local Players = game:GetService("Players")

local UI = require(script.Parent.Parent.PhoneUI)

local KIND = {
	favour = { icon = "🤝", label = "Favour" },
	social = { icon = "☕", label = "Invitation" },
	pet = { icon = "🐕", label = "Pet care" },
	intro = { icon = "⭐", label = "Getting started" },
}

local function distanceTo(target)
	local char = Players.LocalPlayer.Character
	local root = char and char:FindFirstChild("HumanoidRootPart")
	if not (root and target) then
		return nil
	end
	-- Flat distance in walking metres (0.28 m a stud, as the subway guide), so the
	-- height of a home's interior (stacked high above the street) doesn't count.
	return (Vector2.new(root.Position.X, root.Position.Z) - Vector2.new(target.x, target.z)).Magnitude * 0.28
end

local function leftText(s)
	if s >= 60 then
		return string.format("%d min left to say yes", math.ceil(s / 60))
	end
	return string.format("%d s left to say yes", math.max(0, s))
end

local function waitText(s)
	if s >= 60 then
		return string.format("back in %d min", math.ceil(s / 60))
	end
	return string.format("back in %d s", s)
end

return {
	id = "opps",
	name = "Activities",
	icon = "✨",
	colour = Color3.fromRGB(240, 150, 60),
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
		local function act(action, args)
			local r = api.request(action, args)
			if not r.ok then
				api.toast(r.error or "Couldn't do that")
			end
			render()
		end

		-- Each render waits on the server; a newer one (e.g. the server's push
		-- right after you tap Accept) supersedes it, so the page never doubles up.
		local generation = 0
		render = function()
			generation += 1
			local mine = generation
			local r = api.request("opps.get")
			if mine ~= generation then
				return
			end
			clear()
			if not r.ok then
				UI.text(scroll, r.error or "Couldn't load", 13, theme.muted)
				return
			end
			-- What you're doing now.
			local now = UI.card(scroll, theme, 1)
			if r.active then
				local a = r.active
				local kind = KIND[a.kind] or KIND.favour
				UI.text(now, kind.icon .. "  " .. a.title, 17, theme.text, { Font = Enum.Font.GothamBlack })
				UI.text(now, string.format("Step %d of %d · for %s", a.step, a.steps, a.giver), 12, theme.muted)
				UI.text(now, a.text, 14, theme.text, { AutomaticSize = Enum.AutomaticSize.Y })
				local extra = {}
				local d = distanceTo(a.target)
				if d and a.targetName then
					table.insert(extra, string.format("%s · %d m away", a.targetName, math.floor(d)))
				end
				if a.stayLeft then
					table.insert(extra, string.format("%d s to go (stay nearby)", a.stayLeft))
				end
				if a.routeLeg then
					table.insert(extra, string.format("Stop %d of %d", a.routeLeg[1], a.routeLeg[2]))
				end
				if #extra > 0 then
					UI.text(now, table.concat(extra, "  ·  "), 12, theme.good, { AutomaticSize = Enum.AutomaticSize.Y })
				end
				local drop = UI.button(now, "Drop it", theme.card, theme.muted, { Size = UDim2.new(1, 0, 0, 32) })
				drop.MouseButton1Click:Connect(function()
					act("opps.abandon")
				end)
			else
				UI.text(now, "Nothing on right now", 16, theme.text, { Font = Enum.Font.GothamBold })
				UI.text(now, "People around the city could use a hand, or want company. Pick one below: you can drop it any time.", 12, theme.muted, { AutomaticSize = Enum.AutomaticSize.Y })
			end
			-- People you know asking you directly.
			local order = 2
			local offers = r.offers or {}
			if #offers > 0 then
				UI.text(scroll, "Asked you", 15, theme.text, { Font = Enum.Font.GothamBold, LayoutOrder = order })
				for _, o in ipairs(offers) do
					order += 1
					local card = UI.card(scroll, theme, order)
					local kind = KIND[o.kind] or KIND.favour
					UI.text(card, kind.icon .. "  " .. o.title, 15, theme.text, { Font = Enum.Font.GothamBold })
					UI.text(card, o.giver .. " asked · " .. leftText(o.expiresIn), 11, theme.muted)
					UI.text(card, o.blurb, 12, theme.text, { AutomaticSize = Enum.AutomaticSize.Y })
					UI.text(card, o.rewards, 12, theme.good, { AutomaticSize = Enum.AutomaticSize.Y })
					if r.active then
						UI.text(card, "Finish or drop what you're doing to say yes", 12, theme.muted, { AutomaticSize = Enum.AutomaticSize.Y })
					else
						local yes = UI.button(card, "Yes", Color3.fromRGB(240, 150, 60), nil, { Size = UDim2.new(1, 0, 0, 34) })
						yes.MouseButton1Click:Connect(function()
							act("opps.accept", { id = o.id })
						end)
					end
					local no = UI.button(card, "Not now", theme.card, theme.muted, { Size = UDim2.new(1, 0, 0, 30) })
					no.MouseButton1Click:Connect(function()
						act("opps.decline", { id = o.id })
					end)
				end
				order += 1
			end
			UI.text(scroll, string.format("Around the city  ·  social %d", r.social or 0), 15, theme.text, { Font = Enum.Font.GothamBold, LayoutOrder = order })
			for i, o in ipairs(r.list) do
				local card = UI.card(scroll, theme, order + i)
				local kind = KIND[o.kind] or KIND.favour
				UI.text(card, kind.icon .. "  " .. o.title, 15, theme.text, { Font = Enum.Font.GothamBold })
				UI.text(card, kind.label .. " · " .. o.giver .. (o.times > 0 and string.format(" · done %d×", o.times) or ""), 11, theme.muted)
				UI.text(card, o.blurb, 12, theme.text, { AutomaticSize = Enum.AutomaticSize.Y })
				UI.text(card, o.rewards, 12, theme.good, { AutomaticSize = Enum.AutomaticSize.Y })
				if o.active then
					UI.text(card, "In progress", 12, theme.muted)
				elseif o.waitSeconds > 0 then
					UI.text(card, "Thanks for last time · " .. waitText(o.waitSeconds), 12, theme.muted)
				elseif not r.active then
					local accept = UI.button(card, "Accept", Color3.fromRGB(240, 150, 60), nil, { Size = UDim2.new(1, 0, 0, 34) })
					accept.MouseButton1Click:Connect(function()
						act("opps.accept", { id = o.id })
					end)
				end
			end
		end

		api.onPush("opp", function()
			if page.Visible then
				render()
			end
		end)
		return { refresh = render }
	end,
}
