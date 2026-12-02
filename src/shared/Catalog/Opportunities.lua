-- Opportunities: things to do in the city that aren't a job shift. Personal
-- favours, social invitations, pet walks, later community events and
-- player-made requests. Data only: the server (Services/Opportunities) runs
-- them, validates every step and gives the rewards; the phone lists them.
--
-- Each opportunity:
--   kind      "favour" | "social" | "pet"
--   giver     { id, name } the NPC asking (relationships are kept per giver)
--   title, blurb
--   steps     in order; each is one of
--     { type = "visit", location = "<location id>", text = "..." }
--         be within the place's radius
--     { type = "item", product = "<Catalog/Products id>", near = "<location>"?, text }
--         have one in your inventory (bought in any store that sells it);
--         `near` only points the marker at a store that has it
--     { type = "deliver", location = "...", product = "...", text = "..." }
--         be at the place with the item; it's handed over (taken from you)
--     { type = "stay", location = "...", seconds = n, text = "..." }
--         spend n seconds there (the clock pauses while you're away)
--     { type = "route", locations = { ... }, text = "..." }
--         pass each place in order (a walk)
--   companion "dog"   while active, a dog walks with you (lightweight, local)
--   rewards   { money = <TEST VALUE>, relationship = n, social = n }
--             money comes from Shared/Economy.Opportunities (TEMPORARY TEST
--             VALUES, not balanced); some opportunities give no money at all
--   cooldown  seconds before the same one is offered again
--
-- Locations are ids from Catalog/Locations (never coordinates).
local Opportunities = {}

Opportunities.list = {
	["favour.latte.maya"] = {
		kind = "favour",
		giver = { id = "maya", name = "Maya" },
		title = "Maya's latte run",
		blurb = "Maya's stuck at her desk near Yonge & Dundas. Could you grab her a latte from a café and bring it over?",
		steps = {
			{ type = "item", product = "latte", near = "eaton.cafe", text = "Buy a latte at a café in the Eaton Centre" },
			{ type = "deliver", location = "yonge.dundas", product = "latte", text = "Bring it to Maya at Yonge & Dundas" },
		},
		rewards = { moneyKey = "favourSmall", relationship = 10, social = 5 },
		cooldown = 20 * 60,
	},
	["social.foodhall.jordan"] = {
		kind = "social",
		giver = { id = "jordan", name = "Jordan" },
		title = "Lunch with Jordan",
		blurb = "Jordan's grabbing food at Queen Street Market Hall and asked if you want to join. No pressure!",
		steps = {
			{ type = "visit", location = "eaton.foodhall", text = "Meet Jordan at Queen Street Market Hall" },
			{ type = "stay", location = "eaton.foodhall", seconds = 60, text = "Hang out for a bit" },
		},
		rewards = { relationship = 15, social = 20 },
		cooldown = 30 * 60,
	},
	["pet.walk.biscuit"] = {
		kind = "pet",
		giver = { id = "priya", name = "Priya" },
		title = "Walk Biscuit",
		blurb = "Priya needs someone to take her dog Biscuit for a walk. Meet her at Yonge & Dundas.",
		companion = "dog",
		steps = {
			{ type = "visit", location = "yonge.dundas", text = "Meet Priya and Biscuit at Yonge & Dundas" },
			{ type = "route", locations = { "station.dundas", "station.college" }, text = "Walk Biscuit up Yonge Street" },
			{ type = "visit", location = "yonge.dundas", text = "Bring Biscuit back to Priya" },
		},
		rewards = { moneyKey = "petWalk", relationship = 10, social = 10 },
		cooldown = 20 * 60,
	},
}

-- How many can be active at once (one: keeps the phone and the marker simple).
Opportunities.MAX_ACTIVE = 1

return Opportunities
