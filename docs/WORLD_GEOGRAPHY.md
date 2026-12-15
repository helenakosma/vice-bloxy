# World geography

How the map is laid out, how real Toronto maps onto it, and where it departs
from reality. Phase 0 of the Toronto restructuring (Finch → Union → Harbourfront,
then the harbour and the islands). Sources are in [Geographical
sources](GEOGRAPHICAL_SOURCES.md), and region boundaries in [Region
boundaries](REGION_BOUNDARIES.md). The water is described in [Waterfront
design](WATERFRONT_DESIGN.md).

Audited from source on 2026-12-06. Part counts and timings below come from
[Performance audit](PERFORMANCE_AUDIT.md) and have **not** been re-measured
for this change (see "Measuring" at the end).

## 1. Inventory (before this change)

### Generated districts, in build order

`World/init.lua` lays out every district, then the highways and transit, then
builds the ground around everything carved underground, then builds each
district, the highways, transit, the skyline and the minimap data. Each
district's random seed came from its place in the list.

| # | District | Bounds (studs) | Part budget | What it is | Now |
|---|---|---|---|---|---|
| 1 | Downtown | x −700..594, z −730..700 | 28,000 | Manhattan-style legacy city: wandering avenues, a diagonal boulevard, a park, the east river, the hero block around the old spawn (`HeroStreet`, `HeroInteriors`, "CENTRAL AV", "W 20 ST" signs) | **Not generated** |
| 2 | Toronto | x −1150..1150, z −9640..−800 | 90,000 | Yonge St from the harbour to Steeles, Line 1, the Eaton Centre, landmarks | Active |
| 3 | Industrial | x −700..594, z 700..1200 | 9,000 | Roads only, with Line 1's Portlands terminal | **Not generated** |
| 4 | Suburbs | x −1800..−700, z −730..1200 | 14,000 | Roads only | **Not generated** |
| 5 | Vice Beach | x 1100..2300, z −300..1300 | (own) | Miami-inspired island | Already off (`VICE_BEACH_ACTIVE = false`) |
| — | Highways | Expressway, Harbor Freeway, Highway 401, three connector ramps, frontage road, suspension bridge (off) | 6,000 | | Only the 401 and the expressway's mainland part remain |
| — | Transit | Line 1 and the surface routes | 70,000 | | Line 1 now ends at Union (tail tunnel to z −865) |
| — | Shared | Glass water tiles x −3000..3000, z −9000..3000 at y −3..−2, a mud bed at y −63, the background skyline | | | Lake Ontario replaces the glass water (Phase 2) |

The legacy Downtown offered the first spawn; `Main.server.lua` then moved it to
the arrival place (`Catalog/Locations.ARRIVAL = "yonge.dundas"`). Without
Downtown, `World/init.lua` makes the spawn at Yonge & Dundas itself.

### Line 1 stations, north to south (z after the Eaton Centre stretch)

`TorontoLayout.STATIONS`, all under Yonge St at x = 100. Stations north of the
cut at z = −1700 are moved 1,220 studs north (`TorontoLayout.GROW`) so the
Eaton Centre fits between Queen and Dundas at 1 stud per foot. Gerrard St and
everything north of it move another 120 studs (`TorontoLayout.CAMPUS_GROW`,
approved 2026-12-15) so the TMU campus block, Dundas to Gerrard, has room for
Gould St ([TMU campus](TMU_CAMPUS.md)).

| # | Station | z | Tier |
|---|---|---:|---|
| 1 | FINCH | −9204 | major (terminal) |
| 2 | NORTH YORK CENTRE | −8704 | major |
| 3 | SHEPPARD-YONGE | −8418 | major |
| 4 | YORK MILLS | −7727 | standard |
| 5 | LAWRENCE | −7031 | standard |
| 6 | EGLINTON | −6261 | major |
| 7 | DAVISVILLE | −5817 | minor |
| 8 | ST CLAIR | −5300 | standard |
| 9 | SUMMERHILL | −4966 | minor |
| 10 | ROSEDALE | −4694 | minor |
| 11 | BLOOR-YONGE | −4394 | major |
| 12 | WELLESLEY | −3970 | standard |
| 13 | COLLEGE | −3587 | standard |
| 14 | DUNDAS (TMU) | −3131 | major (Eaton Centre link) |
| 15 | QUEEN | −1616 | major |
| 16 | KING | −1293 | major |
| 17 | UNION | −1000 | major (**southern terminal now**) |
| 18 | HARBOUR | −560 | legacy extension under the channel, in the old Downtown |
| 19 | CENTRAL | 0 | legacy, old Downtown |
| 20 | PORTLANDS | 962 | legacy, elevated terminal in the Industrial district |

**Finch** is the northern terminal (z −9204), and the map ends at Steeles
(z −9580, bounds −9640). **"Harbour"** was never Toronto's Union: it was a
legacy station 440 studs south of the real Union stop, across the 70-stud
channel (`Layout.CHANNEL`, z −800..−730) in the Manhattan-style Downtown. The
legacy Downtown ran from z −730 to 700. **"Portland"** in the brief is the
`PORTLANDS` station and the Industrial district ("Port Lands" on the minimap
and phone), z 700..1200. (OSM also has a "Portland" water-taxi stop at the
foot of Portland St, which is unrelated.)

Because the map already had a correctly placed UNION station at Front St,
"renaming Harbour to Union" means: Line 1 now ends at the existing UNION, the
three legacy stations are no longer built, and their location ids resolve to
Union (`Catalog/Locations.ALIASES`). No second Union is made. No saved profile
field stores a station id (`Services/PlayerData` template, checked 2026-12-06),
so no data migration is needed, and session locks are untouched.

### Districts outside the Finch–Union corridor, and legacy content

Everything south of Queens Quay was legacy: Downtown, Industrial, Suburbs, the
Harbor Freeway along the old north shore, the connector ramps, the frontage
road, the expressway's run over the harbour, the "Harbour Bridge" streets that
crossed the channel to Queens Quay, and the Vice Beach island, bridge and
shuttle. New York-style content: `Districts/Downtown`, `Roads.generate`,
`HeroStreet`, `HeroInteriors`, and the park and river props. Miami-style
content: `Districts/ViceBeach`, `ViceStyles`. All of it is kept in source and
inactive (`Layout.LEGACY_SOUTH_ACTIVE = false`, `VICE_BEACH_ACTIVE = false`).
Nothing was deleted.

### Frame and scale

| Item | Value | Where |
|---|---|---|
| Axes | X east, Y up, **north is −Z**. Game north is Toronto's *street-grid* north, about **17° west of true north** (measured: 16.99°) | `Layout.lua`, `TorontoLayout.lua` |
| Origin | No geographic origin. Yonge St is x = 100, and Union is z = −1000 | `TorontoLayout` |
| Human scale | About 0.3 m per stud (storeys 10 studs; characters about 5 studs). Vertical scale is the same | `TorontoLayout` header |
| Distance along Yonge (z) | Zones: downtown (Union..Bloor) 700 studs/km, midtown 450, north 350; plus the 1,220-stud Eaton Centre stretch north of Queen | `TorontoLayout` |
| Distance across (x) | **Piecewise and very uneven** (measured against OSM): Bathurst–University 0.18 studs/m, University–Bay 0.53, Bay–Yonge 2.11 (Eaton Centre at true scale), Yonge–Church 0.69, Church–Parliament 0.58–0.76 | `TorontoLayout` street x |
| Eaton Centre | 1 stud per plan foot | `TorontoLayout.EATON_SCALE` |
| Street widths (road + each sidewalk) | arterial 64 + 10, Yonge 56 + 12, Yonge (north) 84 + 14, avenue 60 + 10, street 32 + 8, residential 30 + 7, lane 22 + 5 | `Roads.KINDS` |
| Building heights | Storeys of 10 studs; height factor by place (high at King, Bloor, Eglinton, North York Centre), falling off away from Yonge | `TorontoLayout.heightFactor` |
| Ground | Land slab y −20..0, roads at 0.3, sidewalks at 0.75 | `Util` |
| Subway levels | Track bed −36, platform −31, ticket halls and passages −17, station ceiling −18; legacy viaduct 16 | `Transit.lua` |
| Occupancy grid | x −1900..2400, z −9800..1400, 4-stud cells | `Util.GRID` |
| Streaming | `Workspace.StreamingEnabled = true` (project file). Radii are at their defaults. Store interiors load near players (`EatonCentre/Lazy`) | `default.project.json` |

### Transit routes

Line 1 (subway, two paths reversing at each terminal, 90 s target headway, 4-car
trains, shared server clock and delay events). The 504 King streetcar, the 6 Bay
and 97 Yonge buses, and the beach shuttle (only with Vice Beach). No ferries
or water transport yet.

### Water before this change

Glass water tiles everywhere below the land, and a flat mud bed at y −63. The
Toronto rectangle was an island in it. Falling below y −4 outside an
underground safe zone killed the player ("You fell in the water"). There was
no swimming and no shoreline geometry besides a 3.2-stud wall on the south
edge.

### Generation time and parts (last measured, before this change)

From the [Performance audit](PERFORMANCE_AUDIT.md) (2026-11-25, after lazy
store interiors): Toronto 100,833–104,647 parts in 7.1–7.2 s, the whole world
187,988–191,802 parts. Downtown, Industrial and Suburbs were not measured
separately. The before and after numbers for this change are still to be
taken (end of this document).

## 2. Projection: real Toronto to studs

Implemented in `tools/geo/waterfront_projection.py`. No latitude or longitude is
ever used as a Cartesian coordinate.

1. **Local tangent plane** at Union subway station (OSM node 6997477908,
   43.64453, −79.38038): east = Δlon × 111,320 × cos(lat₀) m, south = −Δlat ×
   110,574 m.
2. **Grid rotation.** Rotate by the street grid's angle (Yonge St 16.99° west of
   true north): `u` is metres along the east-west streets and `v` is metres
   south along Yonge.
3. **Studs.** On the mainland, x is the existing piecewise mapping (street
   anchors) and z the existing zone scale. For the harbour and islands, one
   scale is needed, and that choice needs approval (§4).

The mainland keeps its current scale and coordinates. Nothing in this change
moves a street, station or landmark.

## 3. Union, Harbourfront and the waterfront: real versus in-game

| Measure | Real | In game | Ratio |
|---|---:|---:|---:|
| Union → King (along Yonge) | 432 m | 293 studs | 0.68 studs/m (the downtown zone) |
| Front St → Queens Quay (at Bay) | 561 m | 204 studs (z −1040 → −836) | **0.36 studs/m** (twice as compressed) |
| Queens Quay → dockwall | 100–250 m (quays and slips) | 34–66 studs (land edge −800, now the dockwall at −770) | about 0.3 |
| Ferry terminal → Centre Island dock | 1,973 m | 1,359 studs under Option A | 0.70 |
| Billy Bishop runway 08/26 | 1,214 m | 850 studs under Option A | 0.70 |

**Union position check.** The Union Station building landmark at (−421, −935)
is south of Front St (z −1040) between University (−520) and Bay (−325). That
matches the real building on Front St between Bay and York (York's real
position maps to about x −465). The **Line 1 UNION station is under Yonge St
(x = 100)**. The real station is under Front St between Bay and York (about
x −400 in game), because the real line turns west along Front from King and
loops up University. The game's Line 1 is one straight line under Yonge. The
rail corridor, Bremner Blvd, the Gardiner and Lake Shore Blvd are not
modelled: Front St and Queens Quay are 204 studs apart with city blocks
between them. Union Station, Harbourfront and Toronto Harbour stay separate
entities (a landmark, a land region and a water region). Union's architecture
is not rebuilt.

## 4. Harbour and islands: projection options (approval needed)

The mainland's x scale varies by more than ten times, so no single projection
both keeps the islands' real shape and lines every street up with what lies
across the water. The drawings show each option, with the islands, airport,
runways, real shoreline and real ferry routes projected:
[Option A](geo/layout-option-a.svg), [Option C](geo/layout-option-c.svg).

| | Option A (recommended) | Option C | Option B (not drawn) |
|---|---|---|---|
| Rule | One uniform 0.70 studs/m (the downtown scale) for x and z, anchored on the in-game ferry terminal (x −67, between Bay and Yonge) and the dockwall (z −770) | x fitted through the in-game Bathurst and Parliament (0.51 studs/m), z at 0.70 | x uses the mainland's own piecewise street scale |
| Island shapes | True shape | Squeezed east-west by 27 % | Badly distorted (west part at 0.18) |
| Mainland streets vs their real waterfront position | Within 90–170 studs from University to Parliament. **Bathurst is 678 studs off** | Bathurst and Parliament exact; Bay and Yonge 170–490 off; the ferry terminal would sit east of Yonge | Exact everywhere |
| Ferry terminal → Centre / Ward's / Hanlan's | 1,359 / 1,169 / 1,219 studs | 1,237 / 1,229 / 795 | — |
| Western Gap and airport | West of the mainland's west edge (airport centre x −1479, island west tip about −2350), facing plain ground rather than Bathurst Quay | In front of Bathurst St | Unusable |

Option A keeps the real geography of the islands and the crossing distances
(a 1–2 minute crossing at 11–15 studs/s). It needs two follow-up decisions: (1)
widen the lake terrain west to about x −2600 for the airport island; (2) the
Western Gap and Billy Bishop face the map's west skirt, not in-game Bathurst
St. Fixing that would mean extending the mainland west of Bathurst (Bathurst
Quay, Fort York), which is **beyond the approved scope**. No island geometry
is built until a projection is approved.

## 5. Unresolved discrepancies and open decisions

1. **Line 1 terminus change** in `Transit.lua` (reserved for Codex in
   [Development status](DEVELOPMENT_STATUS.md)): approved and applied
   2026-12-06. `Layout.LEGACY_SOUTH_ACTIVE` is now `false`.
2. **Short Union crossover.** King's platform ends only about 80 studs before
   Union's, so southbound trains change tracks over 75 studs (Finch's crossover
   is 160). It works but looks sharp. Alternatives: a tail track south of
   Union, under the harbour, with a hidden reversing stop (needs client
   changes); or moving Union's platform (moves a landmark, needs approval).
3. **Island projection** (§4).
4. **Shoreline profile.** In game the dockwall is a straight line at z −770.
   The real dockwall is 100–250 m south of Queens Quay, with quays and slips
   (York Quay, John Quay, the ferry slips, Harbour Square). Following it means
   adding 35–175 studs of quays south of Queens Quay (at 0.36 or 0.70
   studs/m). That is a spatial change for approval.
5. **No bathymetry** yet: depths are gameplay values ([Geographical
   sources](GEOGRAPHICAL_SOURCES.md)).
6. **Compression artefacts.** HTO Park is 70 studs wide (real about 200 m),
   because Spadina–Rees lies in the 0.18 studs/m stretch. Queens Quay is a
   straight street, but the real one curves north-east past Jarvis.
7. **Grid north versus true north.** In-game north is street-grid north,
   17° off true north. A compass or sun direction would be off by that much.
8. The **Gardiner / Lake Shore** corridor and the rail corridor south of Front
   don't exist. The expressway now ends at Front St at street level.

## Measuring (the user runs this in Studio)

Rojo serves the project. In Studio press Play, then read Output.

1. **Before.** Set `Layout.LEGACY_SOUTH_ACTIVE = true` in
   `src/server/World/Layout.lua`, Play, and copy these lines: every
   `[World] <name>: N parts (budget B) in Ts`, `[World] Total: N parts in Ts
   (legacy south ON)`, and `[Transit] Line 1: ...`.
2. **After.** Set it back to `false` (the committed setting),
   Play, and copy the same lines, plus `[Waterfront] lake terrain: N fills in
   Ts`, `[World] Waterfront: ...` and `[Transit] UNION crossover is N studs
   long ...`.
3. In both, run this in the command bar on the server and on the client, and
   copy the output:
   `local n=0 for _,d in ipairs(workspace:GetDescendants()) do if d:IsA("BasePart") then n+=1 end end print("BaseParts", n, "instances", game:GetService("Stats").InstanceCount, "memMB", math.floor(game:GetService("Stats"):GetTotalMemoryUsageMb()))`
