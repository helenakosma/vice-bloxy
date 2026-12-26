# University of Toronto (St George campus) at true scale

> **2026-12-25: strict 1:1.** The data is now generated in the one map projection (`tools/geo/frame.py`) against the real streets (`World/Streets`); any per-block fitting or stretching described below is superseded. See [True scale](TRUE_SCALE.md).

College St to Bloor St, Spadina Ave to University Ave (Queen's Park), built
2026-12-25 at 1 stud per foot, the Eaton Centre's scale. Approved by the user
2026-12-25 ("make it 1:1 even if its costly"). Code: `src/server/World/UofT/`
(builder `init.lua`, generated `Data.lua`). Preview:
[campus-uoft.svg](geo/campus-uoft.svg).

## Sources

- **Positions, outlines, heights:** OpenStreetMap buildings, streets, footpaths,
  parks, grass and sports fields (© OpenStreetMap contributors, ODbL 1.0), fitted
  by `tools/geo/uoft_campus.py`. Heights use the map's height curve
  (`tools/geo/toronto_blocks.py` `HEIGHT_CURVE`).
- **CN Tower, Rogers Centre, HTO Park:** the same source, measured along Front St
  and Queens Quay as a share of University Ave to Spadina Ave (880 m there).
- **Look:** treatments from OSM tags (`building:material`) where present,
  otherwise from the building's name and type (`style_of` in the tool). Not
  surveyed: check against photos before calling any building's look accurate.
- Real names are kept for the university and its buildings (signs on the
  best-known ones), as for TMU. Shops stay fictional; the Bata Shoe Museum is
  built from its outline with no sign.

Overpass queries (bbox south, west, north, east). Ways and tags:

```
[out:json][timeout:90];
( way["building"](43.6560,-79.4060,43.6705,-79.3880);
  way["highway"](43.6560,-79.4060,43.6705,-79.3880);
  way["leisure"](43.6560,-79.4060,43.6705,-79.3880);
  way["landuse"="grass"](43.6560,-79.4060,43.6705,-79.3880); );
out geom tags;
```

Multipolygon buildings (Hart House, Trinity, Knox, Massey College...) need their
members, which `out geom tags` drops, so they come from a second query merged in:

```
[out:json][timeout:60];
relation["building"](43.6560,-79.4060,43.6705,-79.3880);
out geom;
```

Regenerate with `python3 -I tools/geo/uoft_campus.py <extract.json>`. This
rewrites `World/UofT/Data.lua` and the SVG.

## The frame

- u: metres along Bloor St (east +), v: metres north of Bloor's centre line.
  Toronto's grid is turned about 16° from true north; the game's streets are
  square to the axes, so u runs along game +x and v along −z.
- x = −520 + (u − 300) × 3.2808. Queen's Park at Bloor (u = 300) is the game's
  University Ave.
- z runs linearly from Bloor's centre line (z −6914) to College's (z −3587) for
  each u, so both streets land exactly on the game's (College slants about 14 m
  against Bloor across the campus).
- Buildings are sampled on the game's 4-stud grid and merged into boxes.

> 2026-12-25, later the same day: the downtown true-scale stretch
> ([TMU campus](TMU_CAMPUS.md)) moved College and everything north of it a further
> 4,673 studs north. College is now at z −8260 and Bloor at −11587; Data.lua was
> regenerated. The tables below are the UofT step on its own.

## The map change

Real College to Bloor is 1014 m at St George St (3327 studs at this scale); the
map had 807 studs. Queen's Park to Spadina is 797 m (2615 studs); the map had
270 studs from University Ave to Bathurst St.

- `TorontoLayout.shiftZ`: College to Bloor stretches evenly (Wellesley St and
  Wellesley station keep their share of the way); Bloor and everything north of
  it move `UOFT_GROW` = 2520 studs further north.
- `TorontoLayout.shiftX` (new): everything west of University Ave widens. The
  strip from University to Bathurst stretches to 2863 studs; Bathurst and
  everything west of it move `WEST_GROW` = 2593 studs west. Spadina Ave is new,
  270 studs east of Bathurst.
- Unchanged: the Eaton Centre, its elevations and passages, station geometry,
  College St and everything south of it, University Ave and everything east of it.

| | Before | After |
|---|---:|---:|
| College St and station | −3587 | −3587 |
| Wellesley St and station | −3970 | −5166 |
| Bloor St / Bloor-Yonge | −4394 | −6914 |
| Finch station | −9204 | −11724 |
| Map bounds `minZ` (`Regions` mainland too) | −9640 | −12160 |
| Bathurst St x | −790 | −3383 |
| Expressway x (`Layout.EXPRESSWAY_X`) | −900 | −3493 |
| Map bounds `minX` / West Edge Rd | −1150 / −1100 | −3743 / −3693 |
| Spadina Ave x | — | −3113 |
| St George St x | — | −2074 |
| CN Tower x | −560 | −1575 |
| Rogers Centre x | −680 | −2129 |
| HTO Park beach x | −700..−630 | −2457..−2058 |
| ROM (crystal) | −570, −4490 (north of Bloor) | −768, −6826 (its real site, south of Bloor) |
| `Util.GRID` | x −1900..2400, z −9800..1400 | x −4500..2400, z −12400..1400 |

Also changed to match: `Regions` (mainland, Harbourfront, harbour, dockwall,
swim bounds, lake terrain, HTO Park, and a new "University of Toronto" area the
phone shows), the land tiles in `Districts/Toronto` (sized from the bounds), the
midtown side streets (now from Bathurst + 160), the legacy water tiles in
`World/init`. Wellesley St now ends at University Ave, like the real one; Hoskin
Ave and Harbord St carry on west at their real positions.

## Measured (Studio playtest, single player, 2026-12-25)

| | Before | After |
|---|---:|---:|
| Toronto district parts | 106,863 | 205,129 |
| Toronto build time | 8.1 s | 13.7 s |
| Waterfront parts | 103 | 182 |
| Transit parts | 27,489 | 29,214 |
| Highways parts | 2,536 | 3,885 |
| Whole world parts | 141,618 | 242,937 |
| Whole world build time | 11.5 s | 18.5 s |
| UofT campus (253 buildings, lawns, trees, paths) | — | 7,767 |

Most of the increase is the new city land the stretch opens up (frontage and
filler buildings west of University Ave and between College and Bloor), not
the campus. Toronto is now about 115,000 parts over its 90,000 budget. Client
frame rate, memory and streaming have **not** been measured yet.

## Known gaps and uncertain details

- The Ontario Legislature is left out: the game's straight University Ave runs
  where it stands (the real avenue splits round Queen's Park).
- Spadina Crescent (the circle at College round the Daniels Building) is not
  built; Spadina is straight, and the Daniels Building is cut where it meets the
  road.
- Hart House's and University College's towers are simplified; Robarts is its
  outline at full height, without the fins.
- Building treatments are guessed from names where OSM has no material tag.
- Street names on the stretched downtown blocks west of University Ave are the
  old grid's (Queen, King, Dundas...); the real streets there (Beverley, McCaul,
  Huron south of College, Kensington) are not added.
- Not tested in play: walking and driving the new streets, Line 1 over the longer
  College–Bloor run, the minimap at the new size, the lake terrain's reach.
