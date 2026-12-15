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
--     { type = "check", check = "<name>", location = "..."?, text = "..." }
--         something true about the character's life, checked by the server
--         (Services/Opportunities CHECKS): "movedIn" (been inside their home),
--         "appliedJob" (sent a job application or has a job), "employed",
--         "transitCard"; `location` only points the marker
--   companion "dog"   while active, a dog walks with you (lightweight, local)
--   rewards   { money = <TEST VALUE>, relationship = n, social = n }
--             money comes from Shared/Economy.Opportunities (TEMPORARY TEST
--             VALUES, not balanced); some opportunities give no money at all
--   cooldown  seconds before the same one is offered again
--   once      true: done once per character, never offered again
--   background  only offered to characters with this background
--   intro     true: one of the optional first things to do (listed first)
--   offer     true: only ever offered (by its giver, through the phone), never
--             listed for anyone to pick; it expires if not accepted
--   minRelationship  the giver only asks once your relationship with them
--             is at least this (from favours, intros, a background's contacts)
--   hours     { from, to } in-game hours when it can be offered (wraps
--             past midnight); it can be done at any time once accepted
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

-- First things to do, one per background (Catalog/Backgrounds `intro`). Each
-- is optional, takes about 10-15 minutes, and ends in something real: moved
-- in, a job application sent, part of the city seen.
local function intro(id, giver, title, blurb, steps)
	Opportunities.list[id] = {
		kind = "intro",
		intro = true,
		once = true,
		giver = giver,
		title = title,
		blurb = blurb,
		steps = steps,
		rewards = { moneyKey = "intro", relationship = 10, social = 10 },
		background = id:match("^intro%.(.+)$") == "fresh" and "fresh_start" or id:match("^intro%.(.+)$"),
	}
end

local MOVE_IN_RES = { type = "check", check = "movedIn", location = "home.tmu_residence", text = "Drop your bags at your room: the DCC Residence on Church St, just north of Dundas" }
local MOVE_IN_STUDIO = { type = "check", check = "movedIn", location = "home.market_square", text = "Get to your studio on Front St East, across from St Lawrence Market, and go inside" }
local APPLY = { type = "check", check = "appliedJob", text = "Apply for a job in the phone's Jobs app" }

intro("intro.student", { id = "sam", name = "Sam (residence don)" }, "First week at TMU",
	"Sam runs your floor in residence. Settle in, find campus, and line up some part-time work.", {
		MOVE_IN_RES,
		{ type = "visit", location = "tmu.campus", text = "Find the Student Learning Centre on Yonge St" },
		APPLY,
	})
intro("intro.graduate", { id = "alex", name = "Alex (career centre)" }, "Grad to the grind",
	"Alex from your old career centre says the Eaton Centre is hiring. Get settled and send an application.", {
		MOVE_IN_STUDIO,
		{ type = "visit", location = "eaton.threads", text = "Head up Yonge to the Eaton Centre and see Metro Threads" },
		APPLY,
	})
intro("intro.entrepreneur", { id = "dana", name = "Dana (small-business mentor)" }, "Read the market",
	"Dana's advice: before you sell anything, watch what people buy. Walk the busiest spots downtown.", {
		{ type = "route", locations = { "yonge.dundas", "eaton.foodhall", "eaton.eatery" }, text = "See where people spend: Yonge & Dundas, the food hall, the Urban Eatery" },
		MOVE_IN_STUDIO,
	})
intro("intro.creative", { id = "maya", name = "Maya" }, "Sketch the city",
	"Maya wants to see the city through your eyes. Walk from Yonge & Dundas down to the lake.", {
		{ type = "route", locations = { "yonge.dundas", "union.station", "waterfront.queens_quay" }, text = "Walk south: Yonge & Dundas, Union Station, the waterfront" },
		MOVE_IN_STUDIO,
	})
intro("intro.fresh", { id = "jordan", name = "Jordan" }, "A clean slate",
	"Jordan moved here last year and knows the drill: a transit card, a place to sleep, a job.", {
		{ type = "check", check = "transitCard", location = "station.dundas", text = "Buy a Transit Card at a station's ticket machine" },
		MOVE_IN_STUDIO,
		APPLY,
	})

-- Offers: people you know ask you directly. Follow-ups to the first favours,
-- the intros and the creative background's contacts.
local function offer(id, def)
	def.offer = true
	def.cooldown = def.cooldown or 40 * 60
	Opportunities.list[id] = def
end

offer("offer.maya.dinner", {
	kind = "favour",
	giver = { id = "maya", name = "Maya" },
	title = "Maya's late night",
	blurb = "Maya's still at her desk on a deadline and hasn't eaten. Could you bring her a meal from a food court?",
	minRelationship = 10,
	hours = { 17, 23 },
	steps = {
		{ type = "item", product = "meal", near = "eaton.eatery", text = "Buy a meal at a food court (the Urban Eatery has plenty)" },
		{ type = "deliver", location = "yonge.dundas", product = "meal", text = "Bring it to Maya at Yonge & Dundas" },
	},
	rewards = { moneyKey = "favourSmall", relationship = 10, social = 5 },
})
offer("offer.jordan.coffee", {
	kind = "social",
	giver = { id = "jordan", name = "Jordan" },
	title = "Coffee with Jordan",
	blurb = "Jordan's got a free hour this morning and wants to catch up over coffee in the Eaton Centre.",
	minRelationship = 10,
	hours = { 7, 12 },
	steps = {
		{ type = "visit", location = "eaton.cafe", text = "Meet Jordan at the café in the Eaton Centre" },
		{ type = "stay", location = "eaton.cafe", seconds = 45, text = "Catch up for a bit" },
	},
	rewards = { relationship = 10, social = 15 },
})
offer("offer.priya.evening", {
	kind = "pet",
	giver = { id = "priya", name = "Priya" },
	title = "Biscuit's evening walk",
	blurb = "Priya's working late. Biscuit needs his evening walk down to Queen and back.",
	minRelationship = 10,
	hours = { 17, 22 },
	companion = "dog",
	steps = {
		{ type = "visit", location = "yonge.dundas", text = "Pick up Biscuit at Yonge & Dundas" },
		{ type = "route", locations = { "station.queen", "station.dundas" }, text = "Walk Biscuit down to Queen and back" },
		{ type = "visit", location = "yonge.dundas", text = "Bring Biscuit back to Priya" },
	},
	rewards = { moneyKey = "petWalk", relationship = 10, social = 10 },
})
offer("offer.sam.study", {
	kind = "social",
	giver = { id = "sam", name = "Sam (residence don)" },
	title = "Study group at the SLC",
	blurb = "Sam's floor is studying together at the Student Learning Centre this afternoon. Come along?",
	minRelationship = 10,
	hours = { 13, 21 },
	steps = {
		{ type = "visit", location = "tmu.campus", text = "Meet the study group at the Student Learning Centre" },
		{ type = "stay", location = "tmu.campus", seconds = 60, text = "Study together for a while" },
	},
	rewards = { relationship = 10, social = 15 },
})
offer("offer.dana.prices", {
	kind = "favour",
	giver = { id = "dana", name = "Dana (small-business mentor)" },
	title = "Price check for Dana",
	blurb = "Dana's advising a new café and wants to know what the Eaton Centre's food places are like right now.",
	minRelationship = 10,
	hours = { 10, 19 },
	steps = {
		{ type = "route", locations = { "eaton.foodhall", "eaton.cafe", "eaton.eatery" }, text = "Look in at the food hall, the café and the Urban Eatery" },
	},
	rewards = { moneyKey = "favourSmall", relationship = 10, social = 5 },
})
offer("offer.alex.interview", {
	kind = "social",
	giver = { id = "alex", name = "Alex (career centre)" },
	title = "Interview practice with Alex",
	blurb = "Alex can run through interview questions with you over lunch at Queen Street Market Hall.",
	minRelationship = 10,
	hours = { 11, 15 },
	steps = {
		{ type = "visit", location = "eaton.foodhall", text = "Meet Alex at Queen Street Market Hall" },
		{ type = "stay", location = "eaton.foodhall", seconds = 45, text = "Practise a few questions" },
	},
	rewards = { relationship = 10, social = 10 },
})

-- How many can be active at once (one: keeps the phone and the marker simple).
Opportunities.MAX_ACTIVE = 1

return Opportunities
