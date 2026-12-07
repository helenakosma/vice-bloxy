# Toronto: Game Design Document

**Working title:** Toronto (repository: Vice Bloxy). **Tagline:** One city. Countless lives.

This is the permanent design reference for the game's gameplay and society. It consolidates the *Toronto Master Game Design, Society & Longevity Directive* (2026-12-06) with the decisions made before it. It supplements, and doesn't replace, the world and engineering references:

- the built city and its sources: [Game vision](GAME_VISION.md), [World geography](WORLD_GEOGRAPHY.md), [Waterfront design](WATERFRONT_DESIGN.md), [Region boundaries](REGION_BOUNDARIES.md), [Toronto blocks](TORONTO_BLOCKS.md), [Eaton Centre spec](EATON_CENTRE_SPEC.md);
- how it's built: [Society architecture](SOCIETY_ARCHITECTURE.md), [Current state](CURRENT_STATE.md), [Performance audit](PERFORMANCE_AUDIT.md);
- what exists and what's tested: [Development status](DEVELOPMENT_STATUS.md).

Topic documents carry the detail:

| Topic | Document |
|---|---|
| Pillars and design philosophy | [Gameplay pillars](GAMEPLAY_PILLARS.md) |
| Characters, backgrounds, arrival, progression, education, careers, ambitions | [Character progression](CHARACTER_PROGRESSION.md) |
| Opportunities | [Opportunity engine](OPPORTUNITY_ENGINE.md) |
| Money, transactions, sources and sinks, recovery | [Economy design](ECONOMY_DESIGN.md) |
| Player businesses, employees, the service marketplace | [Business design](BUSINESS_DESIGN.md) |
| Friends, NPCs, reputation, events, organizations, crime and consequences | [Social systems](SOCIAL_SYSTEMS.md) |
| Recreation, wellbeing, creative careers, the dynamic city | [Recreation design](RECREATION_DESIGN.md) |
| Playtesting, analytics, simulation, measurement | [Retention and analytics](RETENTION_AND_ANALYTICS.md) |
| Phases, the audit and what's next | [Gameplay roadmap](GAMEPLAY_ROADMAP.md) |

> The city is the setting. The society is the gameplay.

## 1. Identity

A persistent, open-world, multiplayer society simulator set in Toronto, for teens and young adults. Players live, work, study, create, socialise and build, in whatever mix suits them. Several characters per account, each with a separate life.

**Audience and platforms.** Desktop, mobile and console, 100 or more players per server. Accessible controls. Roblox's social, privacy, text-filtering and communication rules apply everywhere.

## 2. Pillars and philosophy

Six pillars: **LIVE, SUCCEED, CREATE, CONNECT, EXPLORE, INFLUENCE.** Every major feature supports at least one ([Gameplay pillars](GAMEPLAY_PILLARS.md)).

- Realistic where it helps immersion, simplified where realism is inconvenient.
- Accessible first, deeper later.
- Consequences without excessive punishment. No artificial grinding.
- Competition without permanent exclusion. Social play without mandatory dependence on others.
- It works with few players: NPCs keep essentials running.
- Explain decisions: when a system says no, it says why and what would change the answer.

**Core loop.** Discover opportunities → choose → meaningful gameplay → develop skills, relationships and assets → unlock more → create opportunities for others. Money is never the only goal left.

## 3. Summary of the design

**Characters.** Three free slots per account (configurable). Each character has their own identity, appearance, background, finances, job, education, qualifications, skills, properties, vehicles, inventory, businesses, NPC relationships, personal history, reputation and fictional records. Accessibility settings, moderation, anti-exploit state, friends, account achievements, cosmetics and slot configuration belong to the account. Switching is safe: cooldowns, no switching mid-transaction, no duplicated assets or re-claimed starter rewards, no escaping consequences. No transfers between an account's own characters at first. Deleting a character doesn't reset account eligibility.

**Starting out.** Five balanced backgrounds: university student, recent graduate, aspiring entrepreneur, creative, fresh start. Arrival is intended at Pearson. Until it exists, a documented temporary arrival is used and the mainland isn't extended for onboarding. Every new character has starter housing, configurable starting money, an optional phone helper, optional intro opportunities and immediate freedom: a meaningful first accomplishment within 10 to 15 minutes, with no long tutorial.

**Progression.** No universal level. Separate dimensions: professional experience, education, qualifications, finances, creative work, community, business, exploration, recreation mastery and personal history. Success depends on the player's own ability as well as the character's experience and qualifications. Stats never guarantee success. Branching careers keep experience when you switch, and technical roles matter as much as management. Education ranges from short certifications to degrees and apprenticeships, played as gameplay. Optional personal ambitions are never mandatory quest chains. A persistent personal history records meaningful events, and the player chooses what's public.

**Opportunities.** A template- and rule-based engine is the backbone: jobs, shifts, freelance work, favours, invitations, recreation, education, commissions, business, community and exploration. Lifecycle: available → offered → accepted → active → completed, expired or cancelled. Declining is never punished. Opportunities are found through the phone, exploration, NPCs, friends, businesses, organizations and events.

**Work.** Industries arrive one at a time, each with real gameplay. Hiring has applications, interviews, assessments and requirements, and entry level is always open. Promotions change responsibilities. Shifts are flexible; accountability applies only to shifts a player explicitly accepted, and being offline is never punished. Every major career can reach a comfortable life.

**Economy.** Balanced realism: necessities accessible, luxury earned. Working hypothesis: several days of casual play to an independent, comfortable life. Server-authoritative transactions with stable ids. Every source and sink is tracked. Recovery from hardship without poverty traps. No real-money cash-out and no gambling, ever.

**Businesses and the marketplace.** Original player businesses built with structured tools (never user scripts). Explainable performance, bounded NPC demand, capped offline operation, a fair failure path. A protected contract marketplace for player services.

**Housing.** Hybrid: ordinary homes broadly available (instanced), selected prestige homes scarce. Tiers from starter rooms to waterfront penthouses and Toronto Islands cottages, kept geographically accurate. Customisation with safe placement and efficient saving. Roommates with permissions.

**Social.** Friendships with real players never decay. NPC relationships change gradually. Meaningful NPCs come from lightweight templates. Reputation is visible accomplishments plus private context, never a universal public score. Events and organizations have safeguards. A moderated phone feed comes later.

**Recreation and wellbeing.** A whole session without working should be possible. Casual first, optional ranked play later, no paid random rewards. Six needs with moderate effects, paused offline.

**Dynamic city.** Toronto's real seasonal calendar, holidays and festivals through centralized scheduling and bounded modifiers. Seasonal content comes back each year (little fear of missing out).

**World and transport.** Toronto only: Finch to Harbourfront on the mainland, Line 1 ending at Union, the harbour and the Toronto Islands, Billy Bishop later. District identities (to check against the real city): Finch affordable living, Midtown residential and professional, Bloor fashion and premium retail, TMU education and students, the Eaton Centre shopping, jobs and social life, Downtown corporate and entrepreneurship, Union transport and commuters, Harbourfront luxury, hospitality and marine, the Islands recreation, nature and exclusive homes. The TTC, ferries (1 to 2 minute crossings), water taxis and private boats connect gameplay, with NPC fallback for player-run essentials.

**Crime.** Optional, minor first, never the fastest route to wealth and never glorified. Proportionate, recoverable consequences. Restricted, context-specific PvP only. Unrestricted PvP needs approval.

**Endgame.** No final achievement and no resets: specialization, expansion, portfolios, brands, organizations, collections, community projects and civic participation. Established players create opportunities for others. Returning players get useful catch-up information and no penalty for absence.

**Engineering.** Bounded, event-driven simulation on central scheduling, with no per-frame loop per NPC, business, property or opportunity. Versioned persistence with safe migrations. Server authority over everything of value. Rate limits, idempotency and authorization on every request. No claims of performance or scale without measurements.

## 4. Approved decisions

Decisions already made. Changing one needs the user's approval.

| Date | Decision |
|---|---|
| 2026-11-25 | Toronto only. Vice Beach (Miami) disabled; legacy Manhattan-style districts kept in source but not built (`LEGACY_SOUTH_ACTIVE = false`, 2026-12-06). |
| 2026-11-25 | First polished career: the café (Grind Coffee). |
| 2026-11-25 | Time scale: 1 in-game hour = 1 real minute (a day is 24 minutes). |
| 2026-11-25 | Recurring costs (rent and the like) run on time played, never while offline. |
| 2026-11-25 | Money: one bank balance, no separate cash. |
| 2026-11-25 | Game-wide scarce things: business ownership (one owner per unit) and limited job openings. Ordinary homes are instanced: any number of players can rent or own the same home type. |
| 2026-11-25 → later | Arrival: decided as Union Station, then moved to Yonge & Dundas (Sankofa Square) at the user's request. The directive's intended arrival is Pearson; Yonge & Dundas is the **documented temporary arrival** until Pearson exists. |
| 2026-12-06 | Line 1 ends at Union. The islands use projection Option A, the shoreline follows the real one, and the Union crossover is as in real Toronto (waterfront work is paused). |
| 2026-12-06 | The Master directive (this document) is the gameplay vision. |
| 2026-12-06 | Monetization follows "pay to enhance, play to succeed" ([Game vision](GAME_VISION.md)); nothing is built until approved. |

### Decided in this pass (routine and reversible)

- The account record holds all of an account's characters under one key and one session lock (DataStore `Profiles_v2`), so switching characters never needs a multi-key transaction. The old `Profiles_v1` save is copied forward as character 1 and isn't otherwise changed (see the roadmap for the rollout check).
- Starting money is paid per character, and characters can't give each other anything, so making extra characters gains nothing.
- Starter homes are rent-free and permanent: the safety net for anyone in money trouble.
- Returning players with one character go straight in; with several, they pick (last played first).

## 5. Waiting on the user

These need approval before anything is built ([Gameplay roadmap](GAMEPLAY_ROADMAP.md) lists them with context):

1. **Publishing the character migration.** It copies every player's v1 save forward on their first join. It's reversible and leaves v1 in place, but it's a data migration: publish with "Migrate to latest update" so no old server keeps writing v1.
2. **All balance numbers** (starting money per background, wages, prices, rent, opportunity rewards). Every one is a temporary test value in `src/shared/Economy.lua` and `src/shared/Needs.lua`.
3. **Real calendar vs in-game clock.** Proposal: the 24-minute day/night cycle stays; seasons, holidays and festivals follow Toronto's real date ([Recreation design](RECREATION_DESIGN.md)).
4. **Prestige property scarcity rules** (how many waterfront penthouses and island cottages, how they're allocated, how early players are kept from holding them permanently).
5. **Monetization**, **unrestricted PvP**, and any **major economy change** (global markets, loans, investments).
6. Earlier open items: the islands' build and the waterfront shoreline (paused).

## 6. Approved values vs provisional values

Approved decisions are in section 4. **Every number** in `src/shared/Economy.lua`, `src/shared/Needs.lua`, `src/shared/Characters.lua` (cooldowns, slots) and the catalogs is provisional unless that table says otherwise. The files label them as temporary test values. Nothing is final until it has been simulated across player types and playtested ([Retention and analytics](RETENTION_AND_ANALYTICS.md)).

## 7. Definition of done

A feature is done when it's integrated, accessible, functional, validated on the server, persistent, secure, performance-conscious, tested in Studio and documented. [Development status](DEVELOPMENT_STATUS.md) uses these labels: Implemented, Tested, Verified, Partial, Placeholder, Planned, Blocked. Untested work is never marked verified.
