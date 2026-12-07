# Opportunity engine

Part of the [Game Design Document](GAME_DESIGN_DOCUMENT.md). The opportunity engine is foundational: it is how players find things to do, and how established players eventually create things for others.

## 1. Rules (binding)

- Template- and rule-based. No generative AI and no continuous per-NPC reasoning.
- Stable ids, server validation of every step, no duplicate rewards, declining or dropping without punishment, no notification spam.
- Not everything pays money: relationships, social standing, experience, items, access and history are rewards too.
- Found through the phone, and also through exploration, NPCs, friends, businesses, organizations and public events.

## 2. What exists (Services/Opportunities, Catalog/Opportunities)

**Verified in Studio (single player):** favours, social invitations, pet walks. **Implemented, not yet tested:** intro opportunities and the `check` step (2026-12-06); offers with expiry, relationship and time-of-day gates (2026-12-06, on `Services/Clock`).

| Part | Now |
|---|---|
| Templates | Data in `Catalog/Opportunities`: kind, giver (NPC id and name), steps, rewards (money key into `Economy.Opportunities.Money`, relationship, social), cooldown, `once`, `background`, `intro`, `offer`, `minRelationship`, `hours` |
| Step types | `visit`, `item`, `deliver`, `stay`, `route`, `check` (facts about the character's life: `movedIn`, `appliedJob`, `employed`, `transitCard`) |
| Places | Location ids only (`Catalog/Locations`), never coordinates |
| Eligibility | background match; `once` per character; cooldown per opportunity; for offers also relationship with the giver, in-game hours, not declined recently, not on a shift |
| Validation | one bounded loop (1 s) over players with an active opportunity; position checks against the location registry; items checked and taken from the inventory on the server |
| Rewards | money through `Economy.pay` with id `opp:<id>:<n>` (paid once per completion); relationship per giver; social points; needs gains; history entry (first of each kind, every intro) |
| Discovery | phone app "Activities" ("Asked you" offers first, then "Around the city"), world marker (`client/OpportunityGuide`), a phone notification per offer (category "People asking you", can be muted in Settings) |
| Limit | one active at a time (`MAX_ACTIVE`) |

## 3. Lifecycle

Target: **available → offered → accepted → active → completed / expired / cancelled.**

| State | Now | Gap |
|---|---|---|
| available | listed in Activities if eligible and off cooldown | inputs beyond background (below) |
| offered | `offer` templates are asked directly by their giver: one Clock job every 15 s visits only characters whose next offer is due (first after 2 min, then one every 3 min, max 3 open) | offers from places and city events |
| accepted / active | `opps.accept` makes it active (one at a time); an offer must still be open; `opps.decline` ("Not now") quiets it for 30 min, no penalty | accepted-but-not-started (scheduled shifts, events at a time) |
| completed | rewards once, cooldown starts | |
| expired | open offers expire after 10 real minutes (10 in-game hours) | deadlines on accepted items |
| cancelled | `opps.abandon`, no penalty | |

## 4. Inputs (what decides what's offered)

Inputs named by the directive: skills, career, qualifications, goals, location, NPC relationships, player events, business demand, weather, season, city events, jobs and community. **Used today:** background, cooldowns, done-once, relationship thresholds and time of day (offers). Next to add, in order: location (offers near where you are, found by walking past), employment state, then city events and seasons from the dynamic-city scheduler.

## 5. Categories

| Category | State |
|---|---|
| Jobs (listings, applications) | separate system (`Employment`); appears in Jobs app |
| Temporary shifts | planned (one-off shifts at short-staffed employers) |
| Freelance | courier deliveries exist; others planned |
| Favours | exists |
| Social invitations | exists |
| Recreation | planned (with activities) |
| Education | planned |
| Creative commissions | planned (marketplace) |
| Business | planned |
| Community | planned (events, organizations) |
| Exploration | intros and the pet walk route exist; discovery planned |

## 6. Next steps (Phase 3)

1. ~~Offers~~ and ~~relationship-gated templates~~: implemented 2026-12-06, six offers (Maya, Jordan, Priya, Sam, Dana, Alex), each needing relationship 10 with its giver. Studio test pending. Settings are temporary test values in `Economy.Opportunities.Offers`.
2. Higher-tier offers at relationship 20+ and offers that unlock new givers (introductions).
3. **Location-triggered offers** (walk past a place: its giver has something).
4. **Player-created opportunities** go through the service marketplace ([Business design](BUSINESS_DESIGN.md)), with escrow, not through this engine's NPC templates.
5. Opportunity analytics: offered, accepted, completed, dropped, by kind ([Retention and analytics](RETENTION_AND_ANALYTICS.md)).
