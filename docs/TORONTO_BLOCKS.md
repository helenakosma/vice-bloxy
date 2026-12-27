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
| North-east, drum | Curved glass drum (radius 44) on the corner, 4 storeys to 52 studs: storefronts under a glass canopy on steel arms, two glazed storeys with grey spandrels, the store's name round the top storey, the cinema's crown | Radius: OSM's footprint is stepped |
| North-east, curved screen | The 10-storey bar steps back 8 studs above the drum and curves (radius 36); one ad spread over 10 panels, round the curve and on along Dundas | The setback and the screen's real extent |
| North-east, masses | The rest of the OSM boxes (3 to 10 storeys) in grey metal and glass bands (`steel` style), a tall screen on the higher block facing Yonge, shopfronts and canopy along Yonge and Dundas | The upper floors' real cladding and the other screens on Dundas |

Refined the same day: the NW corner's limestone texture, hoods and red door portal;
10 Dundas East's terrace screen, narrow screen, round-disc wall and extra signs.

**Dundas station's entrances, Sankofa Square and the Eaton corner (2026-12-27,
approved by the user: "make sure you include the correct subway entrances … the
sankofa square area … the eaton centre corner. Lets perfect these!").**

Real entrances (OSM `railway=subway_entrance`, fetched 2026-12-27; game x/z in the
1:1 frame; "level" is OSM's, not a mall label):

| Real entrance | Level | Real x, z | In the game |
|---|---|---|---|
| Yonge / Dundas north-west corner | 0 | 4, −6337 | **Rebuilt 2026-12-27 (chunk 1):** an open stairwell in Dundas's north sidewalk along the kerb, as in OSM steps way 366869020 (top at x 3.7, going down eastward, 1.5 m wide, 30 steps) and Street View Aug 2025: ribbed concrete parapet with a steel rail, open at the west end, TTC sign on a post at the top. Flight x 3→30 (y 0.75→−17), well open to x 36.5, width 5 (z kerb−6.6..kerb−1.6); landing at the foot, then a room under Dundas (to z kerb+9) opening into the Eaton Centre passage's east wall. Where the flight dips below the passage ceiling it is boxed in to the floor (the passage keeps x −2.5..~5.7 there). The door and vestibule in the corner building's 3rd bay are gone (a shop door again). **Uncertain / differs:** the real well runs to x 49.6; ours stops at 36.5 because the station's west platform hall (TMUStation reserve x 27..65, up to y −1.5) is under the rest, so the flight is about 33° over 27 studs. Sidewalk paving (real: brick) is left for the sidewalk chunk |
| Sankofa Square (stairs) | 0 | 182, −6246 | Stairs, up escalator and lift (StationKit entrance, "open" style: glass balustrade, no glass house) with the top step at z −6246, centred on x 188 (6 studs east of the real stairs), going down northward; lobby under Dundas's south sidewalk; side passage north along x 188 to the station's unpaid mezzanine (door at z −6439..−6419) |
| Sankofa Square lift | 0 | 220, −6276 | Not separate: the lift is in the stairs entrance above |
| From Eaton Centre L1 / L2 (PATH) | −2 / −1 | 38–47, −6252..−6258 | Unchanged: the mall's atrium link at x 7.5 (`EATON_LINK`), ~35 studs west of the real one |
| From Atrium on Bay (PATH) | −1 | −23, −6346 | Not built |
| From The Tenor (PATH) | −1 | 153, −6333 | Not built |

Removed: the searched street entrance at x 36, z −6520 (west of Yonge ~210 studs
north of Dundas), which has no real counterpart. Line 1 now has 1 street entrance
at Dundas in `state.entrances` (the square) plus the NW stair, which belongs to
the Eaton passage (its own path check and HUD entry).

Cross-section (studs, y): street and square paving 0.75; passage and lobby
ceilings −2.5; concourse, passages and the TMU unpaid mezzanine −17; platforms
−31; unpaid underpass −49. The NW stair drops 17.75 over 32 (same as the station
kit's stairs).

Why the square's stairs are 6 studs east: the station's east side passage must
run at x 177..199 to clear the side-platform lifts and stairs (TMUStation reserves
up to x 180 at those depths); the stairs' lobby sits on that line and the passage
leaves through its far wall. Also uncertain: which way the real stairs run (here
north, down toward Dundas); the real mezzanine is at the station's south end under
Dundas, while the game's is at its north end, so the passages are longer than the
real ones.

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

Not yet like the real thing: the screens on 10 Dundas East's Dundas face east of
the curved screen.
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
