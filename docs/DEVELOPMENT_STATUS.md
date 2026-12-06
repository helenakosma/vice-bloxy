# Development status

**Status labels:**

| Label | Meaning |
|---|---|
| Implemented | code exists |
| Tested | exercised in a Studio playtest |
| Verified | tested, and the result checked against expectations |
| Partial | some of it works |
| Placeholder | stand-in |
| Planned | not started |
| Blocked | waiting on something |

Updated 2026-12-06. See [Performance audit](PERFORMANCE_AUDIT.md) for
measurements, [Current state](CURRENT_STATE.md) for the code map, and
[Society design](SOCIETY_DESIGN.md) for decisions.

## Foundations

| System | Status | Notes |
|---|---|---|
| Toronto only (Miami / Vice Beach off) | Implemented, tested | `Layout.VICE_BEACH_ACTIVE = false`; the code is kept inactive |
| Mainland Finch → Union → Harbourfront (legacy south off) | Implemented, **not yet tested** | `Layout.LEGACY_SOUTH_ACTIVE = false`: the Manhattan-style Downtown, Industrial, Suburbs, the Harbor Freeway, ramps and frontage road aren't generated (source kept). The expressway ends at Front St. District seeds are fixed per district, so Toronto generates as before. Spawn falls back to Yonge & Dundas. See [World geography](WORLD_GEOGRAPHY.md) |
| Line 1 ends at Union (Harbour, Central, Portlands removed) | Implemented, **not yet tested** | `Transit.lua` and `StationKit.lua` (approved by the user 2026-12-06, despite the Codex note below). Union is the southern terminal; southbound trains cross to the east track in a 75-stud crossover between King and Union (Finch's is 160). Destination signs, boards and announcements use the terminus name. Location ids `station.harbour`, `station.central` and `station.portlands` already resolve to Union (`Catalog/Locations.ALIASES`). No saved data holds station ids. Setting `LEGACY_SOUTH_ACTIVE = true` rebuilds the old extension |
| Region registry | Implemented, not yet tested | `Shared/Regions.lua`; [Region boundaries](REGION_BOUNDARIES.md). Phone and minimap name the harbour, lake and Harbourfront from it |
| Waterfront: promenade, dockwall, beaches, Lake Ontario terrain water, depth zones, horizon | Implemented, **not yet tested** | `World/Waterfront.lua`, `client/LakeHorizon.client.lua`. The shoreline is a provisional straight line at z −770; [Waterfront design](WATERFRONT_DESIGN.md) |
| Water safety and recovery (swimming allowed, soft bounds, return to the nearest waterfront place) | Implemented, **not yet tested** | `Services/WaterSafety.lua` replaces the "fell in the water" kill loop in `Main.server.lua`. With the legacy south on, the old rule applies |
| Real buildings, Financial District pilot (Front–Queen, University–Yonge) | Implemented, **not yet tested** | `World/RealBlocks` builds 142 buildings from OpenStreetMap, fitted to the in-game blocks by `tools/geo/toronto_blocks.py`. Signature towers get their own treatments. Open lots are plazas. Part count estimated at about 2,600, not measured. See [Toronto blocks](TORONTO_BLOCKS.md) |
| Toronto Islands, Billy Bishop footprint | Planned (**waiting on you**) | Needs the projection decision ([World geography](WORLD_GEOGRAPHY.md) §4) |
| Island ferries, ferry captain job, water taxis, private boats | Planned | Phases 4–7, after the islands |
| Player profiles (DataStore, session locks, versioned, template reconcile) | Implemented | Pre-existing. A failed load isn't replaced by defaults. Concurrent-session behaviour is not yet tested with two servers |
| Economy (server-authoritative pay and charge, transaction ids, ledger) | Implemented, tested | Pre-existing. Shopping and opportunities use transaction ids |
| Phone router (request envelope, rate limit) | Implemented | Pre-existing |
| Location registry (ids → places; tagged anchors win) | Implemented, tested | Arrival at Yonge & Dundas verified. New: `eaton.foodhall`, `eaton.eatery`, `eaton.cafe` anchors from the mall builder |
| Arrival and loading gate | Implemented, verified | Characters load only once the spawn is at Yonge & Dundas; loading screen |
| Time | Partial | Day/night cycle exists (1 city hour = 1 real minute). The three-clock model (environmental, scheduling, economic) is planned |

## Gameplay

| System | Status | Notes |
|---|---|---|
| Jobs: café, retail, courier | Implemented | Pre-existing: listings, applications, interviews, shifts, deliveries |
| Shopping (Eaton Centre stores) | Implemented, verified | Pick up, basket, pay at the till, inventory (a latte bought for $5 and used by a favour). Food and drink are kept as consumables. Café counters now sell their whole menu |
| Opportunities framework (favours, social, pet) | Implemented, **verified** (Studio, single player) | `Services/Opportunities.lua`, catalog, phone app "Activities", world marker. All three starters completed end to end, rewards paid once, and progress saved across a restart. Invalid requests are rejected (wrong type, unknown or over-long id, cooldown, nothing to drop) |
| Dog companion | Placeholder | Drawn on the walker's client only; a shared pet comes with the pets system |
| Personal needs | Implemented, **not yet tested** | `Services/Needs.lua`, values in `Shared/Needs.lua`. Six needs, 0-100, change only while you're online (time away is skipped). One loop every 10 s for the whole server. Restored by eating and drinking from your inventory (phone app "Wellbeing"), resting still at the food courts or Sankofa Square, freshening up at the mall washroom signs (placeholder until home showers), company of other players, and activities and shopping. Low needs: one reminder each, a HUD line, and walking a little slower when exhausted. Nothing costs money or progress |
| Starter accommodation | Planned | Needs an interior that doesn't touch Codex's work |
| Character creator, starting circumstances | Planned | |
| Financial recovery | Planned | |
| Minor crime example | Planned | |
| TTC integration with activities | Partial | Transit exists (Codex). Dog-walk waypoints use station locations |

## Temporary values (all unbalanced)

These are in `src/shared/Economy.lua` and labelled TEMPORARY TEST VALUES:
`Shopping.Prices`, `Opportunities.Money` (favour $25, dog walk $30), plus
the pre-existing wage and rent values. All of `src/shared/Needs.lua` (rates,
what food restores, rest and company gains) is temporary too.

## Known issues

- In Studio, F is also Studio's "focus on selection" shortcut while something
  is selected in Explorer, so it can swallow the till's Pay key during
  testing. Clicking the prompt works. This doesn't affect the real client.
- The dog companion is only visible to the player walking it.

## Waiting on you

- The balancing values above.
- Toronto restructuring ([World geography](WORLD_GEOGRAPHY.md) §4–5): the
  island projection (Option A recommended); whether to follow the real
  dockwall profile (quays south of Queens Quay); keeping the short Union
  crossover or an alternative.
- Studio measurements before and after (`LEGACY_SOUTH_ACTIVE` true, then
  false), as in World geography, "Measuring".

## Codex coordination

Don't edit `Transit.lua`, `Transit.client.lua`, `TMUStation.lua` or
`EatonCentre/Exterior.lua`. Exception approved 2026-12-06: `Transit.lua`
(Line 1 ends at Union, behind `Layout.LEGACY_SOUTH_ACTIVE`). Gameplay places use location ids. The mall
builder makes the anchors for `eaton.*` places.
