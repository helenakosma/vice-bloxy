# Development status

**Status labels:**

| Label | Meaning |
|---|---|
| Implemented | code exists |
| Tested | exercised in a Studio playtest |
| Verified | tested, and the result checked against expectations |
| Partial | some of it works |
| Placeholder | stand-in |
| Planned | not started |
| Blocked | waiting on something |

Updated 2026-12-07 (full Studio run of the slice, single player, saving off; then a second pass of small fixes, rechecked in a fresh playtest; one banner fix found there is not yet rechecked). See [Performance audit](PERFORMANCE_AUDIT.md) for
measurements, [Current state](CURRENT_STATE.md) for the code map, the
[Game Design Document](GAME_DESIGN_DOCUMENT.md) for decisions and the
[Gameplay roadmap](GAMEPLAY_ROADMAP.md) for the phases and the audit.

## Foundations

| System | Status | Notes |
|---|---|---|
| Toronto only (Miami / Vice Beach off) | Implemented, tested | `Layout.VICE_BEACH_ACTIVE = false`; the code is kept inactive |
| Mainland Finch → Union → Harbourfront (legacy south off) | Implemented, **not yet tested** | `Layout.LEGACY_SOUTH_ACTIVE = false`: the Manhattan-style Downtown, Industrial, Suburbs, the Harbor Freeway, ramps and frontage road aren't generated (source kept). The expressway ends at Front St. District seeds are fixed per district, so Toronto generates as before. Spawn falls back to Yonge & Dundas. See [World geography](WORLD_GEOGRAPHY.md) |
| King station street entrance | Implemented, path check passes in Studio (2026-12-15) | King had none: no downtown block near it is the 68 studs deep an entrance lot needs. `Transit.findEntrances` now lets a side with no full lot take one where the 36.5-stud stairs house fits, with the lobby running on under the street. Never under reserved land or another entrance. Stations with room keep their spots. King's is on Adelaide west of Yonge (x −260); Queen gained a second one nearby. Both are far from Yonge, unlike the real stations |
| Line 1 ends at Union (Harbour, Central, Portlands removed) | Implemented, **not yet tested** | `Transit.lua` and `StationKit.lua` (approved by the user 2026-12-06, despite the Codex note below). Union is the southern terminal; southbound trains cross to the east track in a 75-stud crossover between King and Union (Finch's is 160). Destination signs, boards and announcements use the terminus name. Location ids `station.harbour`, `station.central` and `station.portlands` already resolve to Union (`Catalog/Locations.ALIASES`). No saved data holds station ids. Setting `LEGACY_SOUTH_ACTIVE = true` rebuilds the old extension |
| Region registry | Implemented, not yet tested | `Shared/Regions.lua`; [Region boundaries](REGION_BOUNDARIES.md). Phone and minimap name the harbour, lake and Harbourfront from it |
| Waterfront: promenade, dockwall, beaches, Lake Ontario terrain water, depth zones, horizon | Implemented, **not yet tested** | `World/Waterfront.lua`, `client/LakeHorizon.client.lua`. The shoreline is a provisional straight line at z −770; [Waterfront design](WATERFRONT_DESIGN.md) |
| Water safety and recovery (swimming allowed, soft bounds, return to the nearest waterfront place) | Implemented, **not yet tested** | `Services/WaterSafety.lua` replaces the "fell in the water" kill loop in `Main.server.lua`. With the legacy south on, the old rule applies |
| Real buildings, Financial District pilot (Front–Queen, University–Yonge) | Implemented, **not yet tested** | `World/RealBlocks` builds 142 buildings from OpenStreetMap, fitted to the in-game blocks by `tools/geo/toronto_blocks.py`. Signature towers get their own treatments. Open lots are plazas. Built in a Studio playtest on 2026-12-15 (with St Lawrence: 309 of 313 buildings, 5,508 parts, about 2,470 more than the random buildings they replace). Skyline and walking checks still to do. See [Toronto blocks](TORONTO_BLOCKS.md) |
| Real buildings, St Lawrence (Front–Queen, Yonge–Jarvis) | Implemented, **not yet tested** | Same tool and builder, in columns mode for the slanting Front St and a virtual Wellington east of Church. 171 buildings. St James Cathedral's tower and spire, the Gooderham flatiron, and lawns for St James Park, Berczy Park and the Sculpture Garden. Built in a Studio playtest on 2026-12-15; the cathedral spire, lawns and trees seen from the air. Street-level walk still to do. See [Toronto blocks](TORONTO_BLOCKS.md) |
| Toronto Islands, Billy Bishop footprint | Planned (**waiting on you**) | Needs the projection decision ([World geography](WORLD_GEOGRAPHY.md) §4) |
| Island ferries, ferry captain job, water taxis, private boats | Planned | Phases 4–7, after the islands |
| Player profiles (DataStore, session locks, versioned, template reconcile) | Implemented | Pre-existing. A failed load isn't replaced by defaults. Concurrent-session behaviour is not yet tested with two servers |
| Accounts with several characters (save v2) | Implemented, **not yet tested** | `Profiles_v2`: one record and one lock per account holding every character. A v1 save is copied forward as character 1 on first join (v1 kept, marked `migratedV2`; `Characters.toV1` reverses it). Rules and migration: `luau tools/tests/characters_test.luau`, 54 checks pass (offline, not Studio). **Waiting on you before publishing** (GDD §5) |
| Character screen: create, choose, switch, delete | Implemented, **partly verified** (Studio, single player, 2026-12-07) | Seen working: a bad name ("Sam123") refused, creating a student and a graduate (right starter money, look and home), the 120 s switch cooldown message, switching back with money, job and intro progress kept. Not yet checked: delete, rejoin, the mid-shift refusal, the character screen's countdown (it doesn't tick; minor). `Services/Characters`, `client/CharacterSelect`. 3 slots, switch cooldown 120 s, no switching mid-shift or with an unpaid basket, deletes need the typed name and are kept 7 days, account restrictions apply to all characters, no transfers between characters. Names filtered by Roblox and shown overhead |
| Spawning | Implemented, **partly verified** (2026-12-07) | New characters arrive at Yonge & Dundas. Death and respawn not yet checked. `CharacterAutoLoads` stays off: `Services/Characters` loads an avatar once the world is ready and a character is chosen, and respawns after death (`Players.RespawnTime`) |
| Appearance per character | Partial | "My avatar" or five plain-clothes colour presets on the player's own avatar. No wardrobe yet |
| Economy (server-authoritative pay and charge, transaction ids, ledger) | Implemented, tested | Pre-existing. Shopping and opportunities use transaction ids |
| Phone router (request envelope, rate limit) | Implemented | Pre-existing |
| Location registry (ids → places; tagged anchors win) | Implemented, tested | Arrival at Yonge & Dundas verified. New: `eaton.foodhall`, `eaton.eatery`, `eaton.cafe` anchors from the mall builder |
| Arrival and loading gate | Implemented, verified | Characters load only once the spawn is at Yonge & Dundas; loading screen |
| Time | Partial | Day/night cycle exists (1 city hour = 1 real minute) but is switched off for now (`Config.DayNight.Enabled = false`, 13:00, 2026-12-27). The three-clock model (environmental, scheduling, economic) is planned |
| Clock and scheduler | Implemented, running in Studio (offers job seen working; café hours not yet rechecked) | `Services/Clock`: game hour and day from the day/night cycle, `between` for opening hours, timed jobs and hour/day listeners from one 1 s loop. Work's opening hours and opportunity offers use it ([Architecture](SOCIETY_ARCHITECTURE.md) §3.3) |

## Gameplay

| System | Status | Notes |
|---|---|---|
| Jobs: café, retail, courier | Implemented; café **verified** (Studio, single player, 2026-12-07) | Pre-existing: listings, applications, interviews, shifts, deliveries. Seen working: apply → offer in seconds → accept → hired; clock in, take an order, make it (hot chocolate: milk, water, cups, hand over), tips paid; clocking out pays wage × hours plus tips; walking away ends the shift with pay ("You left work"). Fixed in this run: another workplace's time clock (Metro Threads) ended a Grind Coffee shift; it now says to clock out at your own work. Café prompts sit 1.8 studs apart, so the one Roblox showed was often the wrong one; now only the next step's prompt is enabled (server sends it with each work update; checked step by step). Retail and courier shifts not rechecked |
| Shopping (Eaton Centre stores) | Implemented, verified | Pick up, basket, pay at the till, inventory (a latte bought for $5 and used by a favour). Food and drink are kept as consumables. Café counters now sell their whole menu |
| Opportunities framework (favours, social, pet) | Implemented, **verified** (Studio, single player) | `Services/Opportunities.lua`, catalog, phone app "Activities", world marker. All three starters completed end to end, rewards paid once, and progress saved across a restart. Invalid requests are rejected (wrong type, unknown or over-long id, cooldown, nothing to drop) |
| Dog companion | Placeholder | Drawn on the walker's client only; a shared pet comes with the pets system |
| Personal needs | Implemented, **not yet tested** | `Services/Needs.lua`, values in `Shared/Needs.lua`. Six needs, 0-100, change only while you're online (time away is skipped). One loop every 10 s for the whole server. Restored by eating and drinking from your inventory (phone app "Wellbeing"), resting still at the food courts or Sankofa Square, freshening up at the mall washroom signs (placeholder until home showers), company of other players, and activities and shopping. Low needs: one reminder each, a HUD line, and walking a little slower when exhausted. Nothing costs money or progress |
| Starter accommodation | Implemented, **partly verified** (2026-12-07) | Seen working: the residence intercom's "Go inside", Sleep (energy to 100), the door out. Shower not rechecked. Door placement on the sidewalk still to be judged by eye. `Services/Housing`, `Catalog/Homes`. Rent-free, permanent. Residence room on Church St (students) or a studio by Finch station (others). Door: a residents' intercom post at the home's location id (placements provisional, check in Studio). Inside: an instanced studio (35 parts, a light and 3 prompts) built when you go in, stacked above the building (y ≥ 1600), removed 20 s after you leave. Sleep (energy) and shower (hygiene) through Needs |
| Decorating (walls, floor) | Implemented, **not yet tested** | Phone app "Home": 6 wall colours, 4 floors, saved per home |
| Room upgrade and decor (bedding, lights, trim, posters) | Implemented, **not yet tested** (2026-12-15) | `Services/HomeRoom` (the room builder, moved out of Housing): about 154 parts by default, up to 187 with posters and fairy lights. Phone → Home pickers. `housing.style` checks field types, known ids, a whole-number poster slot 1–3, a lease, and a 0.2 s gap. Optional profile fields in `housing.layouts[homeId]`; no migration. 84 offline checks pass (`luau tools/tests/homegrid_test.luau`) |
| Residence suite doors and lift (TMU) | Tested (2026-12-15) for a resident; the non-resident refusal is **not yet tested** | The DCC tower on Church St (`World/Campus`): lobby, a lift panel (`HomeLift`: up for residents only, down for anyone), floor 12 with suites 1201–1206 (`HomeDoor`). Each character gets a stable suite from a hash of `UserId:charId`. Only that door lets them in, and leaving puts them in front of it. The street intercom isn't built while the doors exist. [TMU campus](TMU_CAMPUS.md) |
| Map glitch fixes (2026-12-15) | Implemented, **not yet tested** | Checked offline only (real module code under the luau CLI with stubs). `Roads`: sidewalks stop at the kerb of any road they meet (higher-ranked road keeps a shared corner, wedges on slanted ends); overlapping asphalt gets distinct heights 0.30/0.28/0.26/0.24. Coplanar sidewalk overlap 69,481 → 0 sq studs, asphalt z-fighting 502,241 → 0. Cemetery lawn no longer covers Mount Pleasant Rd. Union portico on a stone forecourt; twisting towers sit on the ground; the King St streetcar wire has a span about every 60 studs; City Hall square paved to the sidewalks. Steam stacks only where a caller asks (`opts.steam`). RealBlocks plazas run to the block line and building walls (bare ground 8,509 → 0). Frontage buildings meet the sidewalk. Shuter St starts at Yonge's centre (the pothole). About +730 parts |
| Line 1 track merge (2026-12-15) | Partial: Studio shows the Dundas tunnel and track streamed in both ways; a full ride is **not yet tested** | `Transit.buildLine` joins straight runs of track bed, rails, walls, walkways and roof (`newRuns`); `Highways` does the same for decks and barriers. Line 1 offline: 11,644 → 4,567 parts, wall textures 482 → 38, shapes unchanged (checked by sampling). Pieces up to 1,300 studs (highways up to 2,048): check in Studio that walls and floors stream in while riding. Studio totals: Transit 34,298 → 27,486 parts, Highways 8,526 → 2,536 |
| TMU campus block and Gould St | Tested (2026-12-15) | Dundas to Gerrard, Yonge to Church, from OpenStreetMap (`tools/geo/tmu_campus.py`): Gould St pedestrian street, the Student Learning Centre, Kerr Hall's quad, the DCC tower, up to 22 more campus buildings. The block was stretched 120 studs (`TorontoLayout.CAMPUS_GROW`, approved): Gerrard and everything north moved north. Studio: 477 parts. Dundas station's east entrance faces Dundas St at Victoria (moved off Gould 2026-12-24, checked offline, **not yet tested** in Studio); its lot takes 6 of the generic buildings. [TMU campus](TMU_CAMPUS.md) |
| UofT campus at true scale and the map stretch (College to Bloor, west of University Ave) | Implemented, built in a Studio playtest (2026-12-25); **not yet tested** in play (walking, driving, Line 1 ride, minimap, looks) | Approved by the user 2026-12-25. `World/UofT` from OpenStreetMap (`tools/geo/uoft_campus.py`, [UofT campus](UOFT_CAMPUS.md)): 253 buildings at 1 stud per foot, Spadina Ave, St George, Huron, Devonshire, Hoskin, Harbord, Sussex, Willcocks, lawns, fields, paths, Convocation Hall, the ROM on its real site. College to Bloor stretches to 3,327 studs (`TorontoLayout.UOFT_GROW` 2,520); everything west of University Ave widens by `WEST_GROW` 2,593 (Bathurst x −3383; CN Tower, Rogers Centre, HTO Park at real spacing). Measured: Toronto 106,863 → 205,129 parts, build 8.1 → 13.7 s; world 141,618 → 242,937 parts, 11.5 → 18.5 s (campus itself 7,767; the rest is the new city land). The old `DowntownLandmarks.uoft` is no longer called (kept, not deleted) |
| Downtown true scale south of Queen and east of Yonge; TMU rebuilt at true scale (Yonge to Jarvis, Dundas to Wood) | Implemented, **not yet tested** (built once in Studio without errors; not looked at in game) | Approved by the user 2026-12-25 (option 2). `TorontoLayout.TRUE_Z` / `TRUE_X`: Queens Quay to Queen at real distances (Queen z −4819), Dundas to Gerrard and College true (College −8260), Church x 1084, Jarvis 1803, east of Jarvis +1339. New streets: Victoria, Bond, Dalhousie, Mutual, Sheard, Gould, McGill, Granby, Wood. Pedestrian Gould (Yonge to Bond) and Victoria / Nelson Mandela Walk. `World/Campus` regenerated (`tools/geo/tmu_campus.py`, 242 buildings) with hand-built SLC, Kerr Hall (mast, Lake Devo), DCC, Mattamy Athletic Centre, Image Arts. RealBlocks (Financial District, St Lawrence) and UofT regenerated. Shared `World/CampusKit`. Measured: Toronto 344,211 parts / 22.8 s, world 386,165 / 29.1 s (was 205,129 / 13.7 s and 242,937 / 18.5 s); TMU 5,407. [TMU campus](TMU_CAMPUS.md) |
| Strict 1:1 map, lake to Bloor, Bathurst to Parliament (one projection, every named street at its real position) | Implemented, **not yet tested** (built in a Studio Play run without errors, every Line 1 path check passes; not looked at or walked in game) | Approved by the user 2026-12-25 ("lake to bloor"). One projection for the whole map, `tools/geo/frame.py` (Yonge-aligned, 1 stud per foot). `tools/geo/toronto_streets.py` writes `World/Streets` (338 street runs, 284 names, real polylines from OpenStreetMap; checked against Google Maps' own intersection coordinates: 1–9 m). Districts/Toronto builds its roads from it; UofT, TMU and RealBlocks regenerated in the same projection and checked by frame id. North of Bloor is switched off (`TorontoLayout.NORTH_OF_BLOOR = false`, code kept): Line 1 runs Union to Bloor-Yonge, no 401 or expressway. Measured: world 386,165 → 563,417 parts, 29.1 → 45.9 s. Known gaps: the shoreline and Queens Quay are still the legacy straight edge; no Gardiner; platform signs still say FINCH (Transit.lua / StationKit.lua, not edited); `home.finch_studio` can't be placed. [True scale](TRUE_SCALE.md) |
| Real buildings along Yonge St, Queens Quay to Bloor, at true height | Implemented, **partly tested** (Studio Play run without errors, all Line 1 path checks pass; seen in a scripted daytime flythrough of 11 stops along Yonge, 2026-12-26; not walked) | Requested by the user 2026-12-26 ("yonge street to be the same"); true heights and the Yonge re-fit of the projection approved the same day. `RealBlocks/Data/Yonge.lua`: 1,481 OSM buildings in the 35 blocks fronting Yonge. The frame (`tools/geo/frame.py`, `yonge-1to1-2026-12-26`) is fitted to Yonge: real Yonge is within 3 m of the game's x = 100 at every crossing, Front to Bloor (was up to 15 m off, so only about 30 % of Yonge's frontage met the street; now about two thirds of the buildable frontage does). All OSM-made data regenerated. RealBlocks yields on a timer and `pave()` tests taken cells by key. Measured (Studio, screen on): RealBlocks 2,277 buildings / 53,764 parts; world 555,154 parts, 40.2 s. Restyled the same day (see the next row). [Real buildings](TORONTO_BLOCKS.md), [True scale](TRUE_SCALE.md) |
| Architecture of the real buildings (all RealBlocks areas, both campuses) and Yonge & Dundas | Implemented, **partly tested**: Studio Play run without new errors; looked at in a scripted flythrough of 16 stops on 2026-12-26; not walked, night not checked | Requested by the user on 2026-12-26. Looks come from OSM's material, colour, roof and use. Each low-rise building is now its own box. Masonry has punched windows and cornices on its open sides, condos have white slab edges, offices have curtain walls, and houses get gabled roofs. Both north corners of Yonge & Dundas use their real footprints and heights, and Sankofa no longer lies under Dundas St. Measured in one Studio run: RealBlocks 659 buildings / 90,454 parts (was 2,277 boxes / 53,764), TMU 14,493 parts (was 5,255), UofT 24,231 (was 8,118), world 617,486 parts in 43.8 s (was 555,154 in 40.8 s, +11 %). The north-west corner's height (4 storeys) is from Street View, not OSM. [Real buildings](TORONTO_BLOCKS.md#looks-restyled-2026-12-26) |
| Queen St and Dundas St on their real lines (unpinned) | Implemented, **partly tested**: Studio Play run on 2026-12-27 without new errors; every Line 1 path check passes, including Dundas's Eaton Centre passage; both corners at Yonge & Dundas and Yonge & Queen looked at in a scripted daytime flythrough; not walked | Approved by the user on 2026-12-26 ("unpin both"). `toronto_streets.py` `PIN_AT_YONGE` is empty: Dundas moved 23 studs south and Queen 6 north along their whole length (now −6311 and −4825 at Yonge, matching OSM). The Eaton Centre, the stations and the `TRUE_Z` knots stay where they were. `T.EATON.minZ` stops at Dundas's south sidewalk (−6278); the mall's corners stand 1–2 studs onto the Queen and Dundas sidewalks. TMU, RealBlocks and the Dundas corners were regenerated; UofT is unchanged. Parts: Toronto 597,479 → 596,582, total 617,486 → 616,584 in 42.5 s (was 43.8 s). Still off: Queen and Dundas stations (real platforms centred 197 and 58 studs north, 460 studs long) |
| Yonge & Dundas north corners built from Street View (pilot for per-building architecture) | Implemented, **partly tested**: Studio Play run on 2026-12-27 without new errors, every Line 1 path check passes; compared with Street View from the same viewpoints in a scripted daytime flythrough; not walked, night not checked | Requested by the user on 2026-12-27 ("test it on just yonge and dundas"). `World/YongeDundas`: the NW stone corner building, its Yonge entrance, billboard tower and Dundas wing; the NE drum, curved wrap-around screen, canopy and masses. NW 248 parts, NE 521 parts (masses included). Toronto 599,010 parts, total 619,012 in 35.6 s (one run; the corners now draw from their own random streams, so the rest of the district's random fillers changed and the totals aren't a like-for-like comparison with earlier runs). Details and uncertain points: docs/TORONTO_BLOCKS.md, Yonge & Dundas |
| Dundas station entrances where the real ones are; Sankofa Square corner canopy; Eaton corner glazing, screen and real Dundas Tower | Implemented, **partly tested**: one Studio Play run on 2026-12-27 (fly10): no new errors or warnings, every Line 1 path check passes including the Sankofa Square entrance, the north-west corner stair and the Eaton passage; the square's canopy and stairs compared with Street View in a scripted flythrough. The NW door and vestibule, the Eaton corner and Dundas Tower were not captured on screen; not walked, night not checked. Afterwards the fountain jets were moved clear of the stairs (not re-run) | Requested by the user on 2026-12-27. NW corner's Dundas door and stair onto the Eaton passage; Sankofa Square open stairs with a side passage to the mezzanine (`TorontoLayout.FIXED_ENTRANCES`, Transit `fixedEntrances`, StationKit "open" style); the searched entrance at x 36, z −6520 removed. Details, entrance table and uncertain points: docs/TORONTO_BLOCKS.md, Yonge & Dundas |
| Dundas north-west entrance as an open stairwell in the Dundas sidewalk; day/night cycle off | Implemented, **partly tested**: the user's Studio Play run on 2026-12-27 (Rojo sync) builds it with no new errors; all 13 Line 1 path checks pass, including the north-west stairwell to the platform; daylight confirmed. The stairwell itself not yet looked at | Requested by the user on 2026-12-27 (chunk 1 of the Yonge & Dundas corrections; "get rid of night for now"). Replaces the door and vestibule in the corner building. `TorontoLayout.DUNDAS_NW_STAIR`, Transit `tmuStair` (rebuilt into the SB concourse in S1), Roads cuts sidewalk slabs round `Util.walkHoles`. `Config.DayNight.Enabled = false`, clock held at 13:00 (shift and opening-hour checks see 13:00). Details: [TORONTO_BLOCKS.md](TORONTO_BLOCKS.md), Yonge & Dundas entrance table |
| TMU (Dundas) station rebuilt to the real layout: chunk S1 (shallow side platforms at the real length and position, separate SB/NB concourses with fare lines, NW stairs, Eaton passage and Sankofa stairs re-routed into them) | Implemented, **not tested**: the user's first run (2026-12-27) built the platforms at the old depth (Transit's station copy dropped the new fields; fixed, not yet re-run); all 3 Dundas path checks NoPath in that run | Approved by the user on 2026-12-27 ("build S1"), including removing the old ticket hall, mezzanine, side halls, lifts and y −49 underpass. Transit `layoutTMU` / `buildTMU`; `TorontoLayout` sets the station's z, half-length and track depth; the track ramps via `state.railAt`. Fare gates can run along z (`Kit.fareGates` alongZ, `PaidAxis` read by `FareGates.client`). S2 (underpass, elevators), S3 (Tenor, Atrium on Bay), S4 (finishes) to follow. [TMU station plan](TMU_STATION_PLAN.md) |
| Streets, sidewalks and building faces at their real widths (City of Toronto kerb, sidewalk and building layers) | In progress: City data downloaded (2026-12-27, with your OK) and measured at Yonge & Dundas. K3 (Eaton corner block on the City line) checked by you in Play on 2026-12-28. 10 Dundas East rebuilt on the City outlines (2026-12-28); after your first look, the low drum and Yonge range set to 21 m from 2026 photos and the tall part darkened. On 2026-12-29 every part set to the City's 3D Massing heights (drum 16.4 m, Yonge range 20.9 m, back 32.4 m, north wing 36.7 m, tall part 48.9 m, top parts 53.9 m) with the overhang in front of the bend and the round bay on the east end, **not tested** (**waiting on you**: Play check) | Asked for by the user on 2026-12-27 ("make everything 1:1 like the real"). Measured at Yonge & Dundas: Yonge's road 14 studs too wide, Eaton Centre sidewalk 12 against 35, Dundas N sidewalk 12 against 14. [True streets plan](TRUE_STREETS_PLAN.md) |
| Drivable cars across the city (2026-12-24) | Implemented, **not yet tested** | `Districts/Toronto`: 24 drivable cars within 420 studs of Yonge & Dundas, then one at a kerb in every 280-stud square with a street, up to 260 (offline: 221, from the waterfront to Finch; was 46). About 28–30 parts per car, so roughly +5,000 parts; idle cars sleep (anchored), so no extra physics. Check startup time and client FPS in Studio |
| Furniture (order, place, move, use) | Implemented, **mostly verified** (Studio, single player, 2026-12-06 and 2026-12-07) | Seen 2026-12-07: placing a beanbag and a rug under it, a second rug overlapping refused ("Something's already there"), turning a placed piece where it stands, moving it onto the other rug, sitting on it (`Humanoid.SeatPart` = the beanbag), Put away (back to storage, gone from the room), money charged once per piece. Fixed in this run: taps on the plan could open another phone app (the home screen stayed visible under apps and caught taps), and the 2 px gaps between plan cells ignored taps (about a quarter of the plan). Seen 2026-12-06: ordering (charged once each, refused with too little money), the list staying put after buying, Place scrolling up to the plan, placing (a turned piece too), refusal on the bed with a reason, pieces built in the room live and facing as the plan shows (checked from above), Watch TV (happiness +10, then a cooldown message), wall/floor change with furniture placed, no errors in Output. Not yet checked in Studio: the limits (20 placed, 30 owned; covered by the offline checks only), the lamp light cap, rejoin. `Catalog/Furniture` (14 original pieces), rules in `Shared/HomeGrid` (37 offline checks: `luau tools/tests/homegrid_test.luau`), `Services/Housing`. Phone → Home → "Your furniture": order (charged with id `furn:<charId>:<n>`, delivered to storage at once) and Place from the same row. The room plan (14 × 11 cells of 2 studs, window at the top, door at the bottom) places, moves, turns and puts away pieces; built-in fittings and the way in from the door are blocked; rugs go under things. Works from anywhere; the interior rebuilds its furniture live if it exists. Seats sit you down; TV, record player and bookshelf give a break (happiness, shared cooldown). Limits: 30 owned per character, 20 placed per home, 4 lamps cast light. No selling back yet. Placement is in the phone only; dragging in the room is a later polish |
| Backgrounds | Implemented, **not yet tested** | `Catalog/Backgrounds`: student, graduate, entrepreneur, creative, fresh start. Effects use existing systems (money, home, degree, earlier shifts, enrolment, contacts). Creative's and student's head starts are weak until relationships and education matter |
| Opportunity offers (people ask you) | Implemented, **partly verified** (Studio, single player, 2026-12-06) | Seen working: an offer arriving on its own in the evening (Biscuit's walk) and one through `OppsDebug` (Maya's dinner), the notification, "Asked you" with minutes left, Not now (removed), Yes (became the active activity), offers kept out of "Around the city", the Settings toggle listed. Not yet checked: expiry, rejoin, no offers on a shift, finishing an offer, muting. Six offers from Maya, Jordan, Priya, Sam, Dana and Alex, each asked only once your relationship with them is 10+ and at suitable in-game hours. First about 2 min after a character starts playing, then at most one every 3 min, 3 open at most, each open 10 min; none while you're on a shift. Activities → "Asked you": Yes or Not now (quiet for 30 min, no penalty). A phone notification per offer, category "People asking you" in Settings. One Clock job every 15 s visits only characters whose next offer is due |
| Intro opportunities (first 10-15 minutes) | Implemented, **partly verified** (2026-12-07) | Listed first in Activities; accepting works; going inside the residence completes step 1. Later steps not yet played through. Distances now in metres on flat ground (the home's height and raw studs had shown 1643 m inside the home). One per background (`intro.*`), optional, listed first in Activities. New `check` step (moved in, applied for a job, employed, transit card). Times are estimates |
| Personal history | Implemented, **tested** (2026-12-07) | Profile → Your story listed the first entries and the Shown toggle worked (the list jumps to the top after a toggle; minor). `Services/History`: arrived, moved in, first job, first of each opportunity kind, intros. Private unless shown (Profile → Your story). Other players can't view them yet |
| Game Design Document and design docs | Done | GDD plus pillars, character progression, opportunity engine, economy, business, social, recreation, retention and analytics, roadmap. `SOCIETY_DESIGN.md` is marked superseded by the GDD |
| Financial recovery | Planned | |
| Minor crime example | Planned | |
| TTC integration with activities | Partial | Transit exists (Codex). Dog-walk waypoints use station locations |

## Temporary values (all unbalanced)

These are in `src/shared/Economy.lua` and labelled TEMPORARY TEST VALUES:
`Shopping.Prices`, `Opportunities.Money` (favour $25, dog walk $30, intro $40),
`Characters.StartingFunds` (student $300, graduate $450, entrepreneur $900,
creative $450, fresh start $550; `StartingBalance` is now 0), plus the
pre-existing wage and rent values. All of `src/shared/Needs.lua` (rates, what
food restores, rest and company gains, sleeping and showering at home) is
temporary too, as are the cooldowns and slot count in `src/shared/Characters.lua`,
furniture prices (`Furniture.Prices`: small $40, medium $90, large $180,
premium $320) and limits, `Needs.Home.Relax`, café customer patience (`Employment.CustomerPatience`: 100 s queueing, 120 s once served), and the offer timings in `Opportunities.Offers` (first after 120 s, every
180 s, 3 open, 600 s to say yes, 30 min quiet after Not now) plus each offer's
relationship threshold (10) and 40-minute cooldown in `Catalog/Opportunities`.

## Known issues

- In Studio, F is also Studio's "focus on selection" shortcut while something
  is selected in Explorer, so it can swallow the till's Pay key during
  testing. Clicking the prompt works. This doesn't affect the real client.
- The dog companion is only visible to the player walking it.
- The home doors' positions are worked out from street widths, not seen: the
  Finch door could sit in a station entrance or street furniture, and the
  residence door is a block from the real TMU residences.
- The plain-clothes looks take off layered clothing; Studio's test players
  (negative user ids) always get the default avatar.
- Studio with API access uses the real DataStores: your own v1 save is copied
  to v2 the first time you test (v1 stays).
- Switching characters respawns you at the arrival point (not at home).
- Fixed 2026-12-06 after the first Studio test: making a second character and
  switching failed with "Characters:238: attempt to call a nil value" (a helper
  used before it was defined). The switch itself had already happened, so the
  screen stayed open and new characters got no starter money. Starter money is
  now granted whenever a character loads if it was never paid (id
  `starter:<charId>`, so never twice): test characters that missed it get it
  next time they're played.
- Fixed 2026-12-07 after the full Studio run (rechecked in a fresh
  playtest): the Jobs detail view drew twice after applying (two renders
  raced; each now clears only if it's still the latest); another
  workplace's time clock ended your shift; café prompts hid each other;
  Activities distances counted the home's height and showed raw studs; the
  phone's home screen caught taps meant for an open app; gaps between the
  furniture plan's cells ignored taps.
- Fixed 2026-12-07, second pass (rechecked in a fresh playtest, manual
  test 14): Jobs → My job shows "End shift" only on a shift
  and redraws when a shift starts or ends; Experience explains that a shift
  counts once you've worked 3/4 of it, and the shift-over message says when
  one was too short; the work panel moves left of the phone while the phone
  is open; Profile → Your story flips the button in place (no jump to the
  top); the character screen counts the switch wait down; café customers now
  wait 100 s in the queue and then 120 s more once you take their order
  (`Economy.Employment.CustomerPatience`, temporary test values), so one who
  queued before you clocked in no longer walks out mid-order.
- Fixed 2026-12-07 during that recheck (compiled; **not yet rechecked in
  Studio**): the phone's notification banner never fully hid. Its slide-out
  stopped with its lower edge still showing under the top bar, so the last
  notification stayed on screen until the next one. It now hides once it
  has slid away.
- `Fares` charges card purchases without a stable transaction id (see
  [Economy design](ECONOMY_DESIGN.md) §8).

## Performance (this pass)

Not measured (no Studio run). By construction: two intercom posts (4 parts) are
always present; each occupied home adds 35 parts, one PointLight and three
prompts, only while someone is inside or for 20 s after, streamed only to its
resident (`PersistentPerPlayer`). New loops: Housing, one every 5 s over
existing home copies only (furniture adds at most 20 pieces × 6 parts and 4
PointLights to an occupied copy, built only for its resident and rebuilt only
when they change the layout); Clock, one 1 s loop that only compares times and
starts due jobs; the offers job every 15 s, visiting players whose next offer
is due (at most once every 60 s each), with a scan of about 20 templates for
those. Characters: none (events only). Saves: one extra
DataStore read and write on a player's first join after the migration; the
record is larger by the number of characters (size warning at 3 MB).
Café prompt focus (2026-12-07): no new loop; on each work update the client
visits the café station prompts tagged `CafeStation` (8 per café), and each
streamed-in prompt once. Not measured.

## Manual Studio tests (this pass)

Run 2026-12-07 (single player, saving off): 1, 2 (except shower), 3, 4
(except the mid-shift refusal), 11 (except the limits, Watch TV and rejoin),
12 and 13 passed. 5–10 not rerun.

1. **New account** (Studio without API access, or a fresh test user): the
   loading screen hands over to the character screen. Make a character
   (try a bad name: "Sam123" → refused). You spawn at Yonge & Dundas with the
   overhead name and the chosen look; Bank shows the starter money once.
2. **Intro:** Activities lists the intro first. Accept; follow the marker to
   your door; "Go inside" at the intercom → inside the studio. Sleep and
   shower (Wellbeing values rise; second try says to wait). Use the door to
   leave → back on the sidewalk. Phone → Home: change walls and floor (the
   room repaints live if you're inside).
3. **History:** Profile → Your story shows "Arrived…" and "Moved into…";
   toggle one to Shown.
4. **Second character:** Profile → Switch character → New character. Refused
   within 120 s of the last switch; after that, it makes and switches you.
   While clocked in at Grind Coffee, switching is refused. The first
   character's money, job and home are untouched when you switch back.
5. **Rejoin** (API access on): stop and play again → with two characters,
   the character screen shows, last played first; with one, straight in.
6. **Delete:** wrong name refused; the active character can't be deleted;
   after deleting, making a new one waits 15 min.
7. **Migration** (API access on, an account with a v1 save): first join
   loads straight in as your display name with your old balance, job and
   inventory, and a Finch studio; Output prints "copied … v1 profile forward".
8. **Death:** reset → respawn after about 5 s with the same look and name.
9. **Opening hours on the Clock:** a café job's "closed" message and shift
   start still follow the day/night cycle (no change expected).
10. **Offers:** in the command bar,
    `game.ServerStorage.OppsDebug:Invoke(game.Players:GetPlayers()[1], { relationship = { maya = 10, jordan = 10, priya = 10, sam = 10, dana = 10, alex = 10 }, offer = true })`
    returns an offer id (or "nothing fits right now" if the in-game hour suits
    none). A notification arrives; Activities → "Asked you" shows it with
    minutes left. "Not now" removes it; asking again with `{ offer = true }`
    doesn't bring that one back. "Yes" starts it (refused while another
    activity is active). Without the debug call, a creative character
    (contacts at 15) gets its first offer about 2 min after spawning, if the
    hour suits. Settings → "People asking you" off makes them silent.
    Rejoin: open offers are kept until they run out.
11. **Furniture:** Phone → Home → Your furniture → buy a sofa, a TV and a
    rug (Bank shows each charge once; too little money is refused). The list
    doesn't jump when you buy. Place (on the sofa's row) scrolls up to the
    plan → tap a cell under the window → it appears on the plan (and in the
    room, if you're home). Tap it → Turn, tap a new spot, Put away. Try the bed,
    the doorway and off the edge: refused with a reason. Put the rug under the
    sofa (allowed), a second rug on it (refused). Go home: sit on the sofa,
    "Watch TV" (happiness rises; again straight away says to wait). Walls and
    floor changes keep the furniture. Rejoin (API access on): layout kept.
    While placing, tap cells near the plan's lines and over where the phone's
    app icons would be: the piece is placed and no other app opens.
12. **Café prompts:** hired at Grind Coffee, clock in. Only "Take order"
    shows. Take it: only the order's next station shows (for example milk,
    then hot water, then cups, then Pick up), then the register again. Off
    shift, none of the café's station prompts show.
13. **Another workplace's clock:** on a Grind Coffee shift, use Metro
    Threads' time clock → "You're on a shift at Grind Coffee. Clock out
    there, or End shift in the Jobs app"; the shift carries on.
14. **Second-pass fixes:** off shift, Jobs → My job has no "End shift";
    clock in with the phone on My job → it appears. Open the phone on a shift:
    the work panel sits left of it. Work 1-2 minutes and clock out: the
    message says the shift was too short to count. Profile → Your story:
    scroll down, toggle an entry: the list stays put. Switch character, then
    open Switch character again: the wait counts down to "You can switch
    characters now". At the café, take an order and make it slowly (over
    100 s since the customer arrived, under 120 s since you took it): the
    customer still takes it.
15. **Notification banner:** after any notification (for example the welcome
    one), the banner slides up after about 4.5 s and nothing of it stays
    visible at the top of the screen.

## Waiting on you

- **Publishing the character migration** (GDD §5): reversible, v1 kept,
  but it changes every player's save on first join. Publish with "Migrate
  to latest update".
- The calendar proposal (in-game day cycle, real Toronto date for seasons).
- The balancing values above.
- Toronto restructuring ([World geography](WORLD_GEOGRAPHY.md) §4–5): the
  island projection (Option A recommended); whether to follow the real
  dockwall profile (quays south of Queens Quay); keeping the short Union
  crossover or an alternative.
- Studio measurements before and after (`LEGACY_SOUTH_ACTIVE` true, then
  false), as in World geography, "Measuring".

## Codex coordination

Don't edit `Transit.lua`, `Transit.client.lua`, `TMUStation.lua` or
`EatonCentre/Exterior.lua`. Exception approved 2026-12-06: `Transit.lua`
(Line 1 ends at Union, behind `Layout.LEGACY_SOUTH_ACTIVE`). Gameplay places use location ids. The mall
builder makes the anchors for `eaton.*` places.

Gameplay pass 2026-12-06 (characters and homes) changed no world file. For the
map team:
- New location ids: `tmu.campus`, `home.tmu_residence`, `home.finch_studio`.
  A tagged `Location` anchor with one of these ids moves the place (and the
  home's door) without any gameplay change. The `station` source now takes
  `east`/`south` offsets (`Services/Locations`).
- Airspace above the home doors from y = 1600 up is used for instanced home
  interiors (`Services/Housing`); keep buildings and props out of it there.
- Avatars now load through `Services/Characters`, not `CharacterAutoLoads`
  (`Main.server.lua`). World code that needs a spawn should keep using the
  SpawnLocation; Characters loads avatars onto it.
- Game time now goes through `Services/Clock` (`Clock.hour()`,
  `Clock.between()`, `Clock.every()`), which reads the `Atmosphere` cycle's
  `Lighting.ClockTime`. If the day/night cycle changes speed or source, only
  Clock needs updating. Server code should use Clock rather than reading
  `Lighting.ClockTime` (the client's Calendar and indoor lighting still read
  it directly, which is fine).
