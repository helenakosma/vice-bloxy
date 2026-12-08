-- Every number the society's economy runs on, in one place. Balance the game here,
-- not in the services. Values are whole dollars (one currency, shown as $).
--
-- Time scale: one in-game hour is one real minute (the 24-minute day/night cycle),
-- so a full 8-hour shift is 8 real minutes. Weekly costs (rent) come due once per
-- in-game week of a player's own time online.
return {
	-- New players. Characters made from v1 saves keep their balance; new
	-- characters start at 0 and get Characters.StartingFunds below.
	StartingBalance = 0,

	-- Characters (Services/Characters, Catalog/Backgrounds).
	-- TEMPORARY TEST VALUES: not balanced. Starting money by background; paid
	-- once per character as a "starter" transaction. Characters can't give each
	-- other money, so making several characters gains nothing.
	Characters = {
		StartingFunds = {
			student = 300,
			graduate = 450,
			entrepreneur = 900,
			creative = 450,
			fresh_start = 550,
		},
	},

	-- Bank: how much history each player keeps, and how many transaction ids are
	-- remembered so a retried payment can't be applied twice.
	LedgerSize = 100,
	RememberTransactions = 60,

	-- Saving.
	SaveEverySeconds = 120,
	SessionLockSeconds = 300, -- a lock older than this is treated as abandoned

	-- Phone.
	InboxSize = 40, -- notifications kept
	BioMaxLength = 140,

	-- Requests from the phone: at most this many per window per player.
	RequestBurst = 25,
	RequestWindowSeconds = 5,

	-- Wages per in-game hour by career level (used from Milestone 2).
	Wages = {
		retail = { 18, 20, 24, 30, 36, 44 },
		food = { 19, 20, 22, 26, 32, 42 },
		police = { 24, 30, 36, 42, 48, 54, 58 },
		corporate = { 23, 28, 34, 40, 50, 60, 72, 85 },
		entertainment = { 18, 22, 28, 36, 45 },
	},
	ShiftHours = { full = 8, part = 4 },
	DeliveryPerTrip = { min = 18, max = 24 },

	-- Jobs (Milestone 2).
	Employment = {
		MaxOpenApplications = 4,
		ReapplyAfterSeconds = 300, -- after a rejection, per listing
		ReviewSeconds = { 8, 16 }, -- how long the hiring manager takes (random within)
		OfferValidSeconds = 600,
		-- Hiring score needed (0..1) by the level you're hired at; an interview is
		-- requested when you're within InterviewBand of it (or always for level 3+).
		HireThreshold = { 0.4, 0.5, 0.6, 0.66, 0.72, 0.78 },
		InterviewBand = 0.15,
		-- Pay: hourly wage x hours on shift x (FloorShare + (1 - FloorShare) x performance).
		FloorShare = 0.5,
		-- Tasks expected per in-game hour for full performance.
		ExpectedPerHour = { food = 1.0, retail = 1.5 },
		-- Leaving the workplace for this long ends your shift.
		AwaySeconds = 45,
		-- Promotion: shifts at your current level and average performance needed.
		PromotionShifts = { 2, 3, 4, 5, 6, 8, 10 },
		PromotionPerformance = 0.7,
		-- Café customers leave after waiting this long (seconds): in the queue before
		-- anyone takes their order, then again once it's taken. TEMPORARY TEST VALUES.
		CustomerPatience = { queue = 100, served = 120 },
		-- Tips at the café by how fast the order was handed over (seconds).
		Tips = { { 40, 6 }, { 70, 4 }, { math.huge, 2 } },
		-- Deliveries: base + per stud of distance, and the courier level bonus.
		DeliveryBase = 8,
		DeliveryPerStud = 0.016,
		DeliveryLevelBonus = { 1, 1.1, 1.2 },
		DeliveryDistance = { 250, 1000 },
	},

	-- Weekly rent by home type (Milestone 4).
	RentPerWeek = {
		dorm = 90,
		sharedRoom = 125,
		budgetStudio = 225,
		standard = 350,
		premium = 550,
		luxury = 875,
		penthouse = 1600,
	},
	RentGraceWeeks = 3,

	-- Education (Milestone 3).
	TuitionPerCourse = 120,
	CoursesPerDegree = 24,

	-- Shopping (Eaton Centre stores; Services/Shopping, Catalog/Products).
	-- TEMPORARY TEST VALUES: not balanced against wages or rent yet.
	Shopping = {
		Prices = { tiny = 5, small = 15, medium = 40, large = 90, premium = 240, luxury = 900 },
		BasketMax = 6, -- items you can carry to the till at once
		ReachStuds = 12, -- how close you must be to pick something up or pay
		LeaveStuds = 70, -- walk this far from the store with an unpaid basket and it's put back
		InventoryMax = 120, -- different items kept in your inventory (oldest dropped)
		TreatSeconds = 90, -- how long you hold a drink or a snack
		BagSeconds = 240, -- how long you carry a shopping bag
	},

	-- Furniture ordered to your home (Catalog/Furniture, Services/Housing).
	-- TEMPORARY TEST VALUES: not balanced yet. Delivered at once; there's no
	-- selling back yet. MaxOwned is per character (placed or in storage),
	-- MaxPlaced per home (each item adds up to 6 parts to your interior).
	Furniture = {
		Prices = { small = 40, medium = 90, large = 180, premium = 320 },
		MaxOwned = 30,
		MaxPlaced = 20,
	},

	-- Opportunities (favours, social invitations, pet walks: Catalog/Opportunities,
	-- Services/Opportunities). TEMPORARY TEST VALUES: not balanced yet. Social
	-- invitations deliberately pay nothing: they give relationship and social.
	Opportunities = {
		Money = { favourSmall = 25, petWalk = 30, intro = 40 },
		ArriveStuds = 28, -- default "you're there" distance when a place gives none
		-- Offers: people you know ask you directly (Services/Opportunities,
		-- run by Services/Clock). At most one new offer per EverySeconds per
		-- character, at most Max open at once, each lasting LifeSeconds. Not
		-- now (declining) quiets that one for DeclineQuietSeconds; no penalty.
		Offers = {
			FirstAfterSeconds = 120, -- after a character starts playing
			EverySeconds = 180,
			Max = 3,
			LifeSeconds = 600, -- 10 real minutes = 10 in-game hours
			DeclineQuietSeconds = 30 * 60,
		},
		StayGraceStuds = 40, -- how far you can wander during a "stay" before the clock pauses
	},
}
