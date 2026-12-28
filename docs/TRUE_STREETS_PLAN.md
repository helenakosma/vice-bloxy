# Streets, sidewalks and building faces at their real widths: plan

Status: **proposed** (2026-12-27). Asked for by the user: "make everything 1:1
like the real". Nothing here is built yet.
Frame `yonge-1to1-2026-12-26` (x east, z south, 3.2808 studs/m, Yonge at x 100).

## What is already 1:1, and what isn't

- **Scale and street positions are 1:1.** Every street centre line is at its real
  position in one projection, and Dundas's carriageway at Yonge comes out at 42
  studs against the real 42.3 ([TORONTO_BLOCKS.md](TORONTO_BLOCKS.md), "Kerb lines").
  A default avatar is about 5 studs (about 1.5 m) tall, so the map should not be
  scaled up.
- **Road and sidewalk widths are not.** Roads builds each street from its centre
  line and a generic kind (`Roads.KINDS`): Yonge is 56 wide with 12-stud walks
  for its whole length, Dundas 42 + 12, and so on. Real widths vary block by
  block and side by side. At Yonge & Dundas, Yonge's road is 14 studs too wide.
  The Eaton Centre's sidewalk is 12 where the real one is 35.
- **Building faces are mixed.** OSM footprints stand where they really are, but
  hand-built blocks (the Yonge & Dundas corners, the Eaton Centre's corner block)
  stand on the generic building lines.
  - The Eaton Centre's corner block is built to the plan's Level 2 outline (one
    storey under the street). OSM's footprint and the plan's street-level floor
    put the real corner about 25 studs back from Yonge and from Dundas
    (corner near x 40, z −6250, against the game's x 64.5, z −6279).
  - It isn't known yet whether the real upper floors overhang the corner plaza.

## Source: the City of Toronto's topographic mapping (open data)

OSM traces kerbs for only 14 carriageways downtown (checked 2026-12-27), so it
can't cover the map. The City publishes its own survey layers, mapped from
high-resolution aerial photography and refreshed 2026-11-23, under the Open
Government Licence – Toronto (attribution required):

| Dataset (open.toronto.ca) | What it gives | GeoPackage size |
|---|---|---|
| topographic-mapping-edge-of-road | the street system's paved area: its edges are the kerb lines | 110 MB |
| topographic-mapping-physical-area-of-sidewalks | sidewalk polygons | 84 MB |
| topographic-mapping-building-outlines | building outlines from the air (roof edges, so overhangs show) | 200 MB |
| topographic-mapping-poles | poles by type (traffic signal, street light, hydro) | 69 MB (later) |

These are whole-city files. The plan is to clip them to the map's bounds once
and keep only a small extract in `tools/geo/data`, with the attribution.

## Steps (each one checked in game before the next)

1. **Data.** Download, clip to the map, and project into the game frame. For
   every street segment, write a table with each side's real kerb and building
   line next to the game's. Nothing in the game changes in this step.
2. **Roads per side.** Teach Roads to take a measured kerb offset for each side
   of each segment (as data), falling back to the kind's width where nothing is
   measured. Pilot at Yonge & Dundas only:
   - K1: Dundas W's kerbs on their real lines. The north sidewalk becomes 14.
   - K2: Yonge's road at its real 42 between Edward and Dundas Square. This
     moves Yonge's kerbs and sidewalks there; buildings stay put until step 3.
3. **Building faces at Yonge & Dundas.**
   - K3: the Eaton Centre's corner block set back to the real line, keeping
     any real overhang. The corner store shrinks, and the floor below street
     level keeps its outline under the sidewalk.
   - Then the hand-built corner blocks on the other three corners go to their
     real faces.
4. **Out from Yonge & Dundas, a block at a time** along Yonge (to Queen, then to
   College) and Dundas (to Bay and Victoria), then the rest of downtown. Each
   block is one chunk. Station entrances, street furniture and lot claims follow
   the new kerbs.
5. **Traffic signal poles and street lights** placed from the poles layer.

## Things that move (to explain before each chunk)

- Yonge's kerbs move in 7 studs on each side wherever Yonge narrows to its real
  width. Street furniture, the station entrances' aprons and parked cars along
  it move with them.
- Hand-built buildings move to their real faces. OSM-footprint buildings don't
  move.
- Part counts: kerb pieces that follow real widths may split into more slab
  parts. They are measured before and after each chunk
  ([PERFORMANCE_AUDIT.md](PERFORMANCE_AUDIT.md)).

## Uncertain

- Whether the Eaton Centre's corner has an upper-floor overhang. The City's
  outlines are taken from the air and OSM's footprint at ground level, so
  comparing the two will show it.
- How Roads joins segments whose widths differ (tapers at block ends). This is
  worked out in the K1/K2 pilot.
