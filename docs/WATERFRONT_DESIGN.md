# Waterfront design

Phase 2 of the Toronto restructuring: the mainland ends at the shore and Lake
Ontario begins there. Code: [`World/Waterfront.lua`](../src/server/World/Waterfront.lua)
(server build), [`client/LakeHorizon.client.lua`](../src/client/LakeHorizon.client.lua)
(the lake past the terrain), [`Services/WaterSafety.lua`](../src/server/Services/WaterSafety.lua)
(safety and recovery), numbers in [`Shared/Regions.lua`](../src/shared/Regions.lua)
and `Config.Water`.

**Status: implemented, not yet tested in Studio.** It only runs with
`Layout.LEGACY_SOUTH_ACTIVE = false`, the current setting ([World geography](WORLD_GEOGRAPHY.md) §5).

## Shoreline (provisional)

```
 Queens Quay (z −836, arterial, south sidewalk to −794)
 ───────────────────────────────────────────────  z −800  mainland slab edge
  promenade: pavers at sidewalk height (0.75),
  boardwalk strip, bollards every 40 studs
 ═══════════ granite coping (top 0.95) ══════════  z −770  dockwall face, down to below the deepest bed
  ▓ ladders (TrussParts) every 120 studs, from 8 studs below the water to the coping
 ~~~~~~~~~~~~~~ water surface y −3 ~~~~~~~~~~~~~~
  harbour: dockwall zone 30 studs deep for 60 studs out, then 27 (harbour), then 36 (lake)
```

* The mainland's slab still ends at z −800. Without the legacy south, the
  Waterfront district adds the promenade strip to z −770. That fixes Queens
  Quay's south sidewalk, which used to overhang the edge by 6 studs. No
  street, station or landmark moves.
* **Beaches** replace the dockwall at Sugar Beach (east of Jarvis) and HTO
  Park (between Spadina and Rees, squeezed by the map's x scale). Terrain sand
  steps down from 0.3 at z −800 to the water line 14 studs out, then to the
  bed 40 studs past the dockwall line.
* Past the mainland's west and east edges the shoreline carries on at z −770,
  with plain grass ground behind it (out of bounds, see Safety).
* The **real** dockwall is 100–250 m south of Queens Quay, with slips. That
  profile is ready to replace the straight line once approved: `Regions`
  holds the shoreline numbers, and `tools/geo` has the real profile.

## Lake Ontario

* **Terrain water** over `Regions.LAKE_TERRAIN` (x −1900..2400, z −770..1700)
  from the bed up to y −3, on a 4-stud lakebed of mud. Depth zones come from
  `Regions.DEPTH_ZONES`: every zone edge splits the rectangle, and each cell
  takes the last zone listed over it. Filled in chunks of at most 1,024 studs,
  with a breather every 50 ms. The log line is `[Waterfront] lake terrain: N
  fills in Ts`. Terrain looks (colour, transparency, reflectance, waves) are
  in `Config.Water`.
* **Horizon.** Each client lays up to four flat planes just under the water
  line, south of the dockwall out to 24,000 studs, leaving out a square around
  the player (85 % of the streaming radius) where the real terrain water is.
  They're local parts: nothing replicates, nothing animates, and they are
  moved only after the player has travelled 128 studs. The planes sit 0.25
  studs under the terrain surface, so where both exist there's no
  z-fighting, only a faint tint under the water.
* Old water: the glass tiles and the mud plate at y −63 are only built with
  the legacy south. There is no baseplate under the harbour.

## Safety and recovery

One server loop (`Config.Water.CheckEvery`, 0.5 s) over the players:

| Situation | What happens |
|---|---|
| Falls off the promenade, swims | Allowed. After 45 s in the water, one hint about the ladders |
| Swims past `Regions.SWIM_BOUNDS` | Warning, then after 8 s a return to the nearest recovery place |
| Walks onto the ground past the map edge | Same warning and return |
| Below the street with no water or underground space around, or below y −90 | Returned at once ("You fell out of the city") |
| In a car (later a boat) when returned | Unseated first. The vehicle stays where it is |
| Area around the recovery place not streamed in | `RequestStreamAroundAsync` before moving the player |
| Disconnects while swimming (later aboard) | Nothing to clean up. Positions aren't saved, so they arrive at the arrival place next time |
| Underground spaces (Line 1, Eaton Centre) | Untouched (the safe zones, as before) |

Recovery places are location ids, `Catalog/Locations.RECOVERY`:
`waterfront.queens_quay`, `waterfront.york_quay`, `ferry.jack_layton`,
`waterfront.sugar_beach`, `waterfront.hto_park`. Their anchors are made by
`World/Waterfront`. Nobody dies in the water any more. With the legacy south
on, the old rule ("You fell in the water") applies unchanged.

Boats leaving bounds (Phase 7) use the same idea: `Regions.SWIM_BOUNDS` is
the template for a boat bounds rectangle. The vessel is stopped and towed back
by the server, never teleported with passengers mid-trip.

## Performance

Expected cost: about 250 parts (dockwall pieces, coping, pavers, boardwalk,
bollards, ladders, 15 ground tiles), terrain water over about 10.6 million
square studs, and four client-only planes. Not measured yet. Measure as in
[World geography](WORLD_GEOGRAPHY.md), "Measuring", and record the results in
the [Performance audit](PERFORMANCE_AUDIT.md). Watch the terrain fill time
and server memory especially. If either is too high, shrink `LAKE_TERRAIN` to
the harbour and let the horizon planes cover the rest.

## Studio checks still to do

1. The `[Waterfront]` and `[World] Waterfront` log lines, and no warnings.
2. Walk Queens Quay's south sidewalk onto the promenade: no step or gap at z
   −800, the coping at the edge, bollards, the boardwalk.
3. Jump in at the dockwall. Swim, then climb out at a ladder. Wade in and out
   at Sugar Beach and HTO Park.
4. Swim south past z 600: a warning, then you're back at the nearest waterfront
   place after 8 s. Walk west past x −1150: the same.
5. From the promenade, from the CN Tower deck and from a tall building at
   Bloor: look for seams where the terrain water meets the horizon planes, and
   check the water colour matches.
6. The minimap and phone show "Toronto Harbour" or "Lake Ontario" while
   swimming, and "Underground · Line 1" doesn't appear in the water.
7. With two players, one swimming far out while the other stays at Union:
   check the recovery works and the shore streams in for the swimmer.
