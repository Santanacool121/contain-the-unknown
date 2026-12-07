# Game Design — Contain the Unknown

Status: **Concept.** This file records what the project owner has approved. Anything marked _TBD_ is undecided and must not be implemented until it is designed and approved. Design is led by ChatGPT with the project owner.

## Pitch

A multiplayer horror, exploration, collection and tycoon game. Players explore dangerous environments, discover supernatural anomalies, capture them, transport them to their personal containment facilities, and research them to generate income. Improper containment can trigger breaches that threaten players and their facilities.

The game has its own original universe and identity; it does not borrow names, lore or designs from existing franchises.

## Approved pillars

1. **Explore** dangerous environments to find anomalies.
2. **Capture** anomalies, each with its own behaviours, abilities and risks.
3. **Transport** captured anomalies back to the player's facility.
4. **Contain** them according to each anomaly's containment requirements.
5. **Research** contained anomalies to generate income (tycoon progression).
6. **Breach risk:** improper containment can cause breaches that endanger players and facilities.

## Players and sessions

- Multiplayer, **6–8 players per server** initially.
- Each player has a **personal containment facility**.

## Core loop (approved at concept level)

Explore → discover → capture → transport → contain → research → earn → expand/upgrade → explore further.

## Hub world (approved for Phase 2 prototype)

- A central **headquarters** with the player spawn area in front of it.
- **Eight player-owned facility plots**, connected by roads and pathways.
- An **entrance to a future anomaly exploration zone** (sealed for now).
- Dark, industrial, mysterious atmosphere with atmospheric lighting and subtle fog.
- Visual direction: original paranormal research facility look — reinforced concrete, dark metal, industrial lighting, yellow hazard markings, reinforced containment glass, red emergency lights. No bright, rainbow-coloured tycoon style.

Placeholder geometry; functionality before art.

## Player facilities (approved for Phase 2 prototype)

- Every player automatically receives an available facility on joining, and spawns there.
- A starting facility contains: security entrance, control room, two empty containment chambers, research station, equipment area, space for future expansions, and a sign with the owner's username.
- When the owner leaves, the facility is cleaned up and becomes available again.
- Only the owner may modify their facility.

## Exploration: Blackwood Exclusion Zone (approved for Phase 3 prototype)

- Reached through the hub's exploration gate (now open). A dark, foggy forest inside cliff walls, with winding trails, three abandoned research outposts, a scorched clearing, wreckage and notes left by earlier teams.
- A lit **checkpoint** just inside the gate is the safe entrance and extraction area; anomalies never spawn or roam there.
- Anomalies spawn at hidden points away from players, only while someone is in the zone.

## Anomalies (approved for Phase 3 prototype)

| Id | Name | Rarity | Danger | Behaviour | Capturing it |
| --- | --- | --- | --- | --- | --- |
| CTU-001 | The Blob | Common | Low | Gelatinous; wanders, notices players and flees | Easy: within 20 studs, hold the scanner on it for 3 s |
| CTU-002 | The Watcher | Uncommon | Moderate | Shrouded figure with a camera head; frozen while watched, moves when nobody looks; on reaching a player it jams their scanner and vanishes | Approach while keeping it in view; hold for 5 s within 16 studs without looking away |
| CTU-003 | The Void | Rare | High | Floating dark orb with purple distortion; moves erratically, pulses and jams nearby scanners | Hardest: 6 s within 18 studs, between pulses |

Danger is shown in the scanner but there is no damage yet. Each definition already records future containment needs and research value for later phases.

## Capture (approved for Phase 3 prototype)

- Every player carries a **Containment Scanner**. It lists nearby signals and shows the targeted anomaly's name, rarity, danger and distance.
- Hold **E**, left mouse, or the on-screen **CAPTURE** button to channel. Moving out of range, losing sight (or, for the Watcher, looking away), releasing, a disruption or the anomaly disappearing interrupts it.
- Only one player can capture a given anomaly at a time; the first to start wins.
- Captured anomalies go into **containment cells** (5, temporary, lost on leaving). Press **B** or the CELLS button to view them.

## Open questions (TBD)

- Setting, lore and tone of the universe.
- Environments: how many, how they are reached, shared or instanced.
- Anomaly roster, classification scheme, behaviours and abilities.
- Capture mechanics and equipment.
- Transport mechanics (carrying, vehicles, risk during transport).
- Containment requirements and how they are met.
- Research and income model; currencies; upgrades.
- Breach rules: triggers, consequences, recovery.
- Co-operation and competition between players in the same server.
- Facility persistence between sessions; what expansions exist and how they are unlocked.
- Whether players may enter other players' facilities (currently anyone can walk in; only modification is owner-only).
- What happens when a server is full (currently: the extra player waits at HQ until a plot frees up).
- More exploration zones beyond Blackwood; damage/health tied to danger levels.
- Saving and progression between sessions.
- Monetisation (if any).

## Change history

| Date | Change |
| --- | --- |
| 2026-12-07 | Created from the project owner's overview. |
| 2026-12-07 | Added hub world and starting facility (Phase 2 brief). |
| 2026-12-07 | Added the Blackwood Exclusion Zone, first three anomalies and capture (Phase 3 brief). |
