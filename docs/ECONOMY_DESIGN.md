# Economy design

Part of the [Game Design Document](GAME_DESIGN_DOCUMENT.md). **No value in this document or in `src/shared/Economy.lua` is final.** All are temporary test values until simulated and playtested.

## 1. Principles

- Balanced realism: necessities accessible, luxury earned.
- Working hypothesis (to test): several days of casual play to an independent, comfortable life (own place beyond the starter home, steady job, some savings).
- Every major career can reach a comfortable life; no single optimal profession.
- Recovery from hardship without poverty traps.
- Never real-money cash-out, never gambling or paid random rewards.
- Track every source and sink. Distinguish real sinks (money leaves the economy) from transfers between players.

## 2. Transactions (exists)

`Services/Economy` is the only code that changes a character's money. Each change is a transaction `{ id, t, a, k, m, b }`; an id applies once (the last 60 are remembered), balances never go negative, and the last 100 are kept for the Bank app. Characters each have their own balance and ledger; nothing moves between them.

**Ids by source** (stable, derived from the game event, so retries are harmless):

| Kind | Source | Id |
|---|---|---|
| `starter` | starting money for a new character | `starter:<charId>` |
| `salary` | shift pay | the shift id |
| `salary` | café tips | the order id |
| `delivery` | courier deliveries | the delivery id |
| `opportunity` | favours, pet walks, intros | `opp:<id>:<n>` |
| `shopping` | Eaton Centre stores (Services/Shopping) | the basket id |
| `shopping` | legacy district stores (World/Stores) | **none** (a fresh GUID: not idempotent; legacy districts aren't built) |
| `transit` | transit card purchase and top-ups (Fares) | **none** (a fresh GUID per prompt trigger; see issues) |

## 3. Sources and sinks (2026-12-06)

| Sources (money in) | Sinks (money out) |
|---|---|
| Starter money (once per character) | Shopping: clothing, accessories, food and drink (consumed) |
| Shift pay: café, retail (wage × hours × performance) | Transit card and top-ups (fares come off the card balance) |
| Tips | – rent: none yet (starter homes are free) |
| Deliveries (distance-based) | Furniture ($40–$320 a piece, temporary values; no selling back) |
| | – education, housing upgrades, vehicles, businesses: planned |
| Opportunity rewards (favour $25, pet walk $30, intro $40) | |

**Imbalance to expect:** there are more sources than sinks today, so money will pile up. Planned sinks people want (not chores): home upgrades and furniture, wardrobe, education, vehicles and boats, recreation fees, business costs. Transfers between players (payroll, contracts, rent to player landlords) are not sinks and will be tracked separately.

## 4. Monitoring (planned)

A server-side economy log (aggregated, not per transaction) on the central scheduler: money created and destroyed per kind per hour, balance distribution (median, 90th and 99th percentile, Gini coefficient) of active characters, and inflation of a basket of everyday prices. Stored in one DataStore key per day, not per player. See [Retention and analytics](RETENTION_AND_ANALYTICS.md).

## 5. Shared economy and cross-server safety

- Per-character money lives in the character's record under the account's session lock: no cross-server races.
- Anything shared across servers (business ownership, limited job openings, later markets) uses a game-wide record with `UpdateAsync` and a version check ([Society architecture](SOCIETY_ARCHITECTURE.md) §3.4).
- Two-party payments (player to player) use a transfer with a pending credit in the payee's mailbox key, applied once by id on the payee's server. No multi-record atomic transactions are assumed; each step is idempotent and reconcilable.
- Global markets are evaluated only after a shared (server-local) economy is stable.

## 6. Recovery from hardship

| Safety net | State |
|---|---|
| Rent-free starter home, never lost | exists (2026-12-06) |
| Entry-level jobs always open (no experience needed) | exists (café, retail, courier) |
| Favours and pet walks pay without a job | exists |
| Needs never cost money or progress; free rest and washrooms | exists |
| Emergency tasks, temporary assistance | planned |
| Debt restructuring | planned with credit |

## 7. Later (each needs approval as a major economy change)

Savings accounts, loans, credit, mortgages, insurance, business financing, fictional investments, peer-to-peer payments. Only after the basics are stable and simulated.

## 8. Known issues

- `Fares` charges card purchases and top-ups without a stable transaction id. Each is one ProximityPrompt trigger (not a retried request), so a double charge is unlikely, but it's the one money path not keyed to its event. Fix later with an id per purchase (`src/server/Fares.lua`, transit-adjacent: coordinate with Codex).
- `World/Stores.lua` (legacy districts, not built) charges without an id.
- No rent or recurring costs yet, so the hypothesis in §1 can't be tested.
