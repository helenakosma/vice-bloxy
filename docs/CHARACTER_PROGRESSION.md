# Character progression

Part of the [Game Design Document](GAME_DESIGN_DOCUMENT.md). Covers accounts and characters, backgrounds, arrival, the progression dimensions, skills, education, careers, ambitions and personal history.

## 1. Accounts and characters (implemented 2026-12-06, not yet tested in Studio)

**Code:** `src/shared/Characters.lua` (rules, migration), `src/server/Services/PlayerData.lua` (saving), `src/server/Services/Characters.lua` (making, choosing, switching, spawning), `src/client/CharacterSelect.client.lua` (the screen). Tests: `luau tools/tests/characters_test.luau`.

### What belongs where

| Account (shared by all characters) | Character (one life each) |
|---|---|
| slots (3 free; up to `MaxSlots`) | name, look, background, created, last played |
| restrictions (moderation, penalties: apply to every character) | money and ledger, transit card |
| one-time claims (`claims`) | job, applications, experience, skills |
| account achievements (later) | education, degrees, enrolment |
| deletion log; last switch and delete times | home lease, decoration |
| (later) accessibility settings, eligible cosmetics | inventory, needs, relationships, opportunities, personal history, phone settings and inbox |

Roblox friends, moderation and anti-exploit state come from Roblox and the account, never from a character.

### Rules (all enforced on the server)

| Rule | Value (provisional) | Why |
|---|---|---|
| Free slots | 3 | Directive |
| Switch cooldown | 120 s (not on join) | No hopping to dodge something |
| Busy check | no switch mid-shift or with an unpaid basket | No half-finished transactions across characters |
| Making a character while playing | counts as a switch (same checks) | |
| Wait after deleting before making a new one | 15 min | Stops churn (gains nothing anyway) |
| Deleted characters kept | 7 days (in `trash`), then purged | Support can restore a mistake |
| Delete confirmation | type the exact name; can't delete the active one | |
| Names | 2 to 20 letters, spaces, hyphens, apostrophes; Roblox text filter (public) | Shown overhead to everyone |
| Transfers between own characters | none | Directive (no alt funnelling) |
| Starting money | per character, paid once with transaction id `starter:<charId>` | Idempotent; no transfers, so no farming |

### Saving

One DataStore key per user in `Profiles_v2` holds the account and every character under one session lock: `{ version = 2, account, characters = { c1 = …, c2 = … }, order, active, nextId, trash }`. A character is exactly the v1 profile body plus `character` and `history`, so every existing service reads the active character with `PlayerData.get(player)` unchanged.

**Migration:** on a player's first join after this change, their `Profiles_v1` save (if any) is read under its own lock, copied into a new v2 record as character `c1` (named after their Roblox display name, background "fresh start", their money, job and everything else kept), and written to `Profiles_v2`. v1 is only marked `migratedV2` and its lock released. `Characters.toV1` turns any character back into a v1 profile if the change ever has to be undone. The migration and the reverse are covered by the tests.

### Joining and switching

- Joining: one character → straight in. None → the creation screen. Several → the character screen, last played first.
- No avatar exists in the world until a character is chosen (`CharacterAutoLoads` stays off; Services/Characters loads and respawns avatars). The avatar wears the character's look, and its overhead name is the character's name.
- Switching (phone → Profile → Switch character): the current character is put away (leaving hooks: shifts paid out, the home copy removed, needs brought up to date), the new one loaded and respawned at the arrival point.

### Appearance

"My avatar" keeps the player's Roblox look. Five presets (Casual, Smart, Sporty, Earthy, Bright) dress the same avatar in plain clothes of those colours: classic and layered clothing are taken off, and the head, skin, hair and other accessories are kept. It needs no asset ids. Clothing bought in shops doesn't change the look yet (planned: wardrobe).

## 2. Backgrounds

`src/shared/Catalog/Backgrounds.lua`. Every effect uses a system that exists today. Starting money is a temporary test value (`Economy.Characters.StartingFunds`).

| Background | Starts with | Gives up | Home | First opportunity |
|---|---|---|---|---|
| University student | enrolled at TMU; $300 | smallest savings; no experience | residence room, Church St (downtown) | First week at TMU |
| Recent graduate | a degree on file (hiring weighs it); $450 | modest savings; Finch commute | studio at Finch | Grad to the grind |
| Aspiring entrepreneur | the most money, $900 | no degree, no work history; Finch commute | studio at Finch | Read the market |
| Creative | knows Maya, Jordan and Priya (relationship 15 each); $450 | no degree, no work history; Finch commute | studio at Finch | Sketch the city |
| Fresh start | earlier café and retail shifts (2 each, weighed in hiring); $550 | no degree; Finch commute | studio at Finch | A clean slate |

None closes a path: every job, course, home and (later) business is open to all of them. **Known gap:** the creative's head start (contacts) matters less than the others until relationships unlock opportunities and creative careers exist (Phase 7). The student's enrolment does nothing until the education system exists.

## 3. Arrival and the first 15 minutes

- **Arrival point:** Yonge & Dundas (Sankofa Square), the documented temporary arrival until Pearson is built (`Catalog/Locations.ARRIVAL`). The mainland is not extended for onboarding.
- **Phone helper:** one welcome notification with the character's name, their home and their intro opportunity. Nothing else is pushed.
- **Intro opportunity** (optional, in Activities, listed first): 2 or 3 steps ending in real progress. Moving in (entering the home for the first time), sending a job application, buying a transit card or walking part of the city. It pays $40 (test value) and adds a personal history entry.
- **Immediate freedom:** nothing is locked behind the intro.

Expected first accomplishment: student, about 3 to 5 minutes (the residence is a few blocks from the arrival); everyone else, about 8 to 12 minutes including the Line 1 ride north. **These are estimates, not measured.**

## 4. Progression dimensions (no universal level)

| Dimension | Tracked now | Planned |
|---|---|---|
| Professional experience | shifts per industry, tasks (skills per industry), promotions, job history | named skills with stated effects (Architecture §3.5) |
| Education | degrees list, enrolment record | courses, certifications, apprenticeships, played as gameplay |
| Qualifications | – | licences and certificates that unlock opportunities, not just pay |
| Finances | balance, ledger | savings, credit, property |
| Creative work | – | portfolios, commissions |
| Community | opportunity social points, relationships per NPC | organizations, events hosted |
| Business | – | businesses owned and run |
| Exploration | – | places discovered, districts visited |
| Recreation mastery | – | per activity, casual then ranked |
| Personal history | events list (below) | ambitions completed, collections |

**Skill = player ability + character experience + qualifications.** Work loops already score what the player actually does (café order speed, delivery times). Stats tip hiring decisions but never complete a task for the player.

## 5. Careers and education (design)

- Branching ladders. Switching careers keeps experience in the old industry, and nothing locks a character in.
- Technical, management, entrepreneurship, consulting and mentoring branches. Promotions change responsibilities, not just pay.
- Education ranges from short certifications to university, college and apprenticeships. It is enjoyable gameplay (assessments that test something), and qualifications open doors as well as raising pay.
- Industries are added one at a time, with real gameplay each ([Gameplay roadmap](GAMEPLAY_ROADMAP.md)).

## 6. Ambitions (planned)

Optional, player-chosen long goals (waterfront penthouse, ferry captain, fashion brand, island cottage). Shown as a few milestones made of existing opportunities and systems, never a mandatory chain. Completing one goes into personal history.

## 7. Personal history (implemented, not yet tested)

`Services/History.lua`. Each character keeps up to 60 entries (the arrival entry always stays): arrived (with background), moved in, first job, first favour, first invitation or pet walk, intro completed. Entries are private until the player marks them shown (Profile → Your story). No reputation details and nothing about other players go in. Public profiles of other players (where shown entries appear) come with the social systems.
