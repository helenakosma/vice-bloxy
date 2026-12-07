# Gameplay roadmap

Part of the [Game Design Document](GAME_DESIGN_DOCUMENT.md). The phases of the Master directive (Part XVIII), the Phase 0 audit, dependencies and conflicts, and what comes next. Feature-by-feature status is in [Development status](DEVELOPMENT_STATUS.md).

## 1. Phase 0 audit (2026-12-06)

Classified against the directive from source inspection. Only the items marked "verified" in Development status have been run in Studio.

| Area | Class | Notes |
|---|---|---|
| Profiles, session locks, versioning | **Complete** (now account + characters) | v2 record, one lock per account; migration from v1 tested offline (54 checks), not yet in Studio |
| Central transactions | **Complete** | `Services/Economy`, ids per event. Gaps: Fares and legacy Stores without ids |
| Router (validation envelope, rate limit) | **Complete** | now with account-level actions |
| Location registry | **Complete** | ids only; anchors win; aliases |
| Inventory | **Partial** | items from shopping, used by needs and favours; furniture kept per character (not yet tested); no wardrobe or vehicles |
| Multiple characters, selection, creation, backgrounds | **Was missing → implemented** (this pass) | creation, cooldown and switching seen working in Studio 2026-12-07; delete and rejoin not yet |
| Starter housing | **Was missing → implemented** (this pass) | instanced studio, sleep, shower, decorating, furniture; going in, sleep and most furniture seen working 2026-12-07 |
| Employment (café, retail, courier) | **Partial** | applications, interviews, shifts, pay, promotions exist; no shift scheduling, no assessments, three industries |
| Opportunity engine | **Partial** | favours, invitations, pet walks, intros; offers with expiry, relationship and hour gates added (not yet tested); no location or city-event inputs |
| Needs and wellbeing | **Complete for now** (not yet tested) | routine bonuses missing |
| Shopping | **Complete** (verified) | Eaton Centre only |
| Phone | **Partial** | Bank, Jobs, Activities, Wellbeing, Home, Calendar, Profile, Notifications, Settings; no maps, TTC times or messages |
| Clock / central scheduler | **Was missing → implemented** (2026-12-06, not yet tested) | game hour, day, timed jobs, hour/day listeners; Work and offers use it |
| Education, skills, qualifications | **Missing** (fields only) | |
| Businesses, marketplace, organizations, events | **Missing** | |
| Transport gameplay (TTC jobs, ferries, water taxis) | **Missing** | Line 1 runs (Codex); islands paused |
| Crime | **Missing** (account restrictions field ready) | |
| Analytics, economy log | **Missing** | |
| Performance measurement | **Partial** | single-player Studio numbers only |
| Security | **Partial** | server authority throughout; no multi-client or two-server tests yet |

### Conflicts found

| Conflict | Resolution |
|---|---|
| Arrival: directive says Pearson; decided Union, then moved to Yonge & Dundas | Yonge & Dundas is the documented temporary arrival. Pearson when it's built. The mainland isn't extended for onboarding |
| Seasons: directive wants Toronto's real calendar; the game has a 24-minute day | Proposal: keep the day cycle, follow the real date for seasons and holidays. **Needs approval** |
| `SOCIETY_DESIGN.md` and this GDD both described the vision | Consolidated: the GDD is the source of truth (its §4 carries the decision log); `SOCIETY_DESIGN.md` is marked superseded and kept for history |
| Single profile per user vs characters | Resolved: v2 account record; v1 copied forward (reversible) |
| Starter accommodation needed an interior that doesn't touch Codex's work | Resolved: instanced interiors built by gameplay code (`Services/Housing`) above the home's street position; doors are intercom posts at location ids. No world file changed |
| Rewards on character creation could be farmed | Resolved: per character, idempotent ids, no transfers between characters |
| `CharacterAutoLoads` was turned on after the world build; characters now spawn only once chosen | `Services/Characters` loads and respawns avatars; `Main.server.lua` updated |

## 2. Dependencies

```
Accounts + characters ─┬─ starter housing ─── housing customisation ── property market
                       ├─ backgrounds ─────── intro opportunities
                       └─ account restrictions ─ crime and moderation
Central scheduler (clock) ─┬─ shift scheduling, accepted-shift accountability
                           ├─ opportunity offers and expiry
                           ├─ dynamic city (seasons, events, modifiers)
                           └─ business daily results
Two-party transfers ─┬─ player employers, payroll
                     ├─ service marketplace (escrow)
                     └─ player landlords, roommates' shared money
Game-wide records (UpdateAsync + version) ── business ownership, limited openings, prestige homes
Economy log ── balancing ── loans, investments (approval)
```

## 3. Phases

| Phase | Scope (directive) | State |
|---|---|---|
| 0 | Audit; classification; dependency plan | **Done** (this document) |
| 1 | Accounts, multiple characters, selection, creation, backgrounds, starter housing, persistence, transactions, inventory, location registry; test rejoin and switching | **Implemented** (2026-12-06); switching tested in Studio 2026-12-07; rejoin and migration (need API access) pending |
| 2 | Vertical slice: identity → job → interactive work → validated pay → experience → favour → shopping → apartment customisation → persistence | **Played end to end in Studio 2026-12-07** (except persistence, saving was off); bugs found were fixed and rechecked. Polish left: shift summary card, payslip, the minor issues in Development status |
| 3 | Opportunity engine connected to jobs, favours, NPCs, basic events, ambitions, changing with simulation state | Partial: offers, expiry and the scheduler implemented (not yet tested); locations and events next |
| 4 | Needs, housing improvements, shopping, gatherings, a few polished activities (chess, billiards, photography) | Needs done; furniture mostly verified (limits, lamp cap and rejoin not yet) |
| 5 | TTC, Harbourfront, ferries, water taxis, district activities (with the waterfront work) | Waiting on the islands |
| 6 | One small-business slice (a café) | Planned |
| 7 | Marketplace, contracts, organizations, player events, creative careers | Planned |
| 8 | Advanced education, careers, investments, property markets, civic systems, collections, legacy | Planned |

## 4. Next recommended steps

1. ~~Studio run of this slice~~: done 2026-12-07, fixes rechecked. Still to run with API access on: rejoin (characters, furniture layout, open offers) and the v1 migration. Check the two home doors' placement on the sidewalks by eye.
2. ~~Central scheduler~~ (`Services/Clock`): implemented 2026-12-06. Real-date cycles (the calendar proposal) still wait on the user.
3. ~~Furniture~~: implemented 2026-12-06 (ordered from the phone and delivered, not bought in mall stores; placed on a grid from the phone; server-validated; saved in `housing.layouts`). Mostly verified 2026-12-07. Later: in-room dragging, selling back, a furniture showroom in the city.
4. ~~Opportunity offers and expiry~~: implemented 2026-12-06 (Studio test pending). Next in Phase 3: location-triggered offers.
5. **Economy log** (aggregate sources and sinks per kind per day) before any balancing.

## 5. Waiting on the user

See [GDD §5](GAME_DESIGN_DOCUMENT.md#5-waiting-on-the-user): publishing the character migration, balance values, the calendar proposal, prestige scarcity rules, monetization and PvP.
