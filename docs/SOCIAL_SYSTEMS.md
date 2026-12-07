# Social systems

Part of the [Game Design Document](GAME_DESIGN_DOCUMENT.md). Friends, NPCs, reputation, events, organizations, the phone feed, and crime and consequences.

## 1. Real players

- Friendships with real players **never decay**. Use Roblox friends and Roblox's social, privacy and communication rules; in-game text goes through Roblox filtering (bios already do, character names now do).
- No sharing of external contact details. Profiles use fictional identities.
- Exists: a public profile with a filtered bio and privacy choices (Profile app); character names filtered and shown overhead; company of other players restores the social need. Planned: contacts and coworker connections (profile scaffold `social` exists), referrals counted in hiring, invitations between players.

## 2. NPCs

- **Meaningful NPCs** come from lightweight templates with bounded state: name, job, personality, interests, routine, places (location ids), history with the player. Exists in a minimal form: opportunity givers (Maya, Jordan, Priya, and the intro givers Sam, Alex and Dana) with a relationship value per character.
- **Relationships** change gradually, from things done together. Relationship values never fall below where the player's own actions put them, and they never fall while the player is offline.
- **Ambient pedestrians and shoppers** (ShopNPCs) have no state: no heavy simulation, only near players.

## 3. Reputation

- Visible accomplishments (personal history entries the player chose to show, collections, organization roles) plus private contextual dimensions (how a given employer, NPC or organization sees you).
- **No universal public score**, and nothing that ranks people publicly in a way that enables harassment.

## 4. Events

From developers, NPCs, players, businesses and organizations. Discovery (the phone, posters in the world, word of mouth from NPCs), invitations, permissions (public, invite-only, members), a time on the scheduling clock and a location id. Event modifiers feed the dynamic city ([Recreation design](RECREATION_DESIGN.md)).

## 5. Organizations

Teams, clubs, societies, associations and volunteer groups, with membership, leadership, branding, events and shared goals. Safeguards against leader abuse: no confiscating members' belongings, leadership transfer when a leader is inactive, members can always leave with what they own, shared funds need agreed rules.

## 6. Phone city feed (later)

Moderated, Roblox-filtered, no external contact sharing. Posts about events, businesses and accomplishments the poster chose to share.

## 7. Crime and consequences (planned, needs care)

- **Optional and minor first** (for example fare evasion, shoplifting, trespassing), never the fastest route to wealth and never glorified.
- **Proportionate and recoverable:** investigation, fines, arrest, short detention, professional consequences (a record some employers weigh), rehabilitation, and record clearing over time.
- **Account-wide:** restrictions live on the account (`account.restrictions`, already in the save), so switching characters never escapes them.
- **PvP:** restricted and context-specific only (consensual sports, police and suspect within a crime scenario). Protected: new players, homes, essential transport, ordinary jobs, public recreation and assets. Unrestricted PvP needs the user's approval.
