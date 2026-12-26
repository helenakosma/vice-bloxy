# TMU campus (Dundas to Gerrard, Yonge to Church)

The Toronto Metropolitan University block north of Yonge & Dundas, rebuilt
2026-12-15. Code: `src/server/World/Campus/` (builder `init.lua`, generated
`Data.lua`), lifts in `Services/Housing`. Preview: [campus-tmu.svg](geo/campus-tmu.svg).

## Sources

- **Positions:** OpenStreetMap buildings, parks and streets (© OpenStreetMap
  contributors, ODbL 1.0), from the Overpass query below. The buildings are
  fitted by `tools/geo/tmu_campus.py`.
- **Look:** the design reference sheets the user supplied (Gould St public
  realm, Kerr Hall, the Student Learning Centre, the district and master plan).
  These are illustrations, not surveys. Colours, the diagrid, the cupola and
  the street furniture come from them.
- Real names are kept for the university and its buildings, as elsewhere on the
  map. Shops stay fictional.

Overpass query (bbox south, west, north, east):

```
[out:json][timeout:60];
( way["building"](43.6555,-79.3860,43.6625,-79.3750);
  relation["building"](43.6555,-79.3860,43.6625,-79.3750);
  way["highway"](43.6555,-79.3860,43.6625,-79.3750);
  way["leisure"](43.6555,-79.3860,43.6625,-79.3750); );
out geom tags;
```

Regenerate with `python3 -I tools/geo/tmu_campus.py <extract.json>`. This
rewrites `World/Campus/Data.lua` and the SVG.

## The map change

Real Dundas to Gerrard is 340 m. The distance scale left it 169 studs
(0.5 studs/m), too shallow for Gould St and the buildings on either side.
`TorontoLayout.CAMPUS_GROW = 120` (approved by the user 2026-12-15) moves Gerrard
St and everything north of it 120 studs further north. The cut is at
pre-shift z −2000. Dundas St, the Eaton Centre, Dundas station and everything
south stay where they were.

| | Before | After |
|---|---:|---:|
| Dundas St centre | −3131 | −3131 |
| Gerrard St centre | −3300 | −3420 |
| College St and station | −3467 | −3587 |
| Finch station | −9084 | −9204 |
| Map bounds `minZ` (`Regions` mainland too) | −9520 | −9640 |

Rects that straddle the cut stretch. The screens building west of Yonge
(`DUNDAS_NW`) keeps its 95-stud depth on Dundas, and the rest of that block
fills with city.

## Layout (game studs, after the stretch)

The frame is metres east of Yonge's centre line and north along Yonge from
Dundas, both fitted to OSM. Gould St runs straight east from Yonge. Dundas
slants (it is 77 m further south at Church), so the south block is deeper at
Church than at Yonge. Each real block maps linearly, lot line to lot line, onto
the game block.

| Area | x | z | Notes |
|---|---|---|---|
| South block (`CAMPUS_SOUTH`) | 140..279 | −3263..−3173 | Dundas lot line to Gould |
| Gould St (`GOULD`) | 140..279 | −3287..−3263 | 24-stud pedestrian street |
| North block (`CAMPUS_NORTH`) | 140..279 | −3396..−3287 | Gould to Gerrard lot line |
| 10 Dundas East (`DUNDAS_NE`) | 140..184 | −3263..−3173 | screens building, Yonge & Dundas NE |
| Student Learning Centre (`TMU_SLC`) | 140..168 | −3318..−3292 | Yonge & Gould NE, widened 8 studs east |
| Kerr Hall (`TMU_KERR`) | 196..279 | −3390..−3292 | four wings round the quad |
| DCC tower and residence (`TMU_DCC`) | 250..279 | −3220..−3188 | on Church, widened 12 studs west |

East–west stays at half scale (139 studs for Yonge to Church, 276 m). The
two hand-built buildings that need width take it from their neighbours. 22
other buildings come from their footprints: the Library, Podium, Jorgenson,
Image Arts, the Image Centre, the Victoria Building, the Student Campus Centre,
the churches, Oakham House and others. Concrete, brick or church styles are
built through `World/RealBlocks`. Thin slivers are dropped. A building
squeezed narrow is capped at 5× its narrow side in height: for example, John
Frank Place goes from 110 to 30 studs.

## Gould St cross-section (north to south, 24 studs)

| Band | Width | Contents |
|---|---:|---|
| North frontage zone | 6 | LED poles every 22 studs with blue TMU banners; benches, planters, bike racks; cafe tables outside the SLC |
| Dark edge band | 0.8 | |
| Central corridor | 12 | light pavers, a dark cross band every 16 studs |
| Dark edge band | 0.8 | |
| South frontage zone | 6 | as the north; cafe tables outside Image Arts |

Paving top is `Util.WALK_TOP` (0.75), the same as the sidewalks, so there is no
step at Yonge or Church. Five bollards at each end keep cars out (gaps of 3.1
studs). The grid cells are WALK. No cars, no lane paint, no signals.

## The residence: route and elevations

Route: Church St west sidewalk (the `home.tmu_residence` anchor, x 283) →
lobby door (8 wide, middle of the Church St front) → lift panel on the lobby's
west wall ("Up to the suites", residents only) → floor 12 landing → corridor →
your suite door ("Go inside", your suite only) → your room (instanced, as
before). Going back: the suite door puts you in the corridor, then the lift
goes "Down to the lobby", open to anyone.

| Level | y (studs) | What |
|---|---:|---|
| Sidewalk, lobby floor | 0.75 | Marble floor; front desk, mailboxes, seating (lazy) |
| Lobby ceiling | 16–17 | Concrete slab |
| Podium | 17–62 | Glass, a white band per floor (8 academic floors in reality) |
| Tower, solid | 62–100 | Set back 3 studs from the west and north |
| **Floor 12, suites** | 100–112 | Hollow storey: landing, corridor 6 wide, suites 1201–1206, a lounge across the south end behind glass |
| Tower, solid | 112–153 | 27 floors in reality |

The suites floor sits inside an otherwise solid tower. Only the lobby and
floor 12 are walkable. The suite doors (tag `HomeDoor`) and lift panels (tag
`HomeLift`) are always present, so each character's suite stays the same.
The lobby furniture and the lounge (kitchen, laundry, sofa, study table) are
built only while someone is near (`EatonCentre/Lazy`).

## Uncertain or simplified

- Kerr Hall's wing depths (14 and 16 studs) and its gates (Gould and Gerrard)
  follow the reference sheet, not a survey. The real building has more
  entrances.
- The cupola sits over the Gould gate, as on the sheet. Its real position is
  not checked.
- SLC: no rear exterior stair yet. The Library is right behind the SLC's east
  face. The diagrid is drawn with white mullions over plain blue glass. A
  triangular frit texture would look closer.
- The DCC's real residence floors and number of suites per floor are not
  modelled. Floor 12 and six suites are a game choice.
- The block east of Church (Pitman Hall, George Vari Engineering) is now
  ordinary city fill.
- The old `DowntownLandmarks.tmu` builder is no longer called. It is kept until
  you decide to delete it.

## Checks

- Offline simulation (perf mocks; Toronto district built with the real Roads,
  Buildings, RealBlocks and Campus code):
  - The whole campus is 562 parts. The two lazy interiors are 13 parts each.
  - 6 suite doors, 2 lift panels and 1 location anchor.
  - No free cells are left in either campus block, so no random fillers land
    there. Gould St's cells are all WALK.
- Studio playtest (2026-12-15, one player, a University student with the
  residence lease):
  - Built without errors. `[Campus]` 477 parts with 16 generic buildings (see
    below). 6 suite doors and 2 lift panels are registered, each with its
    prompt.
  - Looked at Gould St, the SLC from Yonge, Kerr Hall's quad and the DCC from
    Church. Nothing is missing or floating.
  - Residence loop works: lobby → "Up to the suites" → floor 12 → "Suite 1201
    / Go inside" → the room → "Leave" (back in front of 1201) → "Down to the
    lobby".
  - Fixed during the test:
    - The café tables and two poles on Gould's south side stood in the mouth
      of the Dundas station entrance (see below). Gould now leaves any
      subway entrance mouth clear (`Transit.entranceMouths`).
    - A white facade band cut through the hollow floor 12 at waist height and
      hid the carpet. The bands now skip that storey, and floor 12 has its own
      carpet slab.
    - The cupola was rust-textured (CorrodedMetal). It is now plain copper
      green.
  - World totals, same place, before this work → after: Toronto 106,929 →
    106,851; Transit 34,298 → 27,486; Highways 8,526 → 2,536; total 154,480 →
    141,603 parts (−12,877). Startup 7.2 s → 6.7 s, one run each.
  - Dundas station's east entrance had moved onto Gould St (x 212, south
    side), because Transit places entrances before the districts build and the
    stretch made the campus's south block the nearest open land.
- Dundas station's east entrance moved to Dundas St (2026-12-24, approved):
  - `Campus.claim` holds all open campus land until `Campus.build`, except
    `T.DUNDAS_EAST_ENTRANCE` (x 184..236, z −3251..−3173: just east of 10
    Dundas East, at Victoria St). Transit's search then puts the entrance at
    x 212, z −3209, facing Dundas, with its mouth on the Dundas sidewalk
    (z −3189). The land behind it stays held, so it can no longer face Gould.
  - Checked offline with the real Toronto, Transit layout and Campus code: the
    entrance lands there. The campus builds 16 of its 22 generic buildings
    (500 parts), because the entrance lot covers 6 footprints between Victoria
    and the DCC. No open cells are left on either block.
  - A Studio run with only the hold (no open lot) left Dundas without an east
    entrance at all. That is why the lot is kept open.
- **Not yet tested in Studio:**
  - the Dundas St entrance (offline only);
  - a non-resident refused at the lift ("Residents only");
  - a full ride on Line 1 (only checked that the Dundas tunnel and track
    stream in both ways and a train arrives);
  - FPS against [Performance audit](PERFORMANCE_AUDIT.md).
