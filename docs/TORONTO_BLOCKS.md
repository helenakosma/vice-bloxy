# Real buildings in downtown blocks

> **2026-12-25: strict 1:1.** The data is now generated in the one map projection (`tools/geo/frame.py`) against the real streets (`World/Streets`); any per-block fitting or stretching described below is superseded. See [True scale](TRUE_SCALE.md).

The random buildings in these areas are replaced by the real ones from
OpenStreetMap, fitted to the in-game blocks:

| Area | Blocks | Data | Preview |
|---|---|---|---|
| **Financial District** (pilot): Front–Queen, University–Yonge | 10 | [`FinancialDistrict.lua`](../src/server/World/RealBlocks/Data/FinancialDistrict.lua) | [overhead and skyline](geo/blocks-financialdistrict.svg) |
| **St Lawrence**: Front–Queen, Yonge–Jarvis | 10 | [`StLawrence.lua`](../src/server/World/RealBlocks/Data/StLawrence.lua) | [overhead and skyline](geo/blocks-stlawrence.svg) |
| **Yonge St**: every block fronting Yonge, Queens Quay to Bloor, whole (not those above, not the Eaton Centre's or TMU's buildings) | 35 | [`Yonge.lua`](../src/server/World/RealBlocks/Data/Yonge.lua) | [overhead and skyline](geo/blocks-yonge.svg) |

**2026-12-26: true heights.** Heights are 1 stud per foot like the footprints
(`height_studs`, approved by the user 2026-12-26; the old `HEIGHT_CURVE` squashed
towers to about a third). All five datasets (these three, UofT, TMU) were
regenerated (and again after the Yonge re-fit of the projection the same day:
Financial District 416, St Lawrence 407, Yonge 1,481 buildings); the CN Tower stand-in (`Districts/Toronto` `needle`) is 553 m =
1,814 studs, main pod at 335 m.

**Status: implemented, not yet tested in Studio** (neither area). See
[Development status](DEVELOPMENT_STATUS.md).

| Piece | Where |
|---|---|
| Offline tool: fetch OSM, fit buildings to blocks, write data and a preview | [`tools/geo/toronto_blocks.py`](../tools/geo/toronto_blocks.py) (`AREAS`) |
| Generated data (do not edit by hand) | `World/RealBlocks/Data/<Area>.lua` |
| Builder (parts, treatments, plazas, lawns) | [`World/RealBlocks/init.lua`](../src/server/World/RealBlocks/init.lua), called from `Districts/Toronto.build` before the random frontage buildings |

Rerun: `python3 -I tools/geo/toronto_blocks.py --fetch CACHE [AREA]` once, then
`python3 -I tools/geo/toronto_blocks.py CACHE [AREA]` (no area: all of them).

## Why buildings can't be copied at true size

The map compresses distances between streets (about 0.8 studs per metre north to
south downtown) but keeps roads, cars and people at player scale. Downtown
roads take 48–84 studs of the 108–128 studs between street centres. The blocks
left over are thin strips:

| In-game block | Lot size (studs) | Real (m) | Scale x / z (studs per m) |
|---|---|---|---|
| University–Bay | 113 × 41–62 | 343 × 67–133 | 0.33 / 0.32–0.64 |
| Bay–Yonge | 345 × 41–62 | 178 × 67–133 | 1.94 / 0.32–0.64 |
| Yonge–Church | 139 × 41–62 | 274 × 67–133 | 0.51 / 0.33–1.37 |
| Church–Jarvis | 113 × 41–62 | 188 × 58–133 | 0.60 / 0.33–1.02 |

Bay–Yonge is twice as wide as real because the Eaton Centre (1 stud per plan
foot) sets the distance between Bay and Yonge. University–Bay is a third of
real and also holds York St, which doesn't exist in game. A 50 m tower can't
be deeper than its block, so every tower is slimmer than the real one.

## How a building is fitted

1. Same frame as the waterfront work: metres east along the street grid (u)
   and south along Yonge (v).
2. Each real block, lot line to lot line, maps linearly onto the in-game block.
   So every building keeps its block, its frontage and its order along the
   street. Where the real grid isn't square (**columns mode**, St Lawrence), each
   east–west street's centre line is fitted per block column, so a slanting
   real street maps onto the straight in-game one. An in-game street with no
   real counterpart in a column becomes a **virtual line** placed between its
   neighbours as in game. Real buildings across it are split between the two
   blocks. A real block may not get shallower than 12 m (`MIN_DEPTH`), so a
   wedge's point still fits its buildings.
3. Towers (40 m and up, or with raised parts) may be at most 2.4 times more
   stretched one way than the other (`ASPECT`). In the stretched Bay–Yonge
   blocks they are narrowed about their centre. That leaves plaza around them.
4. OSM 3D parts give the setbacks and podiums. Where only the tower was
   modelled, the rest of the outline becomes a podium as high as the lowest
   ground part (8–40 m). Pointed roofs (`roof:shape` pyramidal, spire or cone,
   with `roof:height`) become a body up to the eaves plus a **spire** box that
   the builder tapers.
   A building made of many small parts (a church) would lose most of them
   below the 3-stud minimum. So when small parts cover over 30 % of its
   outline, the whole outline becomes its body at the parts' mean height. Only
   the pieces standing above that (tower, belfry, spire, pinnacles) are added,
   each at least 3.5 studs wide.
5. Low-rise buildings are sampled onto a 3-stud grid per block and merged into
   boxes of equal storeys and material. A 6 m shopfront would otherwise be a
   2-stud sliver.
6. **Heights**: one curve for the whole map (`HEIGHT_CURVE`). A storey is about
   10 studs for low buildings, so doors and players fit. Towers flatten out so
   the tallest (First Canadian Place, 298 m → 291 studs) stays under the CN
   Tower stand-in's pod (330 studs), as in reality.
7. **Treatments**: by OSM material and age, and for signature buildings by name.
   Only the look is borrowed; no real name appears in game:

| Treatment | Look | Used for (reference) |
|---|---|---|
| `ribbed` | White marble with dark glass strips | First Canadian Place |
| `mies` | Black steel and bronze glass, black lobby beam | TD Centre towers |
| `gold` | Gold glass | Royal Bank Plaza |
| `steel` | Stainless steel with dark window bands | Commerce Court West |
| `deco` | Limestone with setbacks and cornices | Commerce Court North |
| `granite` | Red granite | Scotia Plaza |
| `chateau` | Stone with stepped copper roofs | Royal York hotel, St Lawrence Hall |
| `victorian` | Red brick, cornice, copper roof | Gooderham (flatiron) Building, Confederation Life Building |
| `gothic` | Buff brick, few tall windows, copper roof and green spire | St James Cathedral, Metropolitan United; any OSM church |
| `glass`, `stone`, `concrete`, `brick` | Generic, by OSM material or age | Everything else |

## At runtime

- If an area's streets no longer match `TorontoLayout` and `Roads.KINDS`, the
  area is skipped with a warning; otherwise it would stand in the road. Rerun
  the tool after moving a street.
- Lots taken earlier win. These are the subway entrances placed by World/Transit
  during layout. A real building over one is cut back to its larger free side
  (if at least 35 % is left), otherwise dropped. Its raised parts go with it.
  A building claims only the grid cells whose centres lie inside its boxes (the
  same test used to clear them). Claiming every cell a box edge touched cut or
  dropped neighbours and took the sidewalk's outer row (fixed 2026-12-15).
- A raised box with nothing under it (its supporting pieces were too small to
  keep) is extended down to the highest box below it, or to the ground
  (`settle` in the tool). This fixed the Royal York's floating top and the TD
  Canada Trust Tower's crown.
- Open cells inside a block become paved plaza at sidewalk height (PARK). The
  random frontage and filler buildings skip the whole area.
- Real parks and gardens (OSM `leisure` park or garden) inside a block become
  lawns with a few trees: about one per 260 square studs, at most 6 per lawn,
  seeded by position. In St Lawrence those are St James Park, Berczy Park and
  the Toronto Sculpture Garden. The Financial District has none switched on
  (`parks` in `AREAS`).
- Every building is its own Model (streaming low detail far away). Shopfronts
  (fictional names, `Stores.facade`) go on low masonry buildings facing the
  area's retail streets: Yonge, King, Queen and Bay in the Financial District,
  and Yonge, King, Queen, Front and Church in St Lawrence. Lit lobbies go
  everywhere else.
- The builder draws from its own random stream (seed 1986 + 101). The random
  buildings elsewhere still change, though: the frontage pass now skips these
  lots, so the district's stream reaches later roads in a different state.
  Random shops and their interiors elsewhere will move.

Output line: `[RealBlocks] N real buildings, P parts`.

## Looks (restyled 2026-12-26)

Requested by the user 2026-12-26 ("restyle all the buildings, we want the
architecture to be the same"). Each building's look comes from its OSM tags,
in this order (`style_of` and `look_of` in the tool):

1. A signature treatment, by name (`SIGNATURE`: First Canadian Place, the TD
   towers, Old City Hall, the churches and others). Only the look is borrowed.
2. `building:material`: glass is an office curtain wall, or condo glass when
   `building` is apartments, residential, dormitory or hotel. Brick, stone
   (limestone, sandstone, granite, marble), concrete, metal and plaster each
   have their own style.
3. Otherwise a guess from use, age and height. Pre-1940 buildings are brick
   or stone. At 60 m and up, condo glass for homes, curtain wall for the rest.
   Mid-rise buildings get condo glass, precast concrete or stone. Low-rise
   buildings are main-street brick, a quarter of them painted.

Colour is `building:colour` where tagged (names and #hex), else one of the
style's palette picked by the building's id. Roofs are gabled or hipped where
`roof:shape` says so, and on untagged houses and terraces (Toronto's
bay-and-gables). Domes are drawn as domes. `roof:colour` is used where tagged.

Low-rise buildings are no longer merged across lots: each real building gets
its own box or boxes, colour and storeys. A main street keeps its rhythm of
narrow fronts. The median low-rise frontage on Yonge is 27 studs (8 m).

Facade types (`STYLES` in `World/RealBlocks`):

| Facade | Styles | What it draws |
|---|---|---|
| punched | brick, painted, stone, deco, chateau, victorian, buff, gothic | A window per bay, per storey, on the box's open sides, and a cornice. A face that would need more than 36 windows gets one dark band per storey behind wall piers instead (rows + bays + 1 parts) |
| bands | glass, mies, gold, steel, granite, concrete | A band wrapped round the box per storey, at most `cap`: spandrels on curtain walls, ribbon windows on precast |
| balcony | condo | White floor slabs standing 1.5 studs out from the glass, one per storey up to 40 |
| strips | ribbed, brutalist | Vertical dark glass between piers |

Open sides: the tool writes each box's faces as `N S W E` (on a street:
shopfronts or a lobby, plus windows) and `n s w e` (open to the air: windows
only). A side is shut where another box stands against it at mid-height, as
with the party walls of a row of shops. Areas with these faces carry
`exposure = true`. For callers without them (World/Campus, World/UofT), every
side not against another box of the same building counts as open.

Shopfronts go on every punched style and on concrete, up to 8 storeys, on the
area's retail streets.

### Yonge & Dundas

The two north corners are `landmarks` in `Data/Yonge.lua`. Their boxes come
from the real OSM parts and are cut to the blocks; `TorontoLayout.DUNDAS_NE`/`_NW`
are those boxes' bounds.

**Pilot: built from Street View (2026-12-27).** `World/YongeDundas` builds both
north corners piece by piece from Street View (Oct 2020, Jun 2021, Aug 2026; the
2011 view for the NW corner's older dressing). Names are made up. It is the test
for per-building architecture before any other block gets the same treatment.

| Corner | What is built | Uncertain |
|---|---|---|
| North-west, corner building | 3 storeys of limestone to a 46-stud parapet, rounded corner (radius 12). Ground floor: 6 bays a side, tall windows between piers under small stone hoods, doors in 1–2 bays and in the round corner. Small square windows above. Dark band of screens round the parapet with a red light line at its foot | Height: OSM says 2 storeys; 46 studs is read off Street View against doors and cars. The bay count is approximate |
| North-west, Yonge entrance | 2-storey glass front with a thin canopy, glass band above, tan stone fascia | Its depth (OSM) |
| North-west, billboard tower | Steel lattice on the entrance's roof up to 116 studs, cross-braced at the back, catwalks, two tiers of boards facing Dundas and Yonge | Its exact height and board sizes |
| North-west, Dundas wing | The office complex's 2-storey glass wing west of the corner | |
| North-east, footprints | The City of Toronto's building outlines: Yonge face x 137.3, Dundas face z −6345.2, rounded corner radius 19 at (156, −6364.3), the tall part's prow between two diagonals behind the corner | The prow's diagonals are 8-stud steps, clad flat above the drum |
| North-east, heights | The City's 3D Massing model (2026, refreshed 2026-12-09), roof over each part: drum and a 4 m strip along Yonge 16.4 m, the Yonge range behind its patio 20.9 m, back range 32.4 m (west strip 20.9 m), north wing 36.7 m, the tall part (prow, Dundas range, bend) 48.9 m, the bend's top, the core and the east end 53.9 m, the low front on the bend 16.4 m, a round bay (radius 10) on the east end 20.9 m. Before 2026-12-29: drum and range 21 m from photos, tall part 54.8–56.6 m from the outlines' derived heights, back and wing from OSM (22.6 and 26.2 m) | Floors in the model at 5.9, 11.7, 16.4, 20.9, 26.1 and 36.7 m. The 2026 photo agrees with a 16 m drum (it was the Yonge range behind it, seen over the drum, that read as 21 m) |
| North-east, corner drum (2026 photos) | A burger bar's glass front under its pale name band (to the 5.9 m floor), a glass storey, a store's name band (to the 11.7 m floor), a glass storey, the cinema's band to the top at 16.4 m; the bands run on along Dundas to the prow | |
| North-east, Yonge range (2026 photos) | Shopfronts under the sloping glass canopy on steel arms, dark glass and louvres between grey piers to 16.4 m, a green glass sign band standing on its edge, umbrellas on the patio behind it | Pier spacing approximate; the band's 2 m height is read off the photo |
| North-east, tall part | Dark grey (`steel` with a dark body); over the drum the prow carries a red billboard and a dark screen across its top that carries on along Dundas; grey fins, a bar's and a bowling alley's signs, two shop signs, a tall narrow screen, two big screens and a narrow one by the bend, two glazed storeys overhanging the sidewalk in front of the bend (5.9–16.4 m, from the massing) with a patio on top, a deep canopy on round columns with the cinema's name | Screen sizes read off photos and fitted under the 48.9 m roof |

Refined the same day: the NW corner's limestone texture, hoods and red door portal;
10 Dundas East's terrace screen, narrow screen, round-disc wall and extra signs.

**Dundas station's entrances, Sankofa Square and the Eaton corner (2026-12-27,
approved by the user: "make sure you include the correct subway entrances … the
sankofa square area … the eaton centre corner. Lets perfect these!").**

Real entrances (OSM `railway=subway_entrance`, fetched 2026-12-27; game x/z in the
1:1 frame; "level" is OSM's, not a mall label):

| Real entrance | Level | Real x, z | In the game |
|---|---|---|---|
| Yonge / Dundas north-west corner | 0 | 4, −6337 | Open stairwell in Dundas's north sidewalk along the kerb, as in OSM steps way 366869020 (top at x 3.7, going down eastward, 1.5 m wide) and Street View Aug 2025: ribbed concrete parapet with a steel rail, open at the west end, TTC sign on a post at the top. **Since S1 (2026-12-27):** the flight runs x 4→37 (y 0.75→−17, 20 steps, about 28°) to a landing at x 37..40 that opens through the southbound concourse's west wall at its north end; the well is open to x 39.5 (real: 49.6, where the real concourse is). Width 5 (z kerb−6.6..kerb−1.6). Sidewalk paving (real: brick) is left for the sidewalk chunk |
| Sankofa Square (stairs) | 0 | 182, −6246 | Stairs, up escalator and lift (StationKit entrance, "open" style: glass balustrade, no glass house) with the top step at z −6246, centred on x 188 (6 studs east of the real stairs), going down northward to a lobby under Dundas's south sidewalk (z −6278..−6300). **Since S1:** the lobby's west wall opens (z −6299..−6280) onto a short passage to the northbound concourse (x 146..160), as OSM's steps way 34370260 reaches it at (153, −6278) |
| Sankofa Square lift | 0 | 220, −6276 | Not separate: the lift is in the stairs entrance above |
| From Eaton Centre L1 / L2 (PATH) | −2 / −1 | 38–47, −6252..−6258 | The mall's doors stay at x 7.5 (`EATON_LINK`), ~35 studs west of the real one. **Since S1:** the passage goes north under Dundas's south sidewalk to z −6299, then east into the southbound concourse's south end (z −6299..−6280), as OSM's PATH reaches it at (49, −6282). The level −2 link to the underpass comes in S2 |
| From Atrium on Bay (PATH) | −1 | −23, −6346 | Not built |
| From The Tenor (PATH) | −1 | 153, −6333 | Not built |

Removed earlier: the searched street entrance at x 36, z −6520, which has no real
counterpart. Line 1 has 1 street entrance at Dundas in `state.entrances` (the
square) plus the NW stair, which belongs to the Eaton link (its own path check and
HUD entry).

Station layout since chunk S1 (2026-12-27; plan, sources and uncertain points in
[TMU_STATION_PLAN.md](TMU_STATION_PLAN.md)): side platforms at y −17 (track −22)
from z −6622 to −6162, centred on the real stop positions (z −6392); an unpaid
concourse beside each platform (SB x 40..54, NB x 146..160, z −6343..−6279.5)
with its fare line in the platform wall at z −6301 (three gates). The old shared
ticket hall, entry mezzanine, side halls with lifts and the y −49 underpass are
gone. The track ramps from −36 up to −22 between College and Dundas and back
down between Dundas and Queen.

Cross-section (studs, y): street and square paving 0.75; station roof (ceiling)
−4; passage, concourse and lobby ceilings −2.5; platforms, concourses, passages
and lobbies −17; track −22. The underpass (−33) comes in S2.

The square's stairs stay 6 studs east of the real ones (they were moved there to
clear the old side-platform lifts, and the square's canopy was then built round
them); moving them is part of the Sankofa entrance chunk.

Sankofa Square now has the corner canopy over the stairs (four grey columns, a
sloping roof rising toward Yonge, a high name beam on steel struts facing Yonge
with purple light under it, two angled screens), red planters along Yonge and
Dundas, and paving cut round the stairs. The two small glass canopies on the Yonge
edge, the low name sign and the tree and bench in the corner are gone (not in
Street View). Uncertain: column count and spacing, the beam's height (~50 studs).

The Eaton corner: the rounded corner block is now glazed with white bands, the
centre's name on a navy band across the corner, and a big screen on a steel frame
above it facing the crossing (Street View 2011, 2016, 2026). The made-up blue oval
tower behind is replaced by **Dundas Tower** (1 Dundas St W) on its real OSM
outline (`TorontoLayout.DUNDAS_TOWER`, 214 × 116 studs) and height (111 m = 364
studs), white with dark ribbon windows. Uncertain: its east end stands over the
Level 4 skylight of the corner atrium (plan u 1270–1382, v 70–156), which the real
tower may not.

10 Dundas East's Dundas face east of the curved screen was redone on
2026-12-28 from a photo (see the north-east rows above).
`DowntownLandmarks.dundasCorner` and `screenBuilding`'s masses option are no
longer used by these corners (kept as fallbacks).

- **Sankofa Square:** its paving now stops at Dundas St's south sidewalk,
  which bends south-east to Victoria St. The stage at the east end starts
  south of that bend. The north-east corner of the square used to lie under
  the road.
- **Dundas and Queen unpinned (2026-12-26):** `toronto_streets.py` no longer moves
  them (`PIN_AT_YONGE` is empty), so both are on their real lines along their
  whole length: Dundas 23 studs (7 m) south, Queen 6 studs (2 m) north. The
  buildings north of Dundas have their full depth back. The Eaton Centre
  doesn't move; its lot (`T.EATON`) now stops at Dundas's south sidewalk, with
  the corner block a stud onto it.

#### Kerb lines and sidewalk widths at Yonge & Dundas (measured 2026-12-27)

Source: OSM `area:highway` carriageway outlines (ways 1424532626–630, which trace
the kerbs) and `barrier=kerb` nodes, Overpass 2026-12-27; building faces from the
OSM building outlines used for the blocks. Game values are what Roads builds now.

| Leg | Real (OSM) | Game now | Difference |
|---|---|---|---|
| Dundas W, north sidewalk (NW stairs) | building −6343.6 to kerb −6329.6: **14.0** | −6344 to −6332: 12 | 2 narrow |
| Dundas W, carriageway | −6329.6 to −6287.3: **42.3** | −6332 to −6290: 42 | right width, 2.5 too far north |
| Dundas W, south sidewalk (Eaton Centre) | kerb −6287.3 to Eaton face −6252.1: **35.2** | −6290 to −6278: 12 | 23 narrow (the Eaton face is 26 too far north) |
| Dundas E, carriageway | −6327.5 to −6285.5: **42** | −6332 to −6290: 42 | right width, 4 too far north |
| Yonge (Edward–Dundas), west sidewalk | building ≈ 69 to kerb 83.2: **≈ 14** | 60 to 72: 12 | 2 narrow, building 9 too far west |
| Yonge, carriageway | 83.2 to 125.2: **42** (4 lanes) | 72 to 128: 56 | **14 too wide** |
| Yonge (Edward–Dundas), east sidewalk | kerb 125.2 to The Tenor 137.5: **12.3** | 128 to 140: 12 | about right, building 2.5 too far east |

The map's scale is right (Dundas's carriageway matches to half a stud). What is
off is how the width between the buildings is shared out: Yonge's road uses the
line-wide `yonge` kind (56), and the Eaton Centre's Dundas wall stands on the
real sidewalk.

Why the Eaton Centre's wall is on the sidewalk: its above-ground corner block
(EatonCentre/Exterior.lua `BOX_DU`, copied in Corner.lua) takes its Dundas face
from the leasing plan's **Level 2** outline (u 1414.5), and Level 2 is one storey
*under* the street. The plan's street-level floors (L3, L4) stop at u ≈ 1390–1392
near Yonge (z ≈ −6255), within 3 studs of OSM's face (−6252). So the real
building wall is at the L3 line, and Level 2 runs on under the sidewalk (where the
TMU passage leaves it, as OSM's PATH does). Avatar check: a default Roblox
character is about 5 studs tall, about 1.5 m at this scale, a little short of
a real adult, so at true scale streets read slightly wide, not narrow; the narrow
look is the wrong split above, not the map's scale.

#### City of Toronto survey at Yonge & Dundas (measured 2026-12-27)

Source: City of Toronto topographic mapping (Open Government Licence – Toronto),
refreshed 2026-11-23: Edge of Roadway (paved road area, so its edges are kerbs),
Physical Area of Sidewalks, and Building Outlines (traced from aerial photos, so
an overhang would show). Clipped to the map and projected into the game frame
(scripts kept in the session scratchpad; the data is not in the repo yet).
Cross-sections in studs:

| Cut | Building | Kerb | Road | Kerb | Building | Game now (building, kerb, kerb, building) |
|---|---|---|---|---|---|---|
| Yonge at z −6400 (north of Dundas) | W 70.3 | 83.0 | **42.0** | 125.0 | E 137.1 | 60, 72, 128, 140 (road 56) |
| Yonge at z −6200 (Eaton Centre corner) | W 42.0 (Eaton) | 82.6 | **42.0** | 124.6 | square | 64.5 (Eaton block), 72, 128 |
| Dundas at x 30 (NW stairs / Eaton) | N −6341.0 | −6329.3 | **42.4** | −6286.9 | S −6250.1 (Eaton) | −6344, −6332, −6290, −6278 |
| Dundas at x 170 (Sankofa side) | N −6345.3 | −6327.0 | **41.7** | −6285.3 | square | −6344, −6332, −6290 |

Sidewalks, real against game:
- Dundas W north (the NW stairs): **11.7** against 12, so about right. The
  narrow walk past the stairwell is real too: the stairwell takes about half the
  sidewalk.
- Eaton Centre on Dundas: **36.8** against 12.
- Eaton Centre on Yonge at the corner: **40.6** against 7.5.
- Yonge north of Dundas: 13.3 / 12.1 against 12 / 12.

The Eaton Centre's corner block really stands at x 42.4, z −6251.7 (City outline
with a building height, from the air, so it isn't an overhang). Its Yonge face
steps out to about 51–63 south of z −6090, and to about 70–73 near Queen (the
older Yonge storefronts). So the game's corner block is 22 studs too far east
and 27 too far north. The middle of the mall's Yonge face (game 57) is within
the real range.

K3 (2026-12-28, not tested): the corner block now stands at x 42.2 on Yonge,
with a 10.5-stud rounded corner and its Dundas face at z −6258, in line with the
long Dundas face on the plan's own wall. That opens the Yonge plaza in front of
the block to about 30 studs (x 42.2 to the kerb at 72; 40.6 once Yonge's kerb
moves in K2) and the Dundas one to 32 (z −6258 to the kerb at −6290; real
36.8). The remaining 7 studs on Dundas come from the plan's Dundas wall.

## Numbers

From the generated data:

| Area | Buildings | Towers / low-rise boxes | Boxes | Lawns |
|---|---|---|---|---|
| Financial District | 142 | 66 / 76 | 305 | 0 |
| St Lawrence | 171 | 44 / 127 | 368 | 16 |

Measured in a Studio playtest on 2026-12-15, both areas together (server
output, one run each):

| | Real blocks off (`AREAS` empty) | Both areas on |
|---|---:|---:|
| `[RealBlocks]` | 0 buildings, 0 parts | 309 of 313 buildings, 5,508 parts |
| Random buildings / downtown fillers | 3,019 / 1,398 | 2,869 / 1,411 |
| Toronto district parts | 104,481 | 106,953 |
| Toronto build time | 4.5 s | 4.5 s |
| Whole world | 152,032 | 154,504 |

So the two areas cost about **2,470 parts** more than the random buildings they
replace, with no change in build time. The Toronto district was already over
its 90,000 budget without them. Client frame rate is not measured yet.

Before the claim fix the same run built 283 buildings (5,121 parts). The 4
still missing are the genuine overlaps listed under "Data checks".

## Studio checks still to do

1. Output: `[RealBlocks] ...` and no `[RealBlocks] ... skipped` warning.
2. From Union, King & Bay and Queen & Bay: the skyline order matches the
   preview (white tower tallest, red granite next, the TD towers in black).
3. King and Queen stations' entrances are reachable, with no building over
   them. **Checked 2026-12-15:** King's entrance (Adelaide side, west of Yonge)
   and Queen's two pass the path check, and King's stairs house is clear.
4. Walk Yonge between Front and Queen: shopfronts face the street, with no
   gaps or overlapping boxes.
5. Plazas meet the sidewalks without a step. Nothing stands in a road.
6. Client frame rate looking at the skyline from the waterfront, before and
   after.

St Lawrence in Studio:

1. Output: `[RealBlocks] ...` with no `StLawrence skipped` warning.
2. From Front & Church: the Gooderham flatiron (red brick, copper roof) at the
   east end of the Wellington–Front block, Berczy Park lawn west of it.
3. King & Church: the cathedral's tower and green spire at King St, St James
   Park lawn east of it, the Sculpture Garden lawn across King.
4. The tallest tower is at Yonge & Wellington (88 Scott, 237 studs), under the
   Financial District's tallest.
5. Queen and King station entrances on Yonge's east side are still reachable.
6. Lawns meet the sidewalks without a step. Trees don't stand in a building.

## Data checks

A validator (written during the 2026-12-15 test, kept outside the repo) checks
both data files: boxes inside their block, clear of roads and sidewalks,
raised boxes and spires supported, no degenerate boxes, heights under 330, and
street entries matching `TorontoLayout`. All pass. Left over:

- Ground boxes of different buildings that overlap: 21 pairs in the Financial
  District, 4 in St Lawrence, nearly all slivers about 1 stud wide. Two are
  real: an unnamed 204-stud tower (OSM way 219070851) shares the Sheraton
  podium's footprint, and way 142432172 overlaps Toronto-Adelaide by about 104
  square studs. At runtime the later one is trimmed or dropped.
- Lawns under buildings (St Lawrence Hall, the cathedral, Gooderham) are
  harmless: lawns only go on free cells.

## Adding the next area

Add an entry to `AREAS` in the tool: a cache key, bounding box, a regex for the
OSM street names, the in-game streets with their kinds, real half
right-of-way widths, and optionally `columns`, `parks` and `retail`. Add
signature names. Fetch, run it and check the SVG. Then add the data module to
`AREAS` in `RealBlocks/init.lua` and measure. Suggested next: Queen–Dundas east
of Yonge (Church–Jarvis, coordinate with the Eaton Centre work), or Front St to
the Esplanade (the St Lawrence Market South, Meridian Hall, the Hockey Hall of
Fame). The latter needs the waterfront layout south of Front settled first.

## Decisions this raises

- **Block depth.** Towers are slim because downtown roads are wide. Narrower
  downtown streets (closer to real: King and Queen are two lanes with
  streetcar tracks) would make deeper blocks. That changes the map scale and
  needs approval.
- **York St and Union's position.** Real Union Station runs from York St to
  Bay St. In game it's centred about 100 studs further west, and York St
  doesn't exist. Adding York St and moving Union moves a landmark, so it needs
  approval.
- **Wellington St east of Church.** In reality Wellington ends at Church, where
  it meets Front St (the flatiron's point). In game it runs straight on to
  x = 1060, cutting the real King–Front block between Church and Jarvis in two
  (St Lawrence Hall's block). Ending the in-game Wellington at Church would be
  truer, but it changes the road layout, so it needs approval.
- **Front St East's angle.** Real Front St slants about 90 m south between Yonge
  and Jarvis; in game it's straight. Columns mode absorbs this, so nothing moves.
- **Random towers elsewhere** can still reach about 640 studs (glass style ×
  height factor 2.4 at King). That's taller than these real towers and than
  the CN Tower's pod. Capping the random heights to the same curve would
  make the rest of the skyline consistent.
