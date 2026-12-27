# Performance audit

Measurements taken in Roblox Studio playtests, single player, on the
developer's machine. In Studio the server and client run in one process, so
memory and some frame-time numbers include both. Nothing here is from a live
server or a phone. **Nothing has been measured with more than one player yet.**

## How to measure (repeatable)

In a Studio playtest, run these in the command bar:

- **Client view, object counts:** count `BasePart`, `Light` (and how many are
  `Enabled`), `Texture`, `SurfaceGui` and `Humanoid` under `workspace`.
- **Client view, engine stats:** read `Stats.RenderCPUFrameTime`,
  `RenderGPUFrameTime`, `HeartbeatTimeMs`, `PhysicsStepTimeMs`, `InstanceCount`,
  `PrimitivesCount` and `MovingPrimitivesCount`. Average `RenderStepped` dt over
  3 s for FPS.
- **Walk test (hitches while content streams):** teleport the character along
  the Level 3 galleria (`u` 600→1100, 25 studs every 0.5 s, X = 57−150), and
  record average FPS, the worst frame and the count of frames over 33 ms. This
  is about three times walking speed, so it's a deliberately harsh test.
- **Server view:** count unanchored `BasePart`s by top-level folder and model,
  and read `Stats.HeartbeatTimeMs` and `PhysicsStepTimeMs`.
- **World build log:** the `[World] <district>: N parts (budget B) in Ts` lines
  in Output.
- **Developer Console (F9):** Memory and Scripts views.

## Results so far

### World build (server)

| | Before (2026-11-25) | After lazy store interiors |
|---|---:|---:|
| Toronto district parts | 608,933 (budget 90,000) | 100,833–104,647 |
| Toronto build time | 61.0 s | 7.1–7.2 s |
| Whole world parts | 696,088 | 187,988–191,802 |
| Eaton Centre parts | 545,645 | (mostly on demand) |

Before, the Eaton Centre's interiors were about 490,000 parts, nearly all store
contents: detailed garments about 245,000, fixtures and stock about 174,000,
shells about 29,000, fronts about 10,000 and mannequins about 10,000. Store
contents are now built on demand near players (`EatonCentre/Lazy.lua`). 215
stores load this way.

### Client, Urban Eatery (same spot, before → after client LOD)

| | Before | After |
|---|---:|---:|
| Lights switched on | ~1,730 (all) | 89 of 1,217 streamed |
| SurfaceGuis with unlimited draw distance | ~2,300 | 78 (big billboards) |
| NPC humanoids | 52 | 26 |

### Client, standing in the Level 3 galleria

60 FPS. Render CPU 11.5 ms, render GPU 4.3 ms, heartbeat 0.58 ms. **Physics
8.9 ms**, with 4,236 moving primitives. 308,000 instances and 207,000 primitives.

### Server, same session

Heartbeat 0.38 ms, physics 3.5 ms. 2,352 unanchored parts: drivable cars
1,484, taxis 330, shopper NPCs 354, cashier NPCs 165.

### Walk test (the lag you feel)

| | avg FPS | worst frame | frames > 33 ms |
|---|---:|---:|---:|
| Before | 7 | 1,391 ms | 50 of 95 |
| After building stores in small steps and sleeping parked cars | 33 | 306 ms | 38 of 383 |

After that change, client physics was still 7.7 ms, with 6,869 moving
primitives.

### Memory (Developer Console, Studio, server and client together)

About 4.0–4.6 GB while in the mall. CoreMemory rose about 340 MB as nearby
stores loaded, then levelled off. No leak was seen while standing still.

## Changes made (none removes visible detail)

| Change | File |
|---|---|
| Store contents built on demand near players, nearest first, one at a time | `EatonCentre/Lazy.lua`, `Interiors.lua` |
| Stores built straight into the world, pausing every 100 parts | `World/Util.lua` (`maybeYield`), `Lazy.lua` |
| Lights off when the camera is far beyond their reach; small signs stop drawing past 160 studs | `client/RenderLOD.client.lua` |
| Garment sway only in front of the camera, 15 Hz, at most 60 at a time | `client/ShopMotion.client.lua` |
| Parked drivable cars sleep (anchored) until entered | `server/Cars.lua` |
| Shopper and cashier NPCs spawn closer (85 studs) and skip unused humanoid states | `Services/ShopNPCs.lua` |
| Wall textures on the visible face only | `EatonCentre/Stores.lua` |

### Client physics, explained (2026-12-01)

| Where | Unanchored parts | Moving primitives | Physics |
|---|---:|---:|---:|
| Yonge & Dundas, street | 199 (NPC limbs) | 631 | 2.4 ms |
| Inside the mall | 355 | 6,313 | 8.3 ms |

The moving parts are *anchored* parts being re-positioned by client scripts.
Of 3,228 parts that moved in 0.25 s inside the mall, **2,914 are client
transit vehicles** (`City/Transit/Vehicles`, animated by `Transit.client.lua`,
Codex's file). The rest are swaying garments (183) and turning podiums (116),
now moved with one `BulkMoveTo` per frame. The podiums also only turn near and
in front of the camera.

After the change (re-measured 2026-12-01, inside Sorrel Studio, garments and
podiums confirmed moving): 2,925 anchored parts moved in 0.25 s, of which
**2,580 are transit vehicles** and 345 are mall garments and podiums. Client
physics was 7.9 ms (average of 20 samples) with up to 5,406 moving primitives;
render CPU 8.3 ms. So our side is now about 12% of the moved parts, and the
physics time is mostly the transit vehicles.

With streaming, a garment model can arrive before its parts. The part lists
used for `BulkMoveTo` are therefore re-checked twice a second for the nearby
models and rebuilt when parts have arrived (garment pieces stayed within 0.3
studs of their rest place while swinging).

Parked cars **are** asleep: none show up as unanchored any more. A fix for the
transit vehicles is written up for Codex in the shared session notes.

## Open findings (next)

1. **Transit vehicles: about 2,900 parts moved part by part every frame**
   (Codex's `Transit.client.lua`). Suggested: `BulkMoveTo`, a lower update
   rate when far or out of view, and decorative parts non-colliding.
2. **Remaining hitches (about 10% of frames) while moving fast.** These are
   likely store loading and streaming. Measure at normal walking speed before
   changing anything.
3. **Render CPU 11.5 ms in the galleria.** Investigate draw calls from glass
   and transparency (vault panes, balustrades, shop windows) and part count
   per view.
4. **The Toronto build is still over its 90,000 budget** (about 101,000–105,000).
   Measured 2026-12-15: 104,481 with no real buildings, 106,953 with the
   Financial District and St Lawrence (about 2,470 more).
   Measured 2026-12-25 after the true-scale UofT stretch ([UofT campus](UOFT_CAMPUS.md)):
   Toronto 106,863 → 205,129 parts, build 8.1 → 13.7 s; whole world 141,618 → 242,937
   parts, 11.5 → 18.5 s. Client frame rate and memory not yet re-measured.
   Measured 2026-12-25 after the downtown true-scale frame and TMU at true scale
   ([TMU campus](TMU_CAMPUS.md)), one Studio Play run: Toronto 205,129 → 344,211 parts,
   build 13.7 → 22.8 s; whole world 242,937 → 386,165 parts, 18.5 → 29.1 s. TMU campus 5,407,
   UofT 7,774, RealBlocks 557 buildings / 16,286 parts. Most of the growth is ordinary city
   fill in the new land (Front to Queen, east of Yonge). The client is slow to respond in
   Studio; frame rate and memory not measured. Highways are over
   theirs too (8,526 of 6,000). See [Toronto blocks](TORONTO_BLOCKS.md).
   Measured 2026-12-25 after the strict 1:1 rebuild, lake to Bloor in one projection
   ([True scale](TRUE_SCALE.md)), one Studio Play run (true3.rbxl): Toronto 344,211 →
   543,483 parts, build 22.8 → 37.9 s; whole world 386,165 → 563,417 parts, 29.1 → 45.9 s.
   RealBlocks 872 buildings / 23,023 parts (was 557 / 16,286), UofT 8,086, TMU 5,209,
   Eaton Centre 40,665, Transit 14,934, Highways 0 (the 401 and expressway are off with
   the north of Bloor). The growth is generic city: 22,259 frontage buildings and 50,537
   fillers over the whole 11,600 × 11,200 stud map (Bathurst to Parliament). Client frame
   rate and memory not measured. Next lever: real OSM buildings in more areas instead of
   random fill, and lighter fill far from Yonge.
   Measured 2026-12-26 after real buildings along Yonge (Queens Quay to Bloor) and true
   heights everywhere, one Studio Play run (true5.rbxl): Toronto 543,483 → 541,444 parts,
   build 37.9 → 53.4 s; whole world 563,417 → 561,378 parts, 45.9 → 59.8 s. RealBlocks
   872 → 2,369 buildings, 23,023 → 54,727 parts; generic frontage 22,259 → 20,579, fillers
   50,537 → 46,624. The first run (true4) hit the script timeout in `RealBlocks.pave`
   (blocks holding part of the Eaton Centre or TMU made thousands of one-cell rects, each
   grid test scanned them all); fixed with a keyed cell test and a timed yield. Part of the
   extra 14 s is those yields (one frame per 0.1 s of work); not split out. Frame rate and
   memory not measured.
   Measured 2026-12-26 after the Yonge re-fit of the projection (fly4.rbxl, one Studio Play
   run, screen on): Toronto 535,235 parts, 35.2 s; whole world 555,154 parts, 40.2 s;
   RealBlocks 2,277 buildings / 53,764 parts. The same build took 208.9 s in a run while
   the screen was locked, and 58.2–59.8 s in the earlier runs: Studio's build time varies a
   lot with the machine's state, so single runs only show the order of magnitude.
   Restyle of the real buildings, 2026-12-26 (fly5 before / fly6 after, one Studio Play run
   each, screen on): RealBlocks 53,764 → 90,454 parts (punched windows and cornices on open
   sides, one building per real lot); TMU campus 5,255 → 14,493; UofT 8,118 → 24,231;
   Toronto 535,235 → 597,479 parts, 34.9 → 39.1 s; whole world 555,154 → 617,486 parts
   (+11 %), 40.8 → 43.8 s. Frame rate and memory not measured. The windows are one part each
   (up to 36 a face); the cheaper route is a facade texture with the windows drawn in, which
   needs new images imported in Studio.
5. **Multiplayer:** nothing measured with more than one player. Next, a
   Studio "Server & Clients" test with 2–4 clients.
6. **Mobile and console:** not measured. Use Studio's device emulator for a
   first look; real devices are needed for real numbers.

Queen and Dundas unpinned (2026-12-27, one Studio Play run each, same machine): Toronto 597,479 → 596,582 parts (39.1 s → 37.6 s); RealBlocks 90,454 → 90,933 parts (659 → 656 buildings); TMU 14,493 → 14,485; UofT unchanged at 24,231; total 617,486 → 616,584 parts in 43.8 s → 42.5 s. One run each, so the time difference is within run-to-run noise.

Yonge & Dundas north corners from Street View (2026-12-27, one Studio Play run): `[YongeDundas]` logs the north-west corner at 248 parts and the north-east (10 Dundas East, its masses included) at 521. Toronto 599,010 parts in 32.3 s; total 619,012 in 35.6 s. The corners now use their own random streams, which changes the district's random fillers (20,605 buildings, 45,738 fillers, against 20,629 and 45,197 before), so the totals can't be compared with the previous run part for part.

Dundas entrances, Sankofa canopy, Eaton corner and Dundas Tower (2026-12-27, one Studio Play run, fly10): `[YongeDundas]` north-west 300 parts (was 248: the vestibule, door and split core), north-east 566 (was 521). Toronto 600,582 parts (was 599,010, +1,572, which includes the square's canopy and planters and the new Eaton corner work but not Transit). Transit 15,042 parts. Total 620,666 (was 619,012, +1,654). Startup 54.2 s for Toronto and 60.2 s in all, against 32.3 s and 35.6 s last run; this run had a second Studio open with the user's place and loaded right after a fresh Studio start, so the time isn't a like-for-like comparison: re-measure on a quiet machine before drawing anything from it.
