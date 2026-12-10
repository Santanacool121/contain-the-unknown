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

## Containment (approved for Phase 4 prototype)

- Each facility has two chambers (A, B); two more (C, D) can be bought in Phase 5. Store an anomaly at a chamber's transfer terminal; retrieve it when the chamber is Stable or better.
- **Stability** 0–100 falls slowly and faster while a need is unmet. Each species has its own need: the Blob must be fed (feeding hatch), the Watcher kept on camera (surveillance panel), the Void kept powered (power stabilizer).
- Bands: Secure 76+, Stable 51+, Warning 26+, Critical 1+, Breach 0. Warnings come at each step, and a breach needs at least 60 s at Critical; it never happens while the owner is away.
- A **breach** releases the same anomaly inside the owner's plot. Anyone can help recapture it (cooperative, slower than a wild capture); it returns to its chamber at 70 %.
- Measured without debug acceleration (Phase 5 Phase-0 check): first Blob need ≈ 4 min after storing, Warning ≈ 8 min, Critical ≈ 10.5 min, breach ≈ 12 min when completely ignored.

## Research economy (approved for Phase 5 prototype)

One currency, **Research Credits (CR)**, earned only through play. No Robux, game passes, developer products or premium currency.

**Income.** Every contained anomaly produces research: Blob 60, Watcher 150, Void 350 CR per minute, multiplied by stability / 100. Empty, breached or escaped chambers produce nothing. Paid every 5 s on the server.

**Contracts** (each once per session; progress is only counted from server events, and breaches or moving an anomaly between chambers cannot farm them):

| Contract | Goal | Reward |
| --- | --- | --- |
| Specimen Collection | Capture 3 different Blobs | 400 CR |
| Eyes in the Dark | Discover a Watcher | 250 CR |
| Null Containment | Contain a Void | 1,500 CR |
| Routine Upkeep | 5 maintenance actions | 500 CR |
| Emergency Response | Help recapture another player's escaped anomaly | 600 CR |
| Steady Hands | Keep a chamber above 75 % for 5 minutes in a row | 700 CR |

**Upgrades** (bought inside your own facility; one each):

| Upgrade | Price | Effect |
| --- | --- | --- |
| Improved Scanner | 1,500 | Captures ≈15 % faster |
| Inventory Expansion | 2,500 | 5 → 8 cells |
| Advanced Scanner | 15,000 | Captures ≈30 % faster (replaces, does not stack with, Improved) |
| Reinforced Containment | 3,500 | Stability drains 25 % slower |
| Automatic Feeder | 5,000 | Blob hungry ≈40 % less often (still needs feeding) |
| Backup Power | 7,500 | Void pulses disrupt equipment 60 % shorter; Void power drain 25 % slower (the Void stays dangerous) |
| Containment Chamber C | 10,000 | Third chamber in the rear expansion bay |
| Containment Chamber D | 25,000 | Fourth chamber (needs C) |
| Inventory Expansion II | 20,000 | 8 → 12 cells (Phase 7E) |
| Quantum Scanner | 40,000 | Captures 40 % faster; 25 % longer capture range for Legendary and Mythic (needs Advanced) |
| Containment Grade II | 30,000 | Stability drains a further 20 % slower (needs Reinforced) |
| Containment Grade III | 80,000 | Every species' needs come 25 % less often (needs Grade II) |
| Containment Chamber E | 60,000 | Fifth chamber, east wing (needs D) |
| Containment Chamber F | 120,000 | Sixth chamber, east wing (needs E) |
| Applied Research 1–15 | 20,000 × 1.6 per level | +2 % research income each (needs D), capped at +30 % in total |

**Duplicate research (Phase 7E).** A second specimen of a species already contained earns ×0.5, a third ×0.25, and so on. The dashboard shows the multiplier on each chamber card.

**Transfer to the Archive (Phase 7E).** At their own facility, a player may permanently remove a captured anomaly from their cells after a confirmation that names it and its rarity. It pays nothing; the discovery and archive statistics stay, and an "archived" count is added. A full inventory can never lock up.

**Ranks** (XP from discoveries, captures, first containment of a species, helping recaptures, contracts, and 1 XP per 50 CR researched; nothing essential is locked behind rank): Research Assistant 0, Junior Researcher 200, Field Investigator 600, Containment Specialist 1,500, Senior Researcher 3,500, Facility Director 8,000.

**Archive.** Each species is hidden ("??? – UNDISCOVERED") until you scan it, capture it or store it; then its description, behaviour and containment notes appear.

### Balance analysis

- **First upgrade:** a scripted beginner session (walk to the zone, catch a Blob at minute 5, store it at minute 7, feed it 30 s after each need) reaches 1,500 CR at **≈ 12 minutes**, mostly from 60 CR/min plus *Steady Hands* (+700). Without any contract it would take ≈ 24 minutes. Target was 10–20 minutes.
- **Mid game:** a Blob + Void pair earns ≈ 410 CR/min at full stability; containing the first Void alone pays 1,500. Inventory Expansion and Reinforced Containment arrive within the first 30–40 minutes.
- **Everything:** all upgrades together cost 70,000 CR (plus 3,950 CR from contracts available once). At a typical 400–560 CR/min that is ≈ 2–3 hours of active play in one session. Facility Director (8,000 XP) is a long-term goal for when progress is saved (Phase 6).
- All values live in `EconomyConfig`; a test checks that the first upgrade stays inside 8–20 minutes.

## Saved progress and onboarding (approved for Phase 6 prototype)

- **Saved:** credits, upgrades (including chambers C/D), rank and XP, archive, contracts, captured anomalies, contained anomalies with their stability, tutorial progress and settings. The facility comes back on whichever plot is free.
- **While offline:** nothing changes. No decay, no income. An anomaly that had escaped when you left is back in its chamber at 35 % stability and needs maintenance at once; you get nothing for it.
- **Tutorial:** 10 short steps from arriving at the facility to buying the first upgrade; skippable (with a confirmation) and restartable from Settings.
- **Interface:** industrial terminal style (charcoal, metal, amber, white; red only for danger). HUD at the edges, nothing in the centre of the screen.

## Anomaly expansion (approved for Phase 7A prototype)

| Id | Name | Rarity | Danger | Behaviour | Capturing it | Containment need |
| --- | --- | --- | --- | --- | --- | --- |
| CTU-004 | The Shade | Uncommon | Low | Smoke figure; keeps to the dark, creeps up behind you, retreats from scanner light | 4 s within 18 studs; no upgrade needed | Lighting: repair the panel before the lights fail |
| CTU-005 | The Shard | Rare | High | Crystal quadruped; grows crystals when calm, splinter pulses up close; deep in the zone | 7 s within 16 studs; Improved Scanner | Crystals: remove each growth (3) |
| CTU-006 | The Mimic | Rare | Moderate | Looks like a facility worker; scan it for 2.5 s to reveal it; then flees and blinks | 6 s; must be revealed first; Improved Scanner | Verification: confirm its identity |

- **Rarity tiers:** Common, Uncommon, Rare, Epic, Legendary, Mythic (weights 70 / 22 / 8 / 3 / 1 / 0.3, shared within a tier). Epic: Echo, Colossus; Legendary: Eclipse; Mythic: Unknown.
- **The Mimic never imitates a real player:** no names, text, chat or avatars; its clues are visual (sleeves, head turn) and audio (footsteps while still).
- **Zones:** Blackwood is open to all. The Hollow Mines opened in Phase 7B and Site Zero in Phase 7C (see below).
- **Archive:** instructions, habitat, encounters / captured / contained, first sighting, required scanner; undiscovered species stay classified.

## The Hollow Mines (approved for Phase 7B prototype)

- **Reached by** the lift headframe in the hub. The server checks access: Field Investigator (rank 3), 3 discovered species, Improved Scanner. A refused player sees what is missing.
- **Layout:** a safe entrance and extraction checkpoint (anomalies never enter it), timber tunnels with rails, a large central cavern with a crystal formation and work lights, abandoned machinery, and a research station. Side galleries hide the spawn points. Notes on the walls tell the story of the last survey team.
- **Residents:** Blob (tunnels), Watcher (machinery, research station), Shade (dark tunnels), Shard (crystal cavern) and the Echo (mines only).

| Id | Name | Rarity | Danger | Behaviour | Capturing it | Containment need |
| --- | --- | --- | --- | --- | --- | --- |
| CTU-007 | The Echo | Epic | Moderate | Floating spectral figure in a ring. Projects up to 2 false signals elsewhere that call out with directional sound. Scanning a false signal for 2 s dissolves it; scanning the real one verifies it and collapses its decoys. When escaped it keeps throwing false signals around itself | Must be verified first; Advanced Scanner | Acoustics: recalibrate the sound suppressor in its dampened chamber |
| CTU-008 | The Colossus | Epic | Extreme | Huge stone creature with glowing cracks, in the cavern. Slow; when you come within 13 studs it raises its arms for 1.8 s over a ring on the ground, then slams: the ring disrupts equipment and knocks you back (escaped: 20 damage). Always avoidable by leaving the ring | 9 s within 24 studs, from outside its reach; Advanced Scanner | Needs Reinforced Containment to be stored. Integrity: run the integrity check at the panel, then repair the 2 marked cracks |

- **Income:** Echo 600 CR/min, Colossus 750 CR/min (Phase 7E; were 750 and 1,000).
- **False signals are never rewarding:** they cannot be captured, discovered or stored, and pay nothing.

| Contract | Goal | Reward |
| --- | --- | --- |
| Into the Dark | Enter the Hollow Mines | 500 CR |
| Which One Is Real | Discover the Echo | 1,200 CR |
| Silence | Contain the Echo | 4,000 CR |
| Moving Mountains | Capture the Colossus | 3,000 CR |
| Epic Custody | Contain any Epic anomaly | 2,500 CR |
| Specialist Upkeep | 3 maintenance tasks on Epic anomalies | 1,500 CR |

- **Road to the Advanced Scanner (15,000 CR, unchanged):** Into the Dark and Which One Is Real (1,700 CR) do not need it, so a new mine visitor earns part of the price there.

## Site Zero (approved for Phase 7C prototype)

- **Reached by** the service elevator in the hub's west corner. Access is checked on the server: Senior Researcher (rank 5), 6 discovered species, Advanced Scanner and Reinforced Containment. A refused player sees every missing line.
- **Layout:** an abandoned experimental research facility under emergency power. It has a safe entry and extraction checkpoint around the lift (anomalies never enter it), two security checkpoints, damaged laboratories, three destroyed containment chambers, a records room and a central reactor hall. Three hidden passages sit behind false wall panels (look for the vent grilles), and wall notes tell what happened to the research team.
- **Residents:** Watcher (labs), Void (reactor), Shade (corridors), Mimic (checkpoints), and the two Site Zero species:

| Id | Name | Rarity | Danger | Behaviour | Capturing it | Containment |
| --- | --- | --- | --- | --- | --- | --- |
| CTU-009 | The Eclipse | Legendary | High | A floating black disc in a burning corona. Hovers at a distance. Warns 1.2 s, then a blackout (26 studs): lights out, scanners down for 2.5 s. Too close (12 studs) and it winds up a flare ring for 1.6 s; the flare is its only damaging attack (breaches only) | 10 s within 26 studs, between blackouts; Advanced Scanner | Needs Backup Power to be stored. Energy: recalibrate at the Energy Console |
| CTU-010 | The Unknown | Mythic | Extreme | A dark core in a flickering rim, fragments of reality drifting around it. Three telegraphed attacks, never the same twice in a row: Rift (circle under you), Fold (three lanes from its body), Collapse (circle around itself, only when you are close). Extremely rare (Mythic weight, 75 % roll, deep only, an eligible explorer in the zone, 3 h active cooldown) | 12 s within 28 studs while dodging; it holds still while being captured; Advanced Scanner | Needs Reinforced Containment and Backup Power. Three stages in order: integrity check, energy recalibration, seal 3 reality tears |

- **Income:** Eclipse 1,200 CR/min, Unknown 2,000 CR/min (Phase 7E; were 2,500 and 5,000).

| Contract | Goal | Reward |
| --- | --- | --- |
| Abandoned Science | Enter Site Zero | 1,500 CR |
| Total Eclipse | Discover the Eclipse | 2,500 CR |
| Catching the Dark | Capture the Eclipse | 6,000 CR |
| Legendary Custody | Contain any Legendary anomaly | 5,000 CR |
| Unknown Quantity | Discover the Unknown | 5,000 CR |
| Contain the Unknown | Contain any Mythic anomaly | 10,000 CR |

### High-tier income

- **Income compared (Phase 7E):** Echo 600, Colossus 750, Eclipse 1,200 and Unknown 2,000 CR/min. One of each Site Zero species is 3,200 CR/min.
- **The way there costs** about 26,000 CR of upgrades (Advanced Scanner 15,000, Reinforced Containment 3,500, Backup Power 7,500), rank 5 and 6 species.
- **Rarity (Phase 7E):** Legendary and Mythic cooldowns count only eligible exploration time (in the zone 30 s or more and moving), run faster with more eligible explorers, and start part-way on a new server. Each player meets the Eclipse about every 75–80 minutes and the Unknown about every 4–5 hours, in a server of any size.
- **Upkeep:** income needs a contained, stable chamber with hands-on maintenance, and nothing accrues offline.
- **Sinks (Phase 7E):** six upgrades up to 120,000 CR and 15 Applied Research levels (up to 14.4 million CR). Duplicates earn less, and the research bonus is capped at +30 %, so endgame income levels off near 7,700 CR/min (docs/BALANCE_REPORT.md).

## World events (approved for Phase 7D prototype)

- **Rhythm:** one server-wide event every 20–35 minutes (the first after 10–20 minutes), never two at once, with a 30 s warning. Each event has its own cooldown, and an event is only picked when it makes sense for the players present.
- **Taking part:** the event card under the status panel shows the event, the time left, the objectives and your contribution. A reward needs a meaningful contribution and being present at the end. Each player is paid once per event.

| Event | Length | Where | Goal | Twist |
| --- | --- | --- | --- | --- |
| Critical Power Failure | 3 min | Hub | Restore the emergency generators | Contained chambers slowly lose stability (never below 30); Backup Power softens it |
| Containment Crisis | 5 min | Facilities | Maintain chambers and recapture breaches | Needs come early; anyone may maintain anyone's chambers (never transfer) |
| Anomalous Surge | 5 min | One exploration zone | Capture anomalies there | Rare, Epic and Legendary species are more common; all requirements unchanged |
| Reality Collapse | 8 min, rare | Site Zero | Seal reality tears and stabilise pylons | Red rings mark strikes 2.5 s ahead; step out |

- **Fair to newcomers:** players below rank 2 or still in the tutorial are never pressured by an event, and their chambers are left alone.
- **Scales with the group:** targets grow with the number of players and stay finishable solo.
- **Rewards:** 300–1,500 CR plus XP, more for larger contributions (capped). A failed event pays a quarter, a cancelled one nothing.
- **Endgame inflation:** a player who joins every event earns at most about 7,000 CR per hour from them, about 6 % of one Unknown's income since Phase 7E.

## Movement and sprint (Phase 7F, from private alpha feedback)

Alpha feedback: movement felt too slow for travelling around the map. Values live in `src/shared/Movement/MovementConfig.luau` so they can be tuned between playtests.

| Setting | Value |
| --- | --- |
| Walking speed | 16 studs/s |
| Sprinting speed | 25 studs/s |
| Continuous sprint | 12 s from full stamina |
| Recovery | empty to full in 8 s, starting at once |
| Restart after running out | at 20 % stamina |

- **Controls:** hold Left Shift (PC); the SPRINT button toggles on touch screens; clicking the left stick toggles on a controller. A toggle switches itself off after 1.5 s without moving. Right Shift still toggles Roblox's Shift Lock for players who use it.
- **Unlimited sprint:** everywhere outside the exploration zones (the hub with HQ, the plaza, the avenue and all player facilities) and inside each zone's safe area. Stamina only matters while exploring. *Decision for review:* the whole hub counts as safe, not only the facility plots, so walking between facilities and the gate never runs out.
- **Stamina bar:** a thin bar above the hotbar, visible only while stamina is below full; it fades out shortly after it is full again.
- **Camera:** the field of view widens by 6° while sprinting and eases back. Reduce Motion turns this off and makes the bar appear and disappear without fading.
- **Server authority:** clients only say whether they want to sprint. The server decides whether a sprint is allowed, tracks stamina and sets the walk speed. A new character starts with full stamina, walking.
- **Unchanged:** anomaly movement, capture, containment and progression.

## Phase 8 direction: gameplay and visual overhaul (goals only, awaiting the Phase 8 brief)

Alpha feedback after sprint: movement is better, but gameplay and visuals still feel bland. Phase 8 becomes a major gameplay and visual overhaul. **Nothing here is implemented or approved in detail yet**; the Phase 8 brief will turn these goals into mechanics.

**Design goals**

1. **Immersive horror exploration:** zones that feel tense and alive (sound, light, weather, a sense of being watched), not just areas to walk through.
2. **Monster tracking:** anomalies are found by reading environmental clues (tracks, damage, sounds, cold spots, disturbed objects) and scanner signals that grow stronger as you close in, rather than by spotting them in the open.
3. **Unique capture per species:** each anomaly has its own interactive way to be captured, based on how it behaves, instead of one hold-to-capture action for all.
4. **Smarter, less predictable anomalies:** behaviour that reacts to players, noise, light and each other, with enough variety that encounters do not repeat.
5. **Hidden locations and secrets:** off-path places, secrets and exploration rewards that make leaving the path worthwhile.
6. **Visually rewarding facility progression:** each upgrade and contained species visibly changes the facility, so progress can be seen.
7. **Meaningful cooperative play:** tasks that are better, or only possible, with others (tracking, distracting, carrying, defending), not just playing side by side.

**Approach**

- **Blackwood first:** Blackwood and its starter anomalies become one polished gameplay prototype. The starters are The Blob, The Watcher and The Void; The Shade, The Shard and The Mimic also appear in Blackwood, and the brief decides whether they are in the prototype. The Hollow Mines and Site Zero are overhauled only after that prototype is approved.
- **Kept as they are:** the 444 passing tests, saved progress (profiles, session locking, early saves), the economy and upgrades, inventory and archive, the multiplayer architecture (server authority, remotes, rate limits) and the private alpha.
- **Not before the brief is approved:** no implementation, no plugins and no major architectural changes.

**Questions for the Phase 8 brief**

- How much of the current capture flow (scanner, hold to capture, server checks) stays as the base for species-specific captures?
- Do clues and tracking replace the scanner's current "nearby" list, or add to it?
- How scary should Blackwood be for younger players (Roblox audience) while staying horror?
- Which facility visuals matter most: per-species chamber dressing, upgrade visuals, or the facility exterior?
- Which cooperative roles, and must solo play stay fully possible?
- What can the alpha's 8-player servers and phone performance budget (#9) afford in new effects and AI?

## Open questions (TBD)

- Setting, lore and tone of the universe.
- Environments: how many, how they are reached, shared or instanced.
- Anomaly roster, classification scheme, behaviours and abilities.
- Capture mechanics and equipment.
- Transport mechanics (carrying, vehicles, risk during transport).
- Containment requirements and how they are met.
- Long-term goals beyond Applied Research (ranks 7–10, other sinks; BALANCE_REPORT E6).
- Co-operation and competition between players in the same server.
- What further expansions exist and how they are unlocked.
- Whether players may enter other players' facilities (currently anyone can walk in; only modification is owner-only).
- What happens when a server is full (currently: the extra player waits at HQ until a plot frees up).
- More exploration zones beyond Blackwood; damage/health tied to danger levels.
- Monetisation (if any).

## Change history

| Date | Change |
| --- | --- |
| 2026-12-07 | Created from the project owner's overview. |
| 2026-12-08 | Phase 7A: three new anomalies, rarity tiers, zone access, archive statistics. |
| 2026-12-08 | Phase 7B: The Hollow Mines and CTU-007 The Echo. |
| 2026-12-09 | Phase 7B completed: Echo breach signals, CTU-008 The Colossus, mine contracts. |
| 2026-12-10 | Phase 7C: Site Zero, CTU-009 The Eclipse, CTU-010 The Unknown, high-tier income. |
| 2026-12-10 | Phase 8 redirected to a gameplay and visual overhaul (goals only), Blackwood first. |
| 2026-12-10 | Phase 7F: sprint (walk 16, sprint 25, 12 s stamina, 8 s recovery, unlimited outside exploration zones and in safe areas). |
| 2026-12-10 | Phase 7D: world events (Power Failure, Containment Crisis, Anomalous Surge, Reality Collapse). |
| 2026-12-10 | Phase 7E: balance measured; proposals in docs/BALANCE_REPORT.md (not applied). No design values changed. |
| 2026-12-10 | Phase 7E Part 2: approved balance applied: Transfer to the Archive, new income rates, duplicate research, six upgrades, Applied Research, chambers E/F, active Legendary/Mythic cooldowns, fixed tier shares. |
| 2026-12-07 | Added hub world and starting facility (Phase 2 brief). |
| 2026-12-07 | Added the Blackwood Exclusion Zone, first three anomalies and capture (Phase 3 brief). |
| 2026-12-07 | Added containment, stability and breaches (Phase 4 brief). |
| 2026-12-07 | Added the research economy: credits, income, contracts, upgrades, ranks, archive and balance analysis (Phase 5 brief). |
| 2026-12-08 | Added saved progress, offline rules, tutorial and interface style (Phase 6 brief). |
