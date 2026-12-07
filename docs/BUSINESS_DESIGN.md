# Business design

Part of the [Game Design Document](GAME_DESIGN_DOCUMENT.md). Nothing in this document is built yet (Phase 6 for the first business slice, Phase 7 for the marketplace). It records the binding rules and the plan.

## 1. Player businesses

**Built from structured tools, never user scripts.** A business has an identity (name filtered by Roblox, original branding from approved assets), premises (a commercial unit with a stable id), an interior (fit-out from catalog pieces), products and services that can be combined (bookstore + café + chess nights), prices, staff, advertising (in-world ad slots already rotate: `Shared/Ads`), opening hours on the scheduling clock, and expansion.

**Scales:** self-employed (one person, no premises: a photographer, a courier) → small business (one unit, a few staff) → large company (several units). Complexity is optional at every scale.

### Performance is explainable

Daily (in-game) results come from a stated formula over configurable inputs: location (footfall of the unit's area), quality, price against the reference price, staff and capacity, customer satisfaction, marketing, reputation, season and city events, and competition nearby. The owner's app shows the breakdown ("footfall high, price 20% over reference: −12% customers"). No opaque randomness. Small, bounded noise only, shown as such.

### NPC demand

Aggregate and bounded: each business gets a number of NPC customers per in-game hour from the formula, never hundreds of physical NPCs. Physical customers appear only near a player who is serving them (as the café queue does now). No guaranteed passive profit: costs (rent, stock, wages) run too.

### Offline operation

Limited and explained: while the owner is offline, the business runs on NPC staff for at most a capped number of in-game days, with profits and losses both capped, and a summary waiting on return. Never a money printer, never a ruin.

### Employees

Listings in the Jobs app, hiring (applications and interviews as now, decided by the owner or by rules they set), shifts, pay, promotions, managers. Pay goes through central transactions (the two-party transfer, [Economy design](ECONOMY_DESIGN.md) §5). Completed work is always paid: wages for a finished shift are escrowed from the business balance when the shift starts. Fake employment used to move money between friends or alts is limited: pay is capped by the server-observed work done (as shift pay is now), an account can't employ its own characters, and unusual pay patterns are logged.

### Failure path (fair, never sudden)

Warnings → adjustments (the app suggests what to change) → restructuring → financing → temporary closure → bankruptcy → liquidation. The character keeps their experience and qualifications, and the starter home is never at risk.

### Competition

Healthy only: no manipulating prices of essentials, no harassment, no monopoly over essentials. NPC alternatives (an NPC café, an NPC grocer, NPC transit) keep essentials available whatever players do.

### Supply chains (later)

Simple suppliers with NPC continuity, so a player supplier going offline never stops a business.

## 2. The first business slice (Phase 6, plan)

A café, because the café career exists (Grind Coffee) and its work loop can be reused by the owner's staff. Unit: one of the Eaton Centre's food units or a street unit with a location id. Owner tools: name and colours, menu (from the café menu catalog) and prices, hours, hire NPC or player staff. Results: the formula above, daily summary. Ownership is game-wide (one owner per unit, `Business/<unitId>` record with `UpdateAsync` and a version), decided 2026-11-25.

## 3. Service marketplace (Phase 7, plan)

A reusable marketplace for player services: design, photography, fashion, branding, transport, pet care, delivery, teaching, events and commissions.

**Protected contracts:**

| Part | Rule |
|---|---|
| Requirements | stated up front, structured where possible (a photo of place X, an outfit with items Y) |
| Pay | agreed price, **escrowed** from the client when the contract starts (two-party transfer) |
| Completion | objective validation where possible (the server checks the photo was taken at the place, the delivery arrived); otherwise client approval |
| Creative work | bounded approval window and a fixed number of revisions; after the window, auto-approve |
| Cancellation | before work starts, full refund; after, partial by stage |
| Disputes | safeguards, not accusations or ratings alone: evidence the server recorded decides; ratings are one input among several |
| Alt abuse | no contracts between characters of the same account; capped volume between the same two accounts |
