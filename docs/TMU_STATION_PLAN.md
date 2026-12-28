# TMU (Dundas) station: plan to match the real layout

Status: S1 **approved and implemented, not tested** (2026-12-27). S2–S4 not
started. See "S1 as built" below.
Frame `yonge-1to1-2026-12-26` (x east, z south, 3.2808 studs/m, Yonge at x 100).
In code the station is still called `DUNDAS`; its signs already say TMU.

## Sources

| Source | What it gives |
|---|---|
| TTC station page, ttc.ca/subway-stations/tmu-station (read 2026-12-27) | Side platforms. 3 levels: street, **platforms**, **unpaid underpass**. A separate fare-paid area for each direction. The 5 entrances and which platform each serves. Elevators and escalators |
| Wikipedia, "TMU station" | "Only station in Toronto where the northbound and southbound platforms are in separate fare-paid areas". The underpass is the third level, outside the paid areas |
| Transit Toronto (page dated 2017) | Platforms "just one level below the street"; "one of the shallowest underground stations" (bedrock near the surface) |
| OpenStreetMap, Overpass 2026-12-27 | Plan positions with level tags: platforms (level −1), the "TMU Station Southbound/Northbound Concourse" corridors (−1), the "TMU Station Tunnel" underpass (−2), PATH links, steps and escalators, entrances, elevators. Drawing: [img/tmu_station_osm.svg](img/tmu_station_osm.svg) |

No source gives a depth in metres, the platform length, or a station diagram.
The plan and level order come from OSM and the TTC; the depths below are mine
(see Uncertain).

## Real layout (plan, game coordinates)

```
            x: 49        68   95|107  127        153
   z −6622   .         +-----+ |  +-----+         .        north ends of both platforms
             .         | SB  | |  | NB  |         .
             .         | plat| T  | plat|         .
   z −6336 NW stairs ->o     | R  |     |  o<- The Tenor (176,−6361)
             | SB      |     | A  |     |  | NB
   z −6311 ==|=concourse=====|=C==|=====|==|=concourse===  Dundas St centre line
   z −6301   +--fare---->    | K  |  <---fare--+          concourse -> platform
   z −6282 Eaton L2 PATH o   | S  |     |  o  Sankofa stairs come down here (153,−6278)
   z −6275   <=========== underpass (level −2) ==========>  under the tracks
   z −6162             +-----+ |                          SB platform's south end (OSM)
```

- **Platforms (level −1):** the SB platform runs west of the tracks and the NB
  platform east of them. OSM puts both north ends at z −6622, the SB south end
  at −6162 (140 m), and the stop positions at z −6395. The station's centre is
  about −6392, while the game's is −6334.
- **Concourses (level −1, beside the platforms, not over them):**
  - SB concourse along x ≈ 49, from z −6282 to −6336. The NW corner stairs come
    down at its north end (50, −6336). PATH from the Eaton Centre's L2
    (38, −6258) joins at its south end. Its link to the platform (with the fare
    line) is at z −6301.
  - NB concourse along x ≈ 153, from z −6270 to −6333, then on to The Tenor
    (176, −6361). The Sankofa Square stairs reach it at (153, −6278). Its link
    to the platform is at z −6301.
- **Underpass (level −2, unpaid):** along z ≈ −6275 under the tracks, from
  x ≈ 8 to x ≈ 111.
  - Escalators and steps go up to the NB concourse at x 111–153.
  - Steps go up at the west end (8, −6292) to PATH level −1 at (−13, −6322),
    which continues to the Atrium on Bay.
  - A branch at level −2 reaches the Sankofa elevator (213, −6270).
- **Entrances (TTC):**

  | Entrance | Real position | Serves |
  |---|---|---|
  | NW corner sidewalk stairs | 23 m west of Yonge | SB platform level |
  | Atrium on Bay | 35 m north of Dundas | SB platform level |
  | Eaton Centre atrium | SW corner | SB platform and underpass; elevator |
  | Sankofa Square | stairs 21 m east of Yonge, elevator 27 m east | NB platform and underpass |
  | 10 Dundas East (The Tenor) | 30 m east of Yonge | NB platform; elevator |

## Game layout now (TMUStation.lua and Transit)

- Rail at y −36 for the whole line. Side platforms at y −31, 210 studs long,
  centred at z −6334.
- A shared ticket hall and entry mezzanine over the north end at y −17.
- Side halls with fare gates, lifts, and an unpaid underpass at y −49 at the
  north end.
- Every entrance comes down to y −17 and walks to the north hall. That makes
  the Eaton passage and the NW stairs meet within about 10 studs, and leaves the
  open voids seen on 2026-12-27.

## Proposed elevations

| Level | Real (TTC/OSM label) | Game now | Proposed (y, studs) |
|---|---|---|---|
| Street, sidewalk | Level 1 / OSM 0 | 0.75 | 0.75 (unchanged) |
| Station roof slab underside | — | — | −4 |
| **Platforms and both concourses** | Level 2 / OSM −1 | platforms −31, hall −17 | **−17** (about 5.4 m down). Rail at −22, platform 5 above the rail, as on the rest of the line |
| Eaton Centre L2 / PATH −1 | OSM −1 | −17 | −17 (unchanged: the passage to the Eaton Centre stays level) |
| **Underpass** | Level 3 / OSM −2 | −49 at the north end | **−33** floor, −24 ceiling, under the track bed |

The track rises from −36 to −22 between College and Dundas and falls back
between Dundas and Queen. That is over 1,240 to 1,650 studs, under 1.2 %,
using the existing `state.railAt` profile. Only Dundas becomes shallow; every
other station stays at −36.

## Routes after the change

| From | Route | Length (studs, roughly) |
|---|---|---|
| NW corner stairs (top at x 4) | Down east to (50, −6336), the SB concourse's north end. South along the concourse to the fare line at z −6301, then onto the SB platform | about 46 stairs + 35 |
| Eaton Centre L2 (38, −6258) | PATH north-east to the SB concourse's south end (49, −6282), then to the fare line at −6301 | about 45 |
| Sankofa Square stairs | Down from the square (182, −6246) north to (182, −6278), west to the NB concourse (153, −6278), north to the fare line at −6301, then the NB platform | about 32 stairs + 50 |
| SB to NB (no paid transfer) | Leave the SB paid area, go down to the underpass, east under the tracks, up to the NB concourse, re-enter | — |

This puts the NW stairs and the Eaton entrance about 80 studs apart along the
concourse, as in reality (currently 10).

## Build in chunks (each one tested before the next)

1. **S1: core rebuild.** This is the smallest step that keeps the station
   walkable.
   - Shallow track at Dundas. Station centre moved to the real stop position
     (z −6392). Platforms at real length (z −6622 to −6162).
   - Both concourses with fare lines at z −6301.
   - The NW stairwell lengthened to the real well (x 4 to 50), landing in the SB
     concourse.
   - The Eaton passage re-routed to the SB concourse's south end.
   - The Sankofa stairs re-pointed into the NB concourse.
   - The old ticket hall, mezzanine, side halls and the y −49 underpass removed.
     Removing those needs your approval; this chunk is that request.
   - Path checks from every entrance. Trains stop at the new centre.
2. **S2:** the underpass at level −2 with its stairs and escalators, plus the
   elevators (Eaton: SB and underpass; Sankofa: NB and underpass).
3. **S3:** the 10 Dundas East / Tenor entrance (NB), and the Atrium on Bay
   PATH link (SB, via the underpass's west steps).
4. **S4:** finishes matched to photos: tile colours, signs, lighting, fare-line
   furniture.

## S1 as built (2026-12-27)

| Part | Game position (x, z; y) | Notes |
|---|---|---|
| Track | −22 at Dundas, ramps to −36 | Ramp points: College's south end + 20 → Dundas north end − 10, Dundas south end + 10 → Queen's north end − 20 (monotone curve) |
| Platforms | SB x 55..73, NB x 127..145, z −6622..−6162; y −17 | Solid to the track bed, yellow tactile edge, ceiling at −4 with light rows at x 64 / 136 |
| SB concourse | x 40..54, z −6343..−6279.5; y −17, ceiling −2.5 | NW stairs in at its north end (west wall), Eaton passage in at its south end (west wall, z −6299..−6280) |
| NB concourse | x 146..160, same z | Sankofa passage in through its east wall (z −6299..−6280), to the lobby at x 166 |
| Fare lines | in each platform wall (x 54.5 / 145.5), z −6309.5..−6292.5 | 2 entry lanes and 1 exit lane each; signs over them on both sides; a ticket machine in each concourse |
| NW stairs | x 4 → 37, landing to 40, z −6340..−6335 | 20 steps; well open to x 39.5 (real 49.6) |
| Eaton passage | x −2.5..17.5 from the mall doors (z ≈ −6277) north to −6299, then east to x 40 | |

Removed: the shared ticket hall and entry mezzanine, the side halls and their
lifts (`TMUStation.lua` keeps only the lift builder, for S2), the y −49
underpass, and the searched-entrance spine passages.

## Uncertain (flagged)

- **Depths:** no figures are published. −17 / −33 follow "one level below the
  street" and "shallowest", and keep the passages to the Eaton Centre level.
- **Platform length:** OSM's SB polygon gives 140 m, but its NB polygon stops at
  z −6301. Real Line 1 platforms are about 152 m. Plan: both platforms
  −6622 to −6162.
- **Track spacing:** OSM's platform edges (95 / 107) are too close for two
  tracks, so they are not precise. The game keeps its line-wide track centres
  (x ±20.5) and platforms x 55–73 / 127–145. The concourses sit at the real
  x ≈ 49 / 153.
- **Trains:** 4 cars of 48 studs (about 200) against real 6-car trains (about
  450 studs). They will stop at the platform's centre. Matching real train
  length is a separate, line-wide question.
- **Fare lines:** placed at z −6301 from OSM's "to southbound/northbound
  platform" links. Gate count and layout come from photos in S4.
- **Station centre:** moving the stop from −6334 to −6392 shifts where trains
  stop and the Dundas map marker. Nothing in gameplay uses coordinates
  (`Catalog/Locations` uses ids).

## Performance

Before and after S1, in the same Studio run conditions (method in
[PERFORMANCE_AUDIT.md](PERFORMANCE_AUDIT.md)): Transit parts (15,074 on
2026-12-27), world total, build time, and FPS on the platform.
