# Balance Report — Phase 7E (2026-12-10)

Economy and rarity analysis for the private alpha.

**Status (Part 2, 2026-12-10):** E1–E5 and R1–R4 were approved and are now in the game, together with the R5 fix. The section below gives the applied values and the new simulation results. Sections 1–3 further down are the Part 1 analysis of the old rules, kept for comparison; their "Proposal" headings describe what was proposed then.

The figures come from two simulations that run the game's real modules and data:

- `lune run tests/sim/run rarity`: spawns and meetings per zone, 1 and 8 players.
- `lune run tests/sim/run progression`: a fresh player over 50 hours of play, 1 and 8 players (Part 1: 25 hours).
- `lune run tests/sim/scaling [hours]`: Site Zero Legendary/Mythic intervals with 1–8 players, live rules.

`tests/specs/phase7e.spec` keeps the simulations working; `tests/specs/phase7e2.spec` tests the applied rules.

## Part 2 — approved values, applied and re-simulated

### What is in the game now

| # | Item | Applied |
| --- | --- | --- |
| E1 | Transfer to the Archive | Inventory window → **TRANSFER TO ARCHIVE…** → confirmation naming the specimen, its id and rarity, stating it is permanent, pays nothing and keeps the discovery record. Server checks: profile loaded, specimen held in the inventory (not a chamber), confirmed id matches, no capture in progress, player on their own facility plot. The uid is retired on the server, so it cannot be re-added, restored or claimed. Adds 1 to the species' `Archived` statistic. |
| E2 | Income | Echo **600**, Colossus **750**, Eclipse **1,200**, Unknown **2,000** CR/min. |
| E3 | Duplicate research | The n-th specimen of a species earns ×0.5^(n−1). The most stable specimen gets the full rate. Each dashboard card shows "DUPLICATE ×0.50 INCOME". |
| E4 | Six upgrades | Inventory Expansion II 20,000 (12 cells), Quantum Scanner 40,000 (channel ×0.60, capture range ×1.25 for Legendary/Mythic), Containment Grade II 30,000 (drain ×0.80), Fifth Chamber 60,000, Containment Grade III 80,000 (every need interval ×1.25), Sixth Chamber 120,000. |
| E5 | Applied Research | 15 levels, +2 % research income each. Level 1 needs the Fourth Chamber and costs 20,000; each level costs ×1.6 the last (14.4 million for level 15, 38.4 million for all). The total bonus is **capped at +30 %** (`MaxResearchBonus`), so levels never compound beyond that. |
| — | Facility space | Chambers E and F in the east wing (turned 90°). Two other changes keep a six-chamber facility at 502–514 parts, inside the existing 520 budget: the cell hazard border is now one strip, and the decorative brace bolts are gone. The base facility dropped from 312 to 296 parts. Saves already listed slots A–F as valid, so no migration is needed. |
| R1 | Eclipse cooldown | **3,600 s** of eligible exploration time. |
| R2 | Unknown cooldown | **10,800 s** of eligible time, spawn roll **0.75** (proposed: 14,400 s, roll 0.25 unchanged). See "Changes from the proposal". |
| R3 | Active cooldowns | Legendary and Mythic cooldowns advance only while eligible players are in the zone. They count at most 10 s between two spawn checks, so a server pause or an empty zone never counts. A new server starts each at 50–100 % of its cooldown, so server hopping finds nothing ready. Each new cooldown is ×1.0–1.2 (random) of the base. |
| R4 | Player scaling | Cooldowns run ×(1 + 1 × (eligible players − 1)), capped at ×8 (proposed: +0.5 per player, cap ×4). Eligible means 30 s in the zone and 24 studs of movement in the last 120 s (`ZonePresence`), so idle or parked players and zone hoppers do not count. |
| R5 | Tier shares | Each zone's tier weights stay fixed. A roll on a tier whose species are all capped or cooling spawns nothing that check, instead of passing the roll to rarer tiers. |

### Changes from the proposal (please review)

- **R4 is linear, not capped at ×4.** In the agent model each spawn is met by about one player, so a player's encounter rate is roughly the zone rate ÷ players. With the proposed scaling, 8 players each met the Eclipse every 2.5 h and the Unknown every 15 h, outside the targets. Linear scaling keeps each player's rate the same in a server of any size. It is also what stops alts paying off: an extra account speeds up the zone but not its owner's own encounters.
- **R2 is 3 h with a 0.75 roll.** Even with linear scaling, 8 players met the Unknown every 6–8.7 h with the 0.25 roll, because the roll adds a fixed delay after the cooldown that does not shrink with players. The existing test keeps the roll below 1.

### Results (live values)

**Legendary and Mythic** (`lune run tests/sim/scaling 80`, 3 seeds × 80 h of Site Zero time):

| Players in Site Zero | Eclipse appears (zone) | Eclipse, each player meets it | Unknown appears (zone) | Unknown, each player meets it |
| --- | --- | --- | --- | --- |
| 1 | every 71 min | every 81 min | every 3.5 h | every 3.8 h |
| 2 | every 36 min | every 73 min | every 1.8 h | every 3.6 h |
| 4 | every 19 min | every 76 min | every 1.0 h | every 3.8 h |
| 8 | every 11 min | every 82 min | every 0.7 h | every 5.1 h |

Targets: Legendary every 45–120 eligible minutes and Mythic every 3–6 eligible hours. All four player counts are inside both. The shorter rarity run (30 h) gives Eclipse every 1.3 / 1.4 h and the Unknown every 3.5 / 5.5 h for 1 / 8 players.

**Other zones** (R5; meetings for one player):
- Blackwood Rares are now met every 32–40 min (Part 1: 20–25 min). Rares are 26 % of spawns, down from 35 %. The rest of that share is Commons left uncaptured and still alive; per roll, the Rare tier is exactly its 8 % weight (tested).
- Hollow Mines Epics: Colossus every 1.9 h and Echo every 1.2 h solo (Part 1: 43 / 46 min).

**Progression** (`lune run tests/sim/run progression`, 50 h, 3 seeds each):

| Run | Earned by 50 h | Balance at 50 h | Chamber income / min at 50 h | Upgrades not bought (cost) | Last purchase | Inventory locked |
| --- | --- | --- | --- | --- | --- | --- |
| 1 player | 19.0–20.3 M | 3.6–4.9 M | 7,749 | 2 (23.4 M) | Applied Research 13 at 39.5–42.2 h | never |
| 8 players | 13.6–17.6 M | 1.0–3.9 M | 7,623–7,749 | 2–3 (23.4–29.0 M) | Applied Research 12–13 at 41.6–47.9 h | never |

Milestones, 1 player (8 players are 10–30 % later):

| Play time | Earned | Chamber income / min | Research bonus | Upgrades left |
| --- | --- | --- | --- | --- |
| 1 h | 33–40 k | 525–858 | 0 % | 24–25 |
| 3 h | 179–271 k | 1,237–2,366 | +4–6 % | 15–17 |
| 10 h | 1.6–2.3 M | 4,948–6,496 | +14–16 % | 7–8 |
| 25 h | 7.6–8.9 M | 7,503 | +22 % | 4 |
| 50 h | 19.0–20.3 M | 7,749 | +26 % | 2 |

- **Inflation is contained.** Chamber income levels off at about 7,700 CR/min (six chambers, duplicates halved, research bonus capped at +30 %). Part 1's old rules reached 4,150–10,750 CR/min by 10 h and kept climbing as Eclipses and Unknowns piled up.
- **Something to buy throughout.** The fixed catalogue (14 items) is done by 4.7–6.2 h solo (6.0–7.5 h with 8 players). Applied Research then gives a purchase every 1–12 h up to 50 h. Levels 14–15 stay out of reach at 50 h; they are the long-tail goal.
- **No lock-up.** "Inventory locked" was 0 in every run: specimens that would never be stored go to the archive.
- **Waiting.** From about 20 h a solo player has nothing new to discover. Play is then earning toward the next research level (30–33 h of the 50 is "waiting" in the model). This is the remaining design gap; ranks 7–10 and other goals (E6) are not approved.

### Verified

- `tests/specs/phase7e2.spec`, 27 tests: archive rules and the CaptureService handler; archive statistics and saves; chambers E/F and save slots; duplicate income and the research cap; Applied Research order and prices; the six upgrades' effects; the Quantum range; R1–R5; ZonePresence.
- Studio (single player): bought all six upgrades and Applied Research 1–3 at the listed prices; chambers E and F built; a Blob in A and a Blob in E showed ×0.50 on the E card and 95.4 CR/min in total (60 × 1.5 × 1.06); the archive dialog named the Watcher and its rarity, removing it paid nothing, and the cells window showed 0/12; a new server started the cooldowns part-way (Eclipse 2,628 s, Unknown 6,445 s left).

## How the simulations work

**Rarity** (`tests/sim/Rarity.luau`):
- The real `AnomalySpawner` runs on the real spawn points of each built zone, with a spawn check every 3 s, exactly as the server does it.
- Players walk at 10 studs/s from spawn point to spawn point at random.
- An anomaly that comes within 50 studs of a player counts as a **meeting** for that player.
- Players capture what they meet: always for Rare and above, 50 % of the time for Uncommon, 30 % for Common (players skip species they already have). A capture removes the anomaly, which starts its species' cooldown.
- An anomaly with no player within 150 studs goes dormant and is removed after 120 s, as in the game.
- 3 seeds each: 10 h for one player, 4 h for eight.

**Progression** (`tests/sim/Progression.luau`):
- Money, XP, contracts, ranks and purchases go through the real `Ledger`, `Progression` and `Upgrades` modules with the real `EconomyConfig`, `ZoneAccess` and `ContainmentConfig`.
- Meetings arrive at the rates the rarity simulation found for one player.
- The player follows a sensible plan:
  - explore the zone with the most left to do;
  - scan every new species;
  - capture only what is worth a chamber or what a contract asks for;
  - go home to store better earners, buy upgrades and maintain chambers;
  - join every world event they are eligible for.
- Upgrades are bought in this order, cheaper ones first when the next is out of reach: Improved Scanner, Reinforced Containment, Inventory Expansion, Chamber C, Advanced Scanner, Backup Power, Chamber D, Automatic Feeder.
- Needs start on the real intervals. Away from home a chamber drains at half speed and never breaches, as in the game.
- Offline time is ignored, because nothing accrues offline.

**Assumptions:**
- The simulated player is **efficient**: no time lost learning, getting lost or idling. Real players will likely be 2–3× slower in the first hours. The private alpha should measure this.
- Travel times: Blackwood 45 s, Mines 70 s, Site Zero 80 s each way.
- Scanning takes 10 s. A capture adds a 25 s approach to the channel time, and maintenance takes 8 s plus 4 s per stage.
- World events succeed 85 % of the time, with solo contributions.

## 1. Progression (current rules)

Three seeds, 25 hours each. Seed 1 is shown in full; the other two seeds are summarised after it.

| Play time | Earned in total | Credits/min (window) | Chamber income/min | Balance | Rank | Species found | Zones open | Waiting | Nothing left to buy | Inventory locked |
| --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- |
| 15 min | 4,242 | 283 | 510 | 3,242 | 2 Junior Researcher | 2 | Blackwood | 0 | 0 | 0 |
| 30 min | 13,661 | 628 | 800 | 6,661 | 3 Field Investigator | 3 | + Hollow Mines | 0 | 0 | 0 |
| 1 h | 41,194 | 918 | 1,100 | 11,694 | 4 Containment Specialist | 5 | Blackwood, Mines | 0 | 0 | 0 |
| 3 h | 549,542 | 4,236 | 8,950 | 480,042 | 6 Facility Director | 10 | + Site Zero | 20 min | 1.5 h | 28 min |
| 10 h | 4,197,846 | 8,686 | 8,950 | 4,128,346 | 6 | 10 | all | 6.4 h | 8.5 h | 7.5 h |
| 25 h | 11,929,903 | 8,591 | 8,950 | 11,860,403 | 6 | 10 | all | 18.8 h | 23.5 h | 22.5 h |

**What each column means:**
- **Waiting:** nothing left to discover, capture or swap, so the player only tends chambers.
- **Nothing left to buy:** play time after the last purchase.
- **Inventory locked:** the inventory is full and every chamber occupied (see finding 2).

**Across the three seeds:**
- **Purchases:**
  - First upgrade (Improved Scanner) at 5–7 min.
  - Reinforced Containment at 20–24 min, Inventory Expansion at 15–22 min, Backup Power at 36–52 min.
  - Chamber C at 36–59 min, Advanced Scanner at 1.1–1.3 h, Chamber D at **1.4–1.8 h**, the last purchase in the game.
- **Zones:** Hollow Mines open at 15–30 min and Site Zero at 1–3 h. Rank 6 (the top rank) at about 3 h.
- **Chambers at 3 h** hold an Eclipse and/or Unknown in every seed. Chamber income at 10 h is 4,150–10,750 CR/min.
- **Earned by 25 h:** 5.5–13.9 million CR, almost none of it spent (the whole catalogue costs 70,000 CR).

### Findings

1. **The catalogue runs out after about 1.5 hours of efficient play.**
   - The eight upgrades cost 70,000 CR in total.
   - After the last purchase a player has nothing to spend credits on for the rest of the game: 23.5 of 25 hours in seed 1.
   - Credits then pile up at 250,000–650,000 per hour.
2. **The inventory locks up (a real gameplay bug, not only balance).**
   - Captured anomalies leave the inventory only by being stored, and there is no way to release one.
   - Retrieving a stored anomaly needs a free inventory cell (`ContainmentManager.Retrieve` → `InventoryFull`).
   - Once the inventory (5 or 8) is full and every chamber is occupied, a player can **never change their chambers again and never capture again**. The simulated players reached this state between 3 and 10 hours and stayed in it.
   - Lifetime captures are capped at 7 anomalies (12 with every upgrade).
   - KNOWN_ISSUES #59.
3. **High-tier income dwarfs everything else.**
   - One Unknown (5,000/min) earns more than 80 Blobs.
   - Holding an Eclipse and an Unknown earns the price of the whole catalogue in under 10 minutes.
   - Income at 10 hours ranges 2.6× between seeds, depending only on whether an Unknown was met in time. Luck decides the endgame economy.
4. **Early pacing is quick but healthy.** The first upgrade comes at 5–7 min (the design aimed for 10–15 with a real, slower player), the mines at 15–30 min, and Site Zero access at 1–3 h. Leave the first hour alone until alpha data says otherwise.
5. **Ranks finish at about 3 hours.** After that, research income keeps adding XP that does nothing.

## 2. Economy proposal (not implemented)

**Goals:**
- Keep the first hour unchanged.
- Give credits a use for 25+ hours.
- Shrink the luck-driven gap.
- Fix the inventory lock.

Simulated with the same player and seed as above (proposed income, sinks and spawn rules together):

| Play time | Earned in total | Chamber income/min | Balance | Waiting | Nothing left to buy | Inventory locked |
| --- | --- | --- | --- | --- | --- | --- |
| 15 min | 4,242 | 510 | 3,242 | 0 | 0 | 0 |
| 30 min | 13,700 | 800 | 6,700 | 0 | 0 | 0 |
| 1 h | 37,240 | 860 | 7,740 | 0 | 0 | 0 |
| 3 h | 247,130 | 3,650 | 35,630 | 0 | 0 | 0 |
| 10 h | 2,103,516 | 6,200 | 285,695 | 0 | 0 | 0 |
| 25 h | 6,771,631 | 7,750 | 521,405 | 3.1 h | **0** | **0** |

- The first hour is unchanged.
- There is something to buy at every checkpoint through 25 h (the 11th Applied Research level at 23.6 h).
- The balance at 25 h falls from 11.9 million to 0.5 million, and the inventory never locks.

### E1. Release or archive captured anomalies (fixes finding 2)

- Add an "Transfer to the Archive" action at the facility terminal: it removes a captured anomaly from the inventory.
- It pays no credits (it must not become a faucet), only the archive statistic.
- **This should be approved first.** It is the only item here that fixes a lock-up rather than tuning numbers.

### E2. Compress high-tier income

| Species | Now (CR/min) | Proposed | Why |
| --- | --- | --- | --- |
| Blob, Shade, Watcher, Shard, Void, Mimic | 60–450 | unchanged | early game is fine |
| Echo | 750 | **600** | each tier about 1.6× the one below |
| Colossus | 1,000 | **750** | |
| Eclipse | 2,500 | **1,200** | about 2.7× a Mimic, not 5.6× |
| Unknown | 5,000 | **2,000** | still the best specimen, no longer 80 Blobs |

### E3. Duplicate research (diminishing returns)

- Each further specimen of a species already in your chambers earns half as much as the one before: 100 %, 50 %, 25 %.
- This stops a player stacking four Unknowns, which the simulation did without it. It rewards a varied collection, which fits the "research" theme.

### E4. New upgrade tiers (credit sinks with real effects)

| Upgrade | Price (CR) | Needs | Effect (proposed) |
| --- | --- | --- | --- |
| Inventory Expansion II | 20,000 | Inventory Expansion | 12 cells |
| Containment Grade II | 30,000 | Reinforced Containment | stability drains 40 % slower (instead of 25 %) |
| Quantum Scanner | 40,000 | Advanced Scanner | channel ×0.6; longer range for Legendary and Mythic captures |
| Containment Chamber E | 60,000 | Chamber D | fifth chamber |
| Containment Grade III | 80,000 | Grade II | needs come 20 % less often in every chamber |
| Containment Chamber F | 120,000 | Chamber E | sixth chamber |

- **Chambers E and F need facility space.** The upgraded facility is at 438 of its 520-part budget, so two more chambers need a layout and part-budget review first.

### E5. Applied Research (long-term repeatable sink)

- There are 15 levels, starting at 20,000 CR and growing 1.6× per level (level 15 costs about 14 million). The whole track costs about 38 million, so it is effectively endless.
- Each level adds 2 % research income, up to +30 %. The bonus is small on purpose, so it cannot feed inflation.
- Shown as a facility "research wing" progress bar, with a cosmetic change every 5 levels.

### E6. Other sinks for later discussion (not simulated)

- Cosmetic facility decor bought with credits. This is not monetisation: no Robux.
- Field kits for events (one-use flares, scanner batteries).
- Repairing breached-chamber damage.

**Ranks:** consider ranks 7–10 (for example 20k, 45k, 90k and 160k XP) as long-term titles, tied to E4/E5 unlocks. Proposal only.

## 3. Rarity

### Current natural rates

Meetings per player hour, inside each zone. "Every" is the average gap between meetings for one player.

| Zone | Species (rarity) | 1 player: every | 8 players: every |
| --- | --- | --- | --- |
| Blackwood | Blob (C) | 11 min | 6 min |
| | Shade (U) / Watcher (U) | 11 / 23 min | 6 / 18 min |
| | Void / Shard / Mimic (R) | 20 / 22 / 25 min | 25 / 33 / 37 min |
| Hollow Mines | Blob (C) | 8 min | 16 min |
| | Shade / Watcher (U) | 17 min / **4.3 h** | 18 / 17 min |
| | Shard (R) | 13 min | 53 min |
| | Colossus / Echo (E) | 43 / 46 min | 2.0 / 1.6 h |
| Site Zero | Watcher / Shade (U) | 10 / 19 min | 13 / 4 min |
| | Void / Mimic (R) | **3 / 6 min** | 15 / 26 min |
| | **Eclipse (L)** | **14 min** | 1.4 h |
| | **Unknown (M)** | **35 min** | 4.0 h |

**Zone-wide spawns per hour** (independent of who meets them):
- 1 player: Site Zero has 4.7 Eclipse and 1.9 Unknown per hour.
- 8 players: Site Zero has 5.8 Eclipse and 2.0 Unknown per hour.

### Findings

1. **Legendary and Mythic are about 4–6× too common for a solo player.**
   - Targets: a Legendary every 45–120 min, a Mythic every 3–6 eligible exploration hours.
   - Today: the Eclipse every 14 min and the Unknown every 35 min.
   - Both rates are set by their respawn cooldowns (10 and 30 min), not by rarity weights (KNOWN_ISSUES #53).
2. **Rarity weights are bent by caps.**
   - Tier weights apply only among tiers that have an eligible species right now. When the Common and Uncommon species are at their caps or on cooldown, the whole roll goes to the rarer tiers.
   - Blackwood's Rare share is **35 %** of spawns (the weight table says 8 %), and still 26 % when players capture everything they meet.
   - Site Zero has no Common species, so Rares (Void every 3 min) are its most common sight.
   - This is a design choice to review, not a bug; it is part of why rare species feel common.
3. **Cooldowns run in real time, not exploration time.** A cooldown keeps running when nobody is in the zone, so a player who visits Site Zero for an hour a day finds the Unknown ready on almost every visit. "Every 3–6 eligible exploration hours" cannot be met with today's rule.
4. **The Hollow Mines Watcher is nearly absent solo** (every 4.3 h), probably because it shares the Uncommon tier with the Shade and needs 60 studs from players in narrow tunnels. Low priority.
5. **With 8 players, rates per zone stay similar** (cooldown-bound), so each player meets rare species less often. Groups split the few Legendary and Mythic spawns.

### Rarity proposal (not implemented)

| # | Change | Value |
| --- | --- | --- |
| R1 | Eclipse `RespawnCooldown` | 600 s → **3,600 s** |
| R2 | Unknown `RespawnCooldown` (Chance 0.25 unchanged) | 1,800 s → **14,400 s** |
| R3 | **Cooldowns count only while an eligible player is in the zone** (small code change in `AnomalySpawner`/`AnomalyService`) | makes the targets "per eligible exploration hour" |
| R4 | **Player-count scaling** for Legendary/Mythic cooldowns: ÷ min(4, 1 + 0.5 × (players in the zone − 1)) | groups still meet them on target |
| R5 | (Optional, later) let a tier keep its weight when it has no eligible species, so an empty roll spawns nothing that check | restores the weight table's meaning; needs re-tuning of zone fill rates |

**Simulated results, R1–R4** (`tests/sim/scaling`, 3 seeds × 40 h of Site Zero time):

| Players in Site Zero | Eclipse appears (zone) | Eclipse, each player meets it | Unknown appears (zone) | Unknown, each player meets it |
| --- | --- | --- | --- | --- |
| 1 | every 62 min | every 1.1 h | every 4.0 h | every 4.4 h |
| 2 | every 42 min | every 1.4 h | every 2.7 h | every 5.3 h |
| 4 | every 25 min | every 1.6 h | every 1.6 h | every 6.4 h |
| 8 | every 16 min | every 2.0 h | every 1.0 h | every 7.6 h |

- "Each player meets it" assumes players spread out independently across the zone (the worst case). Players exploring together meet more of them.
- **Without R4,** 8 players would each meet the Eclipse every 7.9 h and the Unknown every 29 h.
- A solo player is inside both target ranges. Groups of up to 8 are at the edges: Eclipse at 2.0 h against the 2.0 h limit, Unknown at 7.6 h against 6 h, but only while spread out.

## Approval list

Part 1 list. **E1–E5 and R1–R4 were approved and applied in Part 2, and R5 was implemented.** E6 (other sinks) and ranks 7–10 are still open. See "Changes from the proposal" for R2 and R4.

| # | Item | Kind | Risk |
| --- | --- | --- | --- |
| E1 | Transfer to the Archive (fixes the inventory lock-up) | gameplay fix | low; recommended first |
| E2 | New income rates for Echo, Colossus, Eclipse and Unknown | numbers | changes saved players' future income |
| E3 | Duplicate research (100 % / 50 % / 25 %) | rule | medium |
| E4 | Six new upgrades (two need facility layout work) | content | medium (part budget) |
| E5 | Applied Research levels (15, +2 % each) | content | low |
| E6 | Other sinks | design | for discussion |
| R1, R2 | Eclipse and Unknown cooldowns | numbers | low |
| R3 | Cooldowns count only while someone eligible is in the zone | code | low |
| R4 | Player-count scaling of Legendary/Mythic cooldowns | code | low |
| R5 | Keep empty tier weights | rule | medium; needs a re-tune |

**Data impact:** none of these needs a data reset. Income changes apply from the next minute. New upgrades are additions to the saved owned list. Archive transfers only remove inventory entries.
