-- Personal history: the meaningful moments of each character's life (arrived,
-- moved in, first job, first favour, ...). Kept per character, private unless
-- the player chooses to show an entry on their profile. Only facts the game
-- recorded go in; nothing sensitive (no reputation details, no other players).
--
--   History.add(player, kind, text)        always adds
--   History.first(player, kind, text)      adds only the first time for `kind`
-- Router: "history.get" -> { entries }, "history.show" { i, show } (pick what's
-- public; the profile shows public entries only).
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Characters = require(ReplicatedStorage.Shared.Characters)
local PlayerData = require(script.Parent.PlayerData)

local History = {}

function History.add(player, kind, text)
	local data = PlayerData.get(player)
	if not data then
		return
	end
	Characters.addHistory(data, kind, text, os.time())
end

function History.first(player, kind, text)
	local data = PlayerData.get(player)
	if data and not Characters.hasHistory(data, kind) then
		Characters.addHistory(data, kind, text, os.time())
	end
end

function History.start(Router)
	Router.on("history.get", function(player)
		return { entries = PlayerData.get(player).history or {} }
	end)
	Router.on("history.show", function(player, args)
		local list = PlayerData.get(player).history or {}
		local i, show = args.i, args.show
		if type(i) ~= "number" or i % 1 ~= 0 or not list[i] or type(show) ~= "boolean" then
			return nil, "Bad request"
		end
		list[i].pub = show
		return { entries = list }
	end)
end

return History
