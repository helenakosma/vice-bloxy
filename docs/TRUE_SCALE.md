# True scale: the lake to Bloor at 1:1

Approved by the user 2026-12-25: "make sure to match every street to what it is
on the map. dont mix and match", then "for now lake to bloor". Status:
**Implemented, not yet tested** (see [Development Status](DEVELOPMENT_STATUS.md)).

## The rule

One projection for the whole map, with no piecewise scales and no stretched
blocks. Every street, building and campus goes through it.

`tools/geo/frame.py` (frame id `yonge-1to1-2026-12-25`):

- Scale: K = 3.2808 studs per metre (1 stud per foot, the Eaton Centre's scale).
- Rotation: the game's −z is Yonge St's bearing, 17.3° west of true north. Game x
  runs east along the grid.
- Origin: Yonge St & Queens Quay (43.6419471, −79.3746696) is game (100, −836).
- `game(lat, lon)`, `latlon(x, z)`, `game_m`/`local_m` (local metres) and
  `Roads` (the generated streets' road bands, for the generators).

The data files carry the frame id. `World/UofT`, `World/Campus` and
`World/RealBlocks` warn, and RealBlocks skips its areas, if their data was made
in another frame.

## Streets

`tools/geo/toronto_streets.py` reads OpenStreetMap highways (trunk to
residential, with streets under construction, because Queen St at Yonge is tagged
`construction` during the Ontario Line works). It writes:

- `src/server/World/Streets.lua`: `{ name, kind, { x1, z1, x2, z2, ... } }` per
  street run, big streets first, plus `places` (CN Tower, Rogers Centre, Union,
  City Hall, Market Square, HTO Park, Sugar Beach) and `rects` (Market Square,
  Sankofa Square).
- `tools/geo/data/streets_game.json` (the generators' input) and
  `docs/geo/streets.svg`.

Streets are real polylines (Queen, King and Front are not parallel to Yonge, so
snapping them would put them up to hundreds of studs off). Road widths come from
`Roads.KINDS`: major (Queen, King, College, Bloor, Bay, Church, Jarvis...),
street, residential, `wide` (Spadina Ave), `grand` (University Ave). The kinds
are wider than the real roads, so sidewalks eat a little of each lot.

The deliberate exceptions, all in the generator:

| What | Why |
|---|---|
| Yonge St is straight at x = 100 | Line 1 and every station sit under it. The real Yonge bows 31–100 studs west and back between the lake and Bloor |
| Queens Quay is straight at z = −836 | The shoreline isn't real yet (paused waterfront work, docs/WATERFRONT_DESIGN.md). The real Queens Quay is at about −1388 near Bathurst and −506 east of Yonge |
| Queen St moved 5 studs, Dundas St 24 studs, whole street | They meet Yonge where the Eaton Centre's plans put them (Queen −4819, Dundas −6334) |
| James St is left out | It's the Eaton Centre's west lane, closed to cars |

### Checked against Google Maps

Game intersections taken back to lat/lon with `frame.latlon`, compared with
Google Maps' own coordinates for the same intersection:

| Intersection | Google | Game → lat/lon | Off by |
|---|---|---|---|
| Queen & Bathurst | 43.6471933, −79.4039899 | 43.647187, −79.403978 | ~1 m |
| Queen & Parliament | 43.6556001, −79.3644429 | 43.655601, −79.364443 | <1 m |
| College & Bathurst | 43.6564468, −79.4076927 | 43.656467, −79.407706 | ~2 m |
| College & Spadina | 43.6579468, −79.4001475 | 43.657942, −79.400040 | ~9 m (carriageways averaged) |

## What else moved onto the projection

- `TorontoLayout`: `T.STREETS`, `T.FRAME`, `T.BOUNDS` (x −7050..4550, z
  −12000..−800), `T.streetX`/`T.streetZ`, landmarks from `Streets.places`.
  Stations keep their real z (Wellesley −9576, Bloor-Yonge −11587). The old
  `TRUE_X`/`TRUE_Z` shift tables only place older pieces now. West of Yonge,
  nothing moves (the Eaton Centre is already true scale against Yonge).
- UofT (`tools/geo/uoft_campus.py`) and TMU (`tools/geo/tmu_campus.py`) use
  `frame.py` and the generated road bands. Their streets come from
  `World/Streets`. TMU's campus rectangle stops at Dundas's north sidewalk at
  Yonge, because Dundas bends south going east.
- RealBlocks (`tools/geo/toronto_blocks.py`): every building at its real
  footprint. Blocks are the land between the generated road bands, split into
  rectangles, and named for their nearest streets. Financial District: 463
  buildings. St Lawrence: 414.
- `Shared/Regions`, `Util.GRID`, the water tiles, the phone's area name and the
  minimap follow the new bounds.

## North of Bloor (switched off, not deleted)

`TorontoLayout.NORTH_OF_BLOOR = false` gates Rosedale to Finch, Highway 401, the
expressway, Yonge-Eglinton Centre, the North York towers, Mel Lastman Square,
Mount Pleasant Cemetery and the midtown side streets. Line 1 runs from Union to
Bloor-Yonge.

## Known gaps

- The platform signs still say FINCH (`Transit.lua`, `StationKit.lua` aren't
  edited without approval).
- `home.finch_studio` can't be placed (its station is off). It warns at startup.
- The shoreline, Queens Quay and the islands are the legacy layout. There's no
  Gardiner Expressway.
- Outside UofT, TMU, the Financial District and St Lawrence, buildings are
  generic city fill. That's 72,800 of them, most of the part count.
- Real buildings are axis-aligned boxes, so buildings that sit off the grid
  (St James Cathedral, Royal Bank Plaza) come out as stair-steps.
- Not walked, driven or looked at in game yet.

## Regenerating

```bash
python3 -I tools/geo/toronto_streets.py OSM_STREETS_JSON
python3 -I tools/geo/uoft_campus.py OSM_UOFT_JSON
python3 -I tools/geo/tmu_campus.py OSM_TMU_JSON
python3 -I tools/geo/toronto_blocks.py CACHE_DIR
```

Streets first: the other three read `tools/geo/data/streets_game.json`.
