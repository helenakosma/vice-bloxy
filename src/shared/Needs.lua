-- Personal needs: what they are, how fast they change and what restores them.
-- Data only: the server (Services/Needs) decides, the phone and HUD show it.
--
-- Every need is 0-100. Needs only change while you're online (your time away
-- is skipped, not caught up), slowly, and low needs only nudge: a gentle
-- reminder, walking a little slower when exhausted. Nothing here costs money,
-- progress or health of the character.
--
-- TEMPORARY TEST VALUES: rates, restores and thresholds are not balanced yet.
local C = Color3.fromRGB

local Needs = {}

Needs.order = { "hunger", "energy", "hygiene", "health", "happiness", "social" }

Needs.info = {
	hunger = { name = "Hunger", icon = "🍔", colour = C(240, 150, 60), low = "Hungry", hint = "Eat or drink something: cafés, the food hall, the Urban Eatery." },
	energy = { name = "Energy", icon = "⚡", colour = C(250, 210, 70), low = "Tired", hint = "Sleep at home, or rest a while at a food court or Sankofa Square. Coffee helps a little." },
	hygiene = { name = "Hygiene", icon = "🧼", colour = C(110, 190, 240), low = "Needs a wash", hint = "Shower at home, or freshen up at the mall washrooms (look for the signs)." },
	health = { name = "Health", icon = "❤️", colour = C(230, 90, 100), low = "Unwell", hint = "Eat well and rest. It recovers on its own when you do." },
	happiness = { name = "Happiness", icon = "😊", colour = C(200, 130, 240), low = "Fed up", hint = "Do something you enjoy: activities, treats, shopping." },
	social = { name = "Social", icon = "💬", colour = C(110, 210, 150), low = "Lonely", hint = "Spend time near other people, or accept an invitation in Activities." },
}

-- Where a new profile starts.
Needs.Start = 80

-- Change per hour online (negative = falls). Health doesn't fall on its own: it
-- follows hunger and energy (below).
Needs.PerHour = {
	hunger = -30,
	energy = -20,
	hygiene = -12,
	health = 0,
	happiness = -10,
	social = -15,
}

-- Health falls while you're starving or exhausted, and slowly comes back
-- otherwise.
Needs.Health = { FallBelow = 15, FallPerHour = -10, RecoverPerHour = 6 }

-- Under this a need counts as low: you get one reminder, and the HUD says so.
Needs.Low = 25
-- Effects of low needs (moderate only).
Needs.Effects = {
	TiredBelow = 12, -- energy under this...
	TiredWalkSpeed = 13.5, -- ...walk at this instead of 16
}

-- Resting: stand still (or sit) inside one of these places. Per hour.
Needs.Rest = {
	places = { "eaton.eatery", "eaton.foodhall", "yonge.dundas" },
	StillStuds = 3, -- moved less than this since the last check counts as resting
	PerHour = { energy = 45, health = 8, happiness = 4 },
}

-- Being near other players. Per hour, with at least one other player within
-- Studs.
Needs.Company = { Studs = 30, PerHour = { social = 18, happiness = 3 } }

-- Freshening up at a washroom (tagged "NeedSpot" anchors with Need = "hygiene").
-- The mall washrooms stay as a public option; homes have a shower (below).
Needs.Wash = { hygiene = 35, happiness = 2, CooldownSeconds = 60 }

-- At home (Services/Housing): sleeping in your bed and showering. Better than
-- the public options, which is part of what a home is for.
Needs.Home = {
	Sleep = { energy = 55, health = 8, happiness = 4, CooldownSeconds = 180, HoldSeconds = 3 },
	Shower = { hygiene = 70, happiness = 3, CooldownSeconds = 60, HoldSeconds = 2 },
	-- Your own furniture: TV, record player, bookshelf (Catalog/Furniture `use`).
	-- One cooldown shared by all three.
	Relax = { happiness = 10, energy = 3, CooldownSeconds = 240, HoldSeconds = 1.5 },
}

-- Food and drink from your inventory (Catalog/Products kind "treat").
Needs.Food = {
	coffee = { hunger = 4, energy = 15 },
	latte = { hunger = 8, energy = 12, happiness = 3 },
	bubbletea = { hunger = 10, energy = 6, happiness = 6 },
	pastry = { hunger = 15, happiness = 4 },
	cookie = { hunger = 8, happiness = 5 },
	chocolate = { hunger = 10, happiness = 8 },
	gelato = { hunger = 10, happiness = 8 },
	juice = { hunger = 8, energy = 6, health = 2 },
	popcorn = { hunger = 12, happiness = 3 },
	pretzel = { hunger = 18 },
	meal = { hunger = 45, energy = 5, health = 3 },
	burger = { hunger = 45, happiness = 4 },
	pizza = { hunger = 25, happiness = 3 },
	sushi = { hunger = 40, health = 3 },
	noodles = { hunger = 45, energy = 4 },
	snacks = { hunger = 10, happiness = 2 },
	water = { hunger = 3, energy = 4, health = 2 },
}

-- Other gains, given by other services.
Needs.Gains = {
	opportunityHappiness = 8, -- finishing a favour, invitation or walk
	-- an opportunity's "social" reward also goes to the social need, scaled:
	opportunitySocialScale = 1.5,
	shoppingHappiness = 3, -- buying something that isn't food
}

return Needs
