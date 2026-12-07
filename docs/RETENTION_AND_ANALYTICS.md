# Retention and analytics

Part of the [Game Design Document](GAME_DESIGN_DOCUMENT.md). How the design is tested with real players, what's measured, how the economy is simulated, and how performance is measured. **Nothing here is built yet** except the performance method in [Performance audit](PERFORMANCE_AUDIT.md).

## 1. Playtesting: what to watch

Observe real players (sessions with notes, not only numbers) for:

- **Onboarding:** time to a first meaningful accomplishment (target 10 to 15 minutes), where they hesitate, whether they find the phone.
- **First job:** do they apply, get hired, finish a shift, come back for a second?
- **Attachment:** do they name their character thoughtfully, decorate, return to their home?
- **Social play:** do they join others, accept invitations?
- **Non-work activity:** a session without working: is it fun?
- **Ambitions and return:** do they say what they want next, and come back for it?

## 2. Analytics (privacy-conscious)

Aggregated, no personal data, no chat content, Roblox's rules. Counted per day per server and stored as one summary record per day.

| Measure | Events needed |
|---|---|
| First activity, time to it | character created; first opportunity, shift or purchase |
| Abandonment | where the first session ends (creation screen, intro step n, …) |
| Session length; D1, D7, D30 return | join and leave per account (counts only) |
| Recreation repeats | activity started and finished |
| Career abandonment | job quit within n shifts |
| Opportunities | offered, accepted, completed, dropped, by kind |
| Social play | time near other players, invitations accepted |
| Business survival | businesses opened, closed, by age |
| Currency flows | created and destroyed per transaction kind ([Economy design](ECONOMY_DESIGN.md) §3) |
| Wealth distribution | median and percentiles of active characters' balances, Gini coefficient |

Roblox's own analytics (retention, sessions, funnels via `AnalyticsService`) cover several of these without custom storage; use them first.

## 3. Economy simulation

Before balancing, simulate player types offline (a script over the shared config, runnable like `tools/tests`): new, casual, active, employee, entrepreneur, wealthy, inactive, and alt abuse (several characters, deletes and recreates). Outputs: days to a comfortable life per career, money supply over time, the share held by the top 1%. Numbers in `Shared/Economy.lua` stay labelled temporary until this and playtests agree.

## 4. Performance

Method: [Performance audit](PERFORMANCE_AUDIT.md). Measure FPS, frame time, server heartbeat and physics, memory, network, instance counts, NPC load and streaming before and after any large change. Report measurements separately from estimates. With no Studio run, give manual test steps instead of claims.

## 5. Returning players

Useful catch-up information (what changed in the city, what's waiting: offers, a business summary), no punitive streaks, no penalty for absence. Needs and costs are paused offline (already true).
