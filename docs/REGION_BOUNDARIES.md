# Region boundaries

The region registry is [`src/shared/Regions.lua`](../src/shared/Regions.lua),
shared by the server and clients. It names each part of the world, says
whether it is built, and holds the water and shoreline numbers. It describes
the map. What gets generated is switched in
[`World/Layout.lua`](../src/server/World/Layout.lua), and the registry records
the result. Gameplay still refers to places by location id
([`Catalog/Locations`](../src/shared/Catalog/Locations.lua)), never by
region bounds or coordinates.

Studs: x east, north is −Z.

| Region id | Name | Kind | Status | Bounds (x, z) | Notes |
|---|---|---|---|---|---|
| `harbourfront` | Harbourfront | land | active | −1150..1150, −900..−770 | Queens Quay and the promenade. Listed before `mainland`, so it wins lookups |
| `mainland` | Toronto | land | active | −1150..1150, −9520..−800 | Must equal `TorontoLayout.BOUNDS`. `World/init` warns at startup if not |
| `island.hanlans` | Hanlan's Point | land | reserved | not set | Bounds come with the approved projection ([World geography](WORLD_GEOGRAPHY.md) §4) |
| `island.centre` | Centre Island | land | reserved | not set | |
| `island.wards` | Ward's Island | land | reserved | not set | |
| `airport.billy_bishop` | Billy Bishop Airport | land | reserved | not set | Footprint only. Aviation is a separate plan (Phase 10) |
| `toronto_harbour` | Toronto Harbour | water | active | −1500..1600, −770..300 | Provisional |
| `lake_ontario` | Lake Ontario | water | active | ±24000, −770..24000 | Terrain up to `LAKE_TERRAIN`, then the client's horizon planes |
| `legacy.downtown` | Downtown (legacy) | land | inactive | −700..594, −730..700 | Source kept, not generated |
| `legacy.industrial` | Port Lands (legacy) | land | inactive | −700..594, 700..1200 | Had Line 1's Portlands terminal |
| `legacy.suburbs` | Suburbs (legacy) | land | inactive | −1800..−700, −730..1200 | |
| `legacy.vice_beach` | Vice Beach (legacy) | land | inactive | 1100..2300, −300..1300 | Miami-inspired |

Other boundaries in the registry:

| Constant | Value | Meaning |
|---|---|---|
| `SHORE_Z` | −800 | The mainland land slab's south edge |
| `PROMENADE_Z` | −770 | The dockwall face: the shoreline all along the map. Provisional (straight) |
| `WATER_Y` | −3 | Lake surface |
| `LAKE_TERRAIN` | x −1900..2400, z −770..1700 | Filled with terrain water and a lakebed |
| `SWIM_BOUNDS` | x −1500..1600, z −800..600 | Soft boundary for swimmers. Grow it as the islands open |
| `DEPTH_ZONES` | lake 36, harbour 27, dockwall 30 studs | Gameplay depths, later zones win |
| `BEACHES` | Sugar Beach x 476..566, HTO Park x −700..−630 | Sand slopes instead of dockwall |

**Outside every region:** the plain ground past the mainland's west, east and
north edges (out to the occupancy grid, x −1900..2400, z −9800). It's there so
the city doesn't end at a cliff. `Services/WaterSafety` warns anyone who walks
onto it, then brings them back after `Config.Water.OutOfBoundsGrace` seconds.

**Changing a boundary:** edit `Regions.lua`, and keep `TorontoLayout`,
`World/Waterfront` and the drawings in [`docs/geo`](geo) in step. A change to
the mainland's own bounds, scale or coordinates needs approval first
(`AGENTS.md`).
