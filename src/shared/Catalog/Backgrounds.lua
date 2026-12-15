-- Starting backgrounds: who a new character is when they arrive in Toronto.
-- Data only. Services/Characters applies one when a character is created.
--
-- Rules (Master directive, Part II):
--   * Balanced: each gives something real and gives something up. None is
--     best for everything, and none closes a path. Any background can take any
--     job, course, home or business later.
--   * Every effect uses a system that exists today:
--       funds       starting money (Shared/Economy Characters.StartingFunds,
--                   TEMPORARY TEST VALUES)
--       home        a starter home id (Catalog/Homes), rent-free
--       degree      a degree on file, which the hiring managers weigh
--                   (Services/Hiring "Education")
--       experience  earlier shifts by industry, weighed as experience and
--                   work history by the hiring managers
--       enrolment   enrolled at a school (shown on the profile; the
--                   education system builds on it)
--       contacts    people the character already knows (relationship points
--                   with opportunity givers)
--       intro       an optional first opportunity (Catalog/Opportunities)
--   * strengths / tradeoffs are shown on the creation screen as they are.
local Backgrounds = {}

Backgrounds.order = { "student", "graduate", "entrepreneur", "creative", "fresh_start" }

Backgrounds.list = {
	student = {
		name = "University student",
		icon = "🎓",
		blurb = "First year at TMU, with a room in residence on Church St. Money's tight, but campus and the Eaton Centre jobs are a short walk away.",
		strengths = { "Lives on campus, minutes from class and the first jobs", "Enrolled at TMU" },
		tradeoffs = { "The smallest savings", "No work experience yet" },
		home = "home.tmu_residence",
		enrolment = { school = "TMU", program = "First year, undeclared" },
		intro = "intro.student",
	},
	graduate = {
		name = "Recent graduate",
		icon = "📜",
		blurb = "Degree in hand and a studio on Front St East, across from St Lawrence Market. Hiring managers notice the degree.",
		strengths = { "A degree on file (hiring managers weigh it)", "Your own studio" },
		tradeoffs = { "Modest savings", "No work history yet" },
		home = "home.market_square",
		degree = { name = "Bachelor of Arts", school = "University of Toronto" },
		intro = "intro.graduate",
	},
	entrepreneur = {
		name = "Aspiring entrepreneur",
		icon = "💼",
		blurb = "Savings put aside for a business idea, and a studio by St Lawrence Market while you work out what the city wants to buy.",
		strengths = { "The most starting money", "Your own studio" },
		tradeoffs = { "No degree", "No work history" },
		home = "home.market_square",
		intro = "intro.entrepreneur",
	},
	creative = {
		name = "Creative",
		icon = "🎨",
		blurb = "You came for the city itself: its streets, its people, its waterfront. You already know a few people downtown.",
		strengths = { "Already knows Maya, Jordan and Priya", "Your own studio" },
		tradeoffs = { "Modest savings", "No degree and no work history" },
		home = "home.market_square",
		contacts = { maya = 15, jordan = 15, priya = 15 },
		intro = "intro.creative",
	},
	fresh_start = {
		name = "Fresh start",
		icon = "🌱",
		blurb = "New city, clean slate. You've worked café and shop jobs before, and you've saved a little to get going.",
		strengths = { "Earlier café and retail shifts (hiring managers count them)", "Your own studio" },
		tradeoffs = { "No degree", "Modest savings" },
		home = "home.market_square",
		experience = { food = 2, retail = 2 },
		intro = "intro.fresh",
	},
}

return Backgrounds
