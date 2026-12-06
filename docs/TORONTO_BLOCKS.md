# Real buildings in downtown blocks

Pilot area: the **Financial District**, Front St to Queen St, University Ave to
Yonge St (10 blocks). This replaces the random buildings there with the real
ones from OpenStreetMap, fitted to the in-game blocks.

**Status: implemented, not yet tested in Studio.** See
[Development status](DEVELOPMENT_STATUS.md).

| Piece | Where |
|---|---|
| Offline tool: fetch OSM, fit buildings to blocks, write data and a preview | [`tools/geo/toronto_blocks.py`](../tools/geo/toronto_blocks.py) |
| Generated data (do not edit by hand) | [`World/RealBlocks/Data/FinancialDistrict.lua`](../src/server/World/RealBlocks/Data/FinancialDistrict.lua) |
| Builder (parts, treatments, plazas) | [`World/RealBlocks/init.lua`](../src/server/World/RealBlocks/init.lua), called from `Districts/Toronto.build` before the random frontage buildings |
| Preview: overhead and skyline | [`docs/geo/blocks-financialdistrict.svg`](geo/blocks-financialdistrict.svg) |

## Why buildings can't be copied at true size

The map compresses distances between streets (about 0.8 studs per metre north to
south downtown) but keeps roads, cars and people at player scale. Downtown
roads take 48–84 studs of the 108–128 studs between street centres. The blocks
left over are thin strips:

| In-game block | Lot size (studs) | Real (m) | Scale x / z (studs per m) |
|---|---|---|---|
| University–Bay | 113 × 41–62 | 343 × 67–133 | 0.33 / 0.32–0.64 |
| Bay–Yonge | 345 × 41–62 | 178 × 67–133 | 1.94 / 0.32–0.64 |

Bay–Yonge is twice as wide as real because the Eaton Centre (1 stud per plan
foot) sets the distance between Bay and Yonge. University–Bay is a third of
real and also holds York St, which doesn't exist in game. A 50 m tower can't
be deeper than its block, so every tower is slimmer than the real one.

## How a building is fitted

1. Same frame as the waterfront work: metres east along the street grid (u)
   and south along Yonge (v).
2. Each real block, lot line to lot line, maps linearly onto the in-game block.
   So every building keeps its block, its frontage and its order along the
   street.
3. Towers (40 m and up, or with raised parts) may be at most 2.4 times more
   stretched one way than the other (`ASPECT`). In the stretched Bay–Yonge
   blocks they are narrowed about their centre. That leaves plaza around them.
4. OSM 3D parts give the setbacks and podiums. Where only the tower was
   modelled, the rest of the outline becomes a podium as high as the lowest
   ground part (8–40 m).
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
| `chateau` | Stone with stepped copper roofs | Royal York hotel |
| `glass`, `stone`, `concrete`, `brick` | Generic, by OSM material or age | Everything else |

## At runtime

- If an area's streets no longer match `TorontoLayout` and `Roads.KINDS`, the
  area is skipped with a warning; otherwise it would stand in the road. Rerun
  the tool after moving a street.
- Lots taken earlier win. These are the subway entrances placed by World/Transit
  during layout. A real building over one is cut back to its larger free side
  (if at least 35 % is left), otherwise dropped. Its raised parts go with it.
- Open cells inside a block become paved plaza at sidewalk height (PARK). The
  random frontage and filler buildings skip the whole area.
- Every building is its own Model (streaming low detail far away). Shopfronts
  (fictional names, `Stores.facade`) go on low masonry buildings facing Yonge,
  King, Queen and Bay. Lit lobbies go everywhere else.
- The builder draws from its own random stream (seed 1986 + 101). The random
  buildings elsewhere still change, though: the frontage pass now skips these
  lots, so the district's stream reaches later roads in a different state.
  Random shops and their interiors elsewhere will move.

Output line: `[RealBlocks] N real buildings, P parts`.

## Numbers

From the generated data: 142 buildings (66 towers, 76 merged low-rise boxes)
and 285 boxes. An offline count of the builder's parts estimates about 2,600
parts plus plazas. **Not measured.** Compare against the random buildings
it replaces: run "Measuring" in [World geography](WORLD_GEOGRAPHY.md) with the
area on and off. To switch it off, empty `AREAS` in `RealBlocks/init.lua`.
Record the results in the [Performance audit](PERFORMANCE_AUDIT.md).

## Studio checks still to do

1. Output: `[RealBlocks] ...` and no `[RealBlocks] ... skipped` warning.
2. From Union, King & Bay and Queen & Bay: the skyline order matches the
   preview (white tower tallest, red granite next, the TD towers in black).
3. King and Queen stations' entrances are reachable, with no building over
   them.
4. Walk Yonge between Front and Queen: shopfronts face the street, with no
   gaps or overlapping boxes.
5. Plazas meet the sidewalks without a step. Nothing stands in a road.
6. Client frame rate looking at the skyline from the waterfront, before and
   after.

## Adding the next area

Add an `AREA` entry in the tool: bounding box, the in-game streets with their
kinds, and real half right-of-way widths. Add signature names. Run it, check
the SVG, add the data module to `AREAS` in `RealBlocks/init.lua`, then measure.
Suggested order: St Lawrence (Yonge–Jarvis, Front–Queen), then Queen–Dundas
(coordinate with the Eaton Centre work).

## Decisions this pilot raises

- **Block depth.** Towers are slim because downtown roads are wide. Narrower
  downtown streets (closer to real: King and Queen are two lanes with
  streetcar tracks) would make deeper blocks. That changes the map scale and
  needs approval.
- **York St and Union's position.** Real Union Station runs from York St to
  Bay St. In game it's centred about 100 studs further west, and York St
  doesn't exist. Adding York St and moving Union moves a landmark, so it needs
  approval.
- **Random towers elsewhere** can still reach about 640 studs (glass style ×
  height factor 2.4 at King). That's taller than these real towers and than
  the CN Tower's pod. Capping the random heights to the same curve would
  make the rest of the skyline consistent.
