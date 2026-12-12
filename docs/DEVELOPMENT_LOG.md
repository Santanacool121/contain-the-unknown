# Development Log — Contain the Unknown

Newest entries first. Add an entry after each development milestone: what changed, how it was tested, and anything left open.

## 2026-12-12 — Phase 8B: second pass on the Blob and Blackwood (branch `phase-8-overhaul`)

The brief was received in full, including its closing line ("END OF BRIEF").

- **Blob:** baked colour, normal and roughness maps; body split into opaque hide and see-through gel over a glowing core; 13-bone skinning working in Studio; Idle, Crawl, Flee and Capture animations played by script with ground-following movement; three levels of detail (6,395 / 2,750 / 1,281 triangles).
- **Blackwood:** brighter night lighting; forest kit grown to 23 meshes; resin pools rebuilt; seven landmarks (172 parts); forest in 98 cells with near and far versions; streaming switched on in the sandbox place.
- **Measured in Studio:** low detail draws 183k–288k triangles at automatic quality and 117k–159k at graphics quality 3 (first pass: 258k–533k). Draw calls 102–198.
- **Review material:** 15 player-level captures, 7 before/after sheets, 4 animation sheets and 4 short videos in `sandbox/screenshots/`.
- **Upload approved but not done:** Studio's MCP lacks the `asset:read` / `asset:write` permissions, which only the owner can switch on. The Blob is still a local preview that is rebuilt by script and not saved with the place.
- **Not done:** no phone measurement; animations are not Roblox animation assets; no change to game code, environments or anomalies; the private alpha was not opened or published.
- **Tests:** 449 passed, 0 failed (unchanged; no game code touched). `selene src` 0 warnings, `stylua --check` clean, `rojo build` succeeds.
- **Release blockers:** unchanged and still open: live saves P5–P8 (#32), cross-server locking (#33), two-player tutorial and economy (#34), event scheduling (#63), mobile (#9, #39, #49). #76 still needs a check by hand.
- Details: docs/PHASE8B_ART_PROTOTYPE.md.

## 2026-12-11 — Phase 8B: art direction and quality prototype, first pass (branch `phase-8-overhaul`)

The brief was received in full, including its closing line ("END OF BRIEF").

- **Blob:** original "Pitch Blob" built in Blender: 186k-triangle sculpt, 5,143-triangle game body (1,498 far), strands, core; 13-bone skeleton, four poses, one stepped action. 6,395 triangles in game.
- **Blackwood prototype:** terrain, a nine-mesh forest kit (1,255 pieces), Field Station 04 (458 parts), night lighting, built by scripts in `sandbox/roblox/blackwood/`.
- **Measured in Studio:** 258k–533k triangles and 103–137 draw calls at player height. Triangles are over a phone budget; the plan to cut them is in the notes.
- **Screenshots:** 8 Blender renders and 12 player-level Roblox captures in `sandbox/screenshots/`.
- **Not done:** no uploads, no texture maps, no moving Blob in Roblox, no phone measurement. No change to game code, environments or anomalies; the private alpha was not opened or published.
- **Tests:** 449 passed, 0 failed (unchanged).
- **Release blockers:** unchanged and still open: live saves P5–P8 (#32), cross-server locking (#33), two-player tutorial and economy (#34), event scheduling (#63), mobile (#9, #39, #49).
- Details: docs/PHASE8B_ART_PROTOTYPE.md.

## 2026-12-11 — Phase 8A: tool setup and capability demo (branch `phase-8-overhaul`)

The brief was received in full, including its closing line ("END OF BRIEF").

- **Branch:** `phase-8-overhaul`, created from `main` at d646279 and pushed. `main` and the published alpha (version 10) are untouched.
- **Roblox Studio MCP:** built into Studio and already enabled; verified with `tools/studio_mcp.py` and registered in `.mcp.json`.
- **Blender:** 5.3.1 portable from download.blender.org (checksum verified) after the administrator installer was not approved; the Blender Lab MCP add-on installed and connected.
- **Sandbox:** `sandbox/` with a blank local Roblox place and a Blender file; scripts refuse to run in a published place.
- **Demo:** an original test creature ("Tidewick") in Blender and a small night clearing in Studio, with the creature rebuilt there as meshes. Screenshots in `sandbox/screenshots/`.
- **Not done:** no change to the game's environments, anomalies or code. No AI generation tools and no asset uploads were used.
- **Release blockers:** unchanged. Session A passed for server size, P2, P3 and P4 only; P5, P6, P7 and P8 and blockers #32, #33, #34, #63 and mobile stay open.
- Details: docs/PHASE8_TOOLING.md.

## 2026-12-11 — Phase 7F: Session A on the live alpha (partial) and a live-only fix

The brief was received up to "The goal is immersive exploration, environmental tracking, unique capture mechanics, memorable"; it ends there, with no closing line.

- **Session A (live, owner's account):** server size 8 confirmed on fresh servers (#4); P2, P3, P4 and the rejoin half of P1 passed on `CTU_Players_ALPHA_v1`. P5, P6, P7 and P8 were not run, so blocker #32 stays open. Details: RELEASE_TESTING, "Session A results".
- **Live-only bug found and fixed (#74):** the cells panel was empty after joining although the server held 5 specimens. `Shared/Net/EventBuffer` now holds start-up messages until every controller listens. 5 new tests (449 passed); published as version 10 and confirmed live (panel shows 5 / 5).
- **Possible issue (#76):** HUD menu buttons did not react to automated clicks in the live client; needs a check by hand.
- **Phase 8A not started** (Session A has not fully passed). Findings only: Roblox Studio has a built-in MCP server and its launcher (`%LOCALAPPDATA%\Roblox\mcp.bat`) is present; Blender is not installed on this PC, so the Blender MCP connector has nothing to connect to yet.

## 2026-12-10 — Phase 8 direction set (documentation only)

The brief was received in full, including its closing line ("END OF BRIEF").

- **Feedback:** sprint helps, but gameplay and visuals still feel bland. Phase 8 becomes a gameplay and visual overhaul, Blackwood and its starter anomalies first.
- **Documented:** seven design goals, the approach and open questions in GAME_DESIGN ("Phase 8 direction"); a Phase 8 section in ROADMAP.
- **Release-blocker tests:** the remaining live tests are grouped into three sessions in RELEASE_TESTING ("Shortest practical path").
- **Not done, by instruction:** no implementation, no plugins, no architecture changes. Tests still 444 passed.

## 2026-12-10 — Phase 7F: private alpha publishing and sprint

The sprint brief was received in full, including its closing line ("END OF BRIEF"). Phase 8 was not started.

**Private alpha publishing (steps 1–10, with the owner)**

- **Experience:** CTU Private Alpha, Private ("Only available to you and your collaborators"). Maximum Visitor Count is 8; no passes, developer products or paid access.
- **Settings:** Studio API access on; HTTP requests and third-party sales and teleports off. StreamingEnabled is on. Current Studio no longer exposes `Lighting.Technology` (docs updated).
- **Stores:** Studio playtest used `CTU_Players_DEV_v1` with no "(memory)" and no errors. The live server used `CTU_Players_ALPHA_v1`, and the owner's profile loaded with 500 CR.
- **Server size warning:** the first live server warned "Server size is 30" although the dashboard and Roblox's game API report 8. The check now repeats 15 s after start and every join line shows the live cap (commit 23dbde5, published as version 8). Not yet confirmed on a fresh live server.

**Sprint (from the owner's alpha feedback: "movement feels too slow")**

- **Rules:**
  - Walk 16 and sprint 25; 12 s of continuous sprint and 8 s from empty to full; restart at 20 %.
  - Unlimited in the hub, facilities and zone safe areas.
  - All values are in `Shared/Movement/MovementConfig`.
- **Server-authoritative:**
  - Clients send only `SetSprint(boolean)` (rate-limited).
  - `SprintService` runs the pure rules (`Shared/Movement/Stamina`, `Server/Movement/SprintManager`) every 0.1 s and sets `Humanoid.WalkSpeed`.
  - It replicates `CTU_Stamina`, `CTU_Sprinting` and `CTU_SprintFree` as player attributes, and resets them on every new character.
- **Client (`SprintController`):**
  - Hold Left Shift; the touch SPRINT button and left stick click toggle sprint.
  - A thin stamina bar fades out when full.
  - The field of view widens by 6° and eases back; Reduce Motion turns that off and makes the bar instant.

**Tested**

- `lune run tests/run`: **444 passed** (428 + 16 in `sprint.spec`). `stylua --check`, `selene src` (0/0) and `rojo build` are clean.
- **Studio, solo (DEV store):**
  - Holding Shift in deep Blackwood gave speed 25 and FOV 70 → 76.
  - Stamina drained about 1/12 per second and ran out after about 12 s, back to 16. With Shift still held, sprint resumed at about 20 %.
  - Recovery took about 8 s, and the bar hid about 1 s after full.
  - In the Blackwood safe area, sprint didn't drain; leaving it during a sprint started draining.
  - With Reduce Motion on, the FOV stayed at 70.
  - Respawn: stamina 0.68 → 1, walking at 16.
- **Studio, server with 2 clients:** Player1 sprinted (25) while Player2 walked (16).
- **Not tested:** controller and touch on real devices (#71); a server speed check (#72).

## 2026-12-10 — Phase 7F: private alpha testing (preparation)

The Phase 7F brief was received in full, including its closing line ("END OF BRIEF"). Work started from commit 21e542c. The Phase 7E balance is provisionally accepted pending real play. Phase 8, monetisation and visual plugins were not started, and nothing was published.

**Done**

- **Alpha safety audit:**
  - Every debug hook (six services) is created only behind `DebugAccess.enabled()`, which needs `RunService:IsStudio()`, and no remote exposes one.
  - Live servers choose the ALPHA store unless their place id is listed in `ProductionPlaceIds`, which is empty.
  - A new spec (`phase7f.spec`) checks all three rules.
  - A live server now logs a warning if Max Players is not 8.
- **Archive durability (#66):**
  - New pure `Data/PrioritySave`. An archive transfer asks for an early save about 5 s later, at most one per player per 30 s, and only while the UpdateAsync budget is 20 or more. Worst case for a full server: 16 extra writes a minute, against a budget of 140.
  - A failed early save is re-queued, and the autosave still covers it.
  - Saves of one profile are now serialised (a `Saving` flag), so an older snapshot can never land after a newer one.
- **Persistence tests:** round trips through the profile store for an archive transfer (specimen gone, count and discovery kept), a crash before the save (rollback, no credits either way), and chambers E/F with the new upgrades and Applied Research.
- **Playtest preparation:**
  - Owner's fresh-player session plan with six ratings (docs/PLAYTEST_CHECKLIST.md).
  - Phase 7F live test order (docs/RELEASE_TESTING.md).
  - New test P8 for an interrupted save after an archive.

**Tested**

- `lune run tests/run`: **428 passed** (416 before + 9 in `phase7f.spec` + 3 in `data.spec`). `stylua --check`, `selene src` (0/0) and `rojo build` are clean.
- **Not verified live:** everything in docs/RELEASE_TESTING.md. Blockers #32–#34, #63, mobile (#9, #39, #49) and #66 stay open.

## 2026-12-10 — Phase 7E Part 2: approved balance pass

The Part 2 brief was received in full, including its closing line ("END OF BRIEF"). Work started from commit 4d4a5e2. Phase 8 and monetisation were not started, and nothing was published. Values and simulation results are in docs/BALANCE_REPORT.md, section "Part 2".

**Done**

- **Transfer to the Archive (E1, fixes #59):**
  - `CaptureInventory.Archive` retires the uid on the server; Add, Restore, RestoreSaved and Claim refuse it.
  - New `ArchiveSpecimen(uid, anomalyId)` remote, rate-limited. `CaptureService:ArchiveSpecimen` checks: profile loaded, specimen held, confirmed id matches, no capture running, player on their own plot (`FacilityService:IsAtOwnFacility`).
  - Pays nothing. Records a new optional `Archived` statistic, keeps the discovery, and sends the inventory.
  - Inventory window: a TRANSFER TO ARCHIVE… button and a danger dialog naming the specimen, id and rarity.
- **Economy (E2–E5):**
  - Income: Echo 600, Colossus 750, Eclipse 1,200, Unknown 2,000 CR/min.
  - Duplicate research ×0.5 per extra specimen (`Income.rates`). Each dashboard card shows the multiplier; the header shows the research bonus.
  - Six upgrades: Inventory Expansion II, Quantum Scanner (new tier 3, longer Legendary/Mythic range), Containment Grade II/III (Grade III uses a new "every species" need multiplier), Fifth and Sixth Chamber.
  - 15 Applied Research levels, shown as one shop row. The bonus is capped at +30 %.
- **Facility:**
  - Chambers E and F in the east wing (rooms can be turned 90°; the validator knows the turned footprint). Save slots already allowed A–F.
  - One-strip hazard border and no brace bolts: base facility 296 parts (was 312); six chambers with every upgrade 502–514 of 520.
- **Rarity (R1–R5, fixes #53, #60, #61):**
  - Eclipse cooldown 3,600 s; Unknown 10,800 s with a 0.75 roll.
  - Active cooldowns in `AnomalySpawner` (eligible time only, ≤ 10 s per check, a new server starts 50–100 % through, +0–20 % jitter).
  - Linear player scaling capped at ×8.
  - `ZonePresence` decides who is eligible (30 s in the zone, 24 studs moved in 120 s).
  - Fixed tier shares per zone.
  - Studio-only `CTU_AnomalyDebug:Invoke("Cooldowns")` shows the remaining cooldowns.
- **Simulations:** the sim-only `Proposal` module was removed (now applied). Progression runs 50 h for 1 and 8 players with live values (archive, duplicates, research bonus, effects from `Upgrades:Effects`). `scaling.luau` sweeps the live rules.
- **Docs:** BALANCE_REPORT Part 2, KNOWN_ISSUES (closed #50, #53, #59, #60, #61; #62 narrowed to ranks; new #66–#70), ARCHITECTURE decisions #95–#101, GAME_DESIGN, ROADMAP, README, RELEASE_TESTING, PLAYTEST_CHECKLIST.

**Tested**

- `stylua --check src tests`, `selene src` (0/0), `rojo build`: clean.
- `lune run tests/run`: **416 passed** (389 before + 27 in `phase7e2.spec`). Existing tests that pinned the old income rates, the Unknown cooldown and "proposals not applied" now assert the approved values. The Phase 7D event-income ceiling check was loosened from 5 % to 10 % of one Unknown's income (the event payout is unchanged; the Unknown's income fell). The spawner's fill helper now retries before deciding the zone is full, because fixed tier shares mean a check can spawn nothing.
- Simulations: Eclipse every 73–82 min and the Unknown every 3.6–5.1 h per player for 1–8 players. Over 50 h, income levels off near 7,700 CR/min, 2–3 research levels are still unbought, and the inventory never locks up.
- **Studio** (Place1, single player, debug hooks):
  - Bought the six upgrades and Applied Research 1–3 at the listed prices.
  - Chambers E and F built.
  - Blobs in A and E: E shows "DUPLICATE ×0.50 INCOME"; income 95.4 CR/min.
  - Archive dialog and toast work, and no credits were paid.
  - Cooldowns start part-way on a new server.
  - Found and fixed in Studio: the dashboard header did not refresh after buying Applied Research (the bonus is now part of its change key), and the header text was cut off.
- **Not verified:** persistence across a Studio restart. Studio saves go to an in-memory store, so this is covered by tests only and stays under release blocker #32. No multiplayer or phone run.

## 2026-12-10 — Phase 7E: economy balancing and private alpha preparation

The Phase 7E brief was received in full, including its closing line ("END OF BRIEF"). Work started from commit b257e98 (Phase 7D). Phase 8 and monetisation were not started. **No balance change was applied:** every income rate, price and spawn rule is unchanged, and the proposals await approval.

**Done**

- **Simulations** (`tests/sim`, run with Lune, built on the real modules; see ARCHITECTURE "Balance simulations"):
  - Rarity: an agent model of 1 and 8 players walking between the real spawn points, driving the real `AnomalySpawner`. 3 seeds per zone.
  - Progression: an efficient fresh player over 25 hours with the real ledger, ranks, contracts, upgrades, zone access, containment drain and world events. 3 seeds, plus a run with the proposed values.
  - Scaling sweep of the proposed Site Zero cooldowns for 1–8 players.
- **Findings** (full tables in docs/BALANCE_REPORT.md):
  - The whole catalogue (70,000 CR) is bought by about 1.5 h; by 25 h a player has earned 5.5–13.9 million CR with nothing to buy. Ranks max out at about 3 h (#62).
  - **Inventory lock-up:** with a full inventory and full chambers a player can never capture or swap again; reached at 3–10 h (#59).
  - Solo in Site Zero, the Eclipse is met every 14 min and the Unknown every 35 min (targets: 45–120 min and 3–6 h). Cooldowns run while the zone is empty (#61), and capped tiers hand their weight to rarer ones, so Blackwood spawns are 35 % Rare (#60).
- **Proposals (not applied):**
  - E1 "Transfer to the Archive" (fixes the lock-up).
  - E2 income: Echo 600, Colossus 750, Eclipse 1,200, Unknown 2,000.
  - E3 duplicate research (100/50/25 %).
  - E4 six upgrade tiers (20k–120k).
  - E5 Applied Research levels.
  - R1–R2 Eclipse cooldown 3,600 s and Unknown 14,400 s.
  - R3 cooldowns count only while someone eligible is in the zone.
  - R4 player-count scaling.
  - Simulated with the proposals: something to buy at every checkpoint through 25 h, no lock-up, Eclipse every 1.1–2.0 h and Unknown every 4.4–7.6 h per player.
- **Private alpha:**
  - New `Data/StoreChoice` (pure, tested). Live servers not listed in `ProductionPlaceIds` now use `CTU_Players_ALPHA_v1`, so alpha testers never share profiles with Studio sessions (DEV). PROD stays unreachable.
  - Exact publishing, tester-access and update steps are in docs/RELEASE_TESTING.md section 1. Nothing was published.
- **Playtest checklist:** docs/PLAYTEST_CHECKLIST.md covers onboarding, capturing, containment, progression, exploration, co-op, events, UI/devices and enjoyment, with the simulated times to compare against.
- **Release blockers prioritised** in KNOWN_ISSUES:
  1. persistence (#32);
  2. session locking (#33);
  3. multiplayer tutorial and economy (#34);
  4. mobile performance (#9, #39, #49);
  5. live event scheduling (new #63).
- **Known issues:** new #59–#65; #50 and #53 updated.

**Tested**

- `stylua --check src tests`, `selene src` (and the sim folder), `rojo build`: clean.
- `lune run tests/run`: **389 passed** (382 before + 7 in `phase7e.spec`: store isolation, `ProductionPlaceIds` empty, sim smoke tests, and proposals not applied).
- The ALPHA store choice is unit-tested only. It needs the live check in RELEASE_TESTING section 1 step 10.

## 2026-12-10 — Phase 7D: world events

The Phase 7D brief was received in full, including its closing line ("END OF BRIEF"). Work started from commit be2f857 (Phase 7C, already pushed). Phase 7E was not started.

**Phase 7C finalised**

- Phase 7C closed at **344 tests** and a **312-part** base facility, both re-checked before starting. Commit be2f857 was already on `origin/main`. No existing test was removed or weakened.
- **Natural Mythic spawning** was checked with seeded simulations of the real `AnomalySpawner` and Site Zero spawn rules: 3 seeds × 10 simulated hours, one solo player staying in Site Zero.

  | Species | Natural rate |
  | --- | --- |
  | The Unknown | about 1.9 per hour |
  | The Eclipse | about 4.8 per hour |
  | Watcher | about 18.5 per hour |
  | Shade | about 36 per hour |

  - With nobody in the zone the Unknown never spawned (`MinZonePlayers`).
  - Both high-tier species are effectively limited by their cooldowns, not by their weights: once the other species are at their caps, Mythic is often the only eligible tier, so the 25 % roll comes up again and again until it passes.
  - The Unknown therefore appears about every 30 minutes for a player who stays in Site Zero, much more often than the 7C estimate (about 1 in 1,300 rolls). Spawn rules were **not** changed (balance is for a later pass); this is KNOWN_ISSUES #53.
- **Co-operative recapture** of the Eclipse and the Unknown is covered by new tests with the real `CaptureManager` and `ContainmentConfig.Recapture`: two helpers share one progress bar and finish faster than one, and shared progress survives one helper being disrupted. It was also checked live in Studio (see Tested).

**Done**

- **Event system** (server-authoritative; clients only display):
  - `EventDefinitions` (shared data) holds, per event, its weight, cooldown, duration, minimum players, objectives, rewards and tuning, plus the global schedule: 20–35 minutes between events, first event 10–20 minutes after start, 30 s warning, 60 s retry when nothing is eligible.
  - `EventScheduler` (pure) decides when the next event is due and picks one by weight among those that are eligible and off cooldown. It holds **one event at a time** (`Begin` refuses "Busy") and moves it through Warning → Active → Finished.
  - `EventRun` (pure) tracks objectives and per-player contributions, keyed by UserId. It refuses duplicates (per object token), contributions after the end and unknown objectives. `Payouts()` pays each player once.
  - `EventRules` (pure) holds eligibility, beginner checks, surge zone choice, crisis targets and strike targeting.
  - `EventService` builds the objects, wires the events to containment, capture and spawning, pays rewards through the ledger and cleans everything up. Debug hook `CTU_EventDebug` (Studio and allowed testers only).
  - `EventController` shows an event card under the HUD status panel (name, countdown, objectives, your contribution), coloured notices for warnings, start and end, a result toast, and a slight dim during a power failure (instant with Reduce Motion).
- **The four events:**

  | Event | Length | What players do | Reward (success) |
  | --- | --- | --- | --- |
  | Critical Power Failure | 3 min | Restore 3–6 generators around the hub (hold the prompt, 4 s). Meanwhile contained chambers lose stability (0.8/s, never below 30); Backup Power cuts that to 35 %. | 400 CR + 50 XP, +100 per contribution (max 3) |
  | Containment Crisis | 5 min | Maintenance needs come early in veterans' facilities. Anyone may maintain any chamber (never transfer), and recaptures count for every helper. | 500 CR + 70 XP, +60 per contribution (max 5) |
  | Anomalous Surge | 5 min | One exploration zone, chosen among those a player can enter, gets Rare ×2, Epic ×2 and Legendary ×1.5 spawn weights. Capture 3–8 anomalies inside it. | 300 CR + 50 XP, +80 per contribution (max 4) |
  | Reality Collapse | 8 min, rare | Seal 3–9 reality tears and stabilise 2–5 pylons in Site Zero. Every 9 s up to 3 players outside the safe area get a red ring under them; 2.5 s later it hits anyone still inside (20 damage). | 1,500 CR + 200 XP, +150 per contribution (max 6) |

  - Targets scale with the number of players (base, plus a step per extra player, capped); a solo player can always finish.
  - Failure pays 25 % to meaningful participants (power failure: nothing). Cancelled events pay nothing.
  - The Surge only changes weights: scanner tiers, zone access, species caps, zone population limits and spawn conditions are all unchanged, and the Mythic tier is not boosted.
  - The Collapse never spawns or grants an anomaly; no Mythic is guaranteed.
  - The Crisis never deletes or moves an owned anomaly: helpers can only maintain, and storage and retrieval stay owner-only.
- **Beginner protection:**
  - Players below rank 2, or still in the tutorial, are "beginners".
  - Their chambers are exempt from power-failure pressure, and the Crisis does not bring their needs forward. They can still join and be rewarded.
  - An event that needs veterans (power failure, crisis) or a zone nobody can enter is not picked.
- **Exploits closed:**
  - **Stacking:** one event at a time; per-event cooldowns of 30–90 minutes.
  - **Double rewards:** one payout per UserId per run. Each generator, tear or pylon counts once (the object is disabled). Each capture and recapture counts once.
  - **AFK farming:** rewards need `MinScore` contributions (capped at the run's total target, so a solo player can still earn). Interactions are server-checked (active phase, alive, within 14 studs). Payouts per run are capped.
  - **Disconnects:** scores are kept by UserId, so a player who rejoins before the end keeps their contribution. A player who is absent when the event ends is not paid. When someone leaves, targets shrink (never below progress made).
- **Engine changes (small, tested):**
  - `ContainmentManager` gained `SetPressure` (drain, floor, Backup Power multiplier, exempt facilities), `BringNeedsForward` and an assist rule: `canAssist` allows Maintain and Step, while Store and Retrieve stay owner-only.
  - `AnomalySpawner` gained tier weight multipliers (each in (0, 10]).
  - `AnomalyService` gained `SetZoneWeightMultipliers` and `ZoneAt`.
  - `ResearchService` gained `GrantXp`.
  - `ContainmentService` gained `SetAssistRule`.
  - Clients enable other players' maintenance prompts while the `CrisisAssist` attribute is set (never the transfer terminal); the server checks the same rule.
- **Decisions:** ARCHITECTURE.md decision log #85–#92.

**Balance and inflation**

- **Schedule:** a simulated 24 hours gave 45 events (1.9 per hour): Power Failure 17, Containment Crisis 13, Anomalous Surge 10 and Reality Collapse 5.
- **Surge effect:** in a seeded run of Blackwood spawns, the Rare share rose from 8.2 % to 15.1 % during a surge, with species and zone caps still respected.
- **Event income ceiling:**
  - A player who completes every event at the maximum contribution would earn about **7,000 CR per hour**. The best single run is 2,400 CR (Reality Collapse).
  - For comparison, one contained Blob earns 3,600 CR per hour and one Unknown 300,000 CR per hour.
  - Events are a modest bonus that helps mid-game players most; they do not add meaningfully to the high-tier inflation in KNOWN_ISSUES #50.
- **No existing price changed** (checked by a test snapshot of all upgrade prices).

**Tested**

- `stylua --check src tests`, `selene src tests` (0 errors; the 4 existing `_G` warnings in `loader.spec`) and `rojo build` all pass.
- `lune run tests/run`: **382 passed, 0 failed** (344 before).
  - 38 new tests in `phase7d.spec`:
    - the natural Mythic simulation and co-op recaptures;
    - definitions, the scheduler (including a 24 h run), runs and rewards;
    - rules, pressure, assist, surge weights and limits;
    - balance and the price snapshot.
  - No existing test was changed.
- **Studio, single player (<player>, in-memory store):**
  - **Power Failure:**
    - The warning came, then the event started with 3 generators.
    - While the player was still in the tutorial, their chamber stayed at 100 (beginner exemption). After skipping the tutorial it drained to 89.8.
    - A far-away interaction was refused (TooFar).
    - Restoring all 3 generators gave Success and "+700 CR, 50 XP", paid once. A repeated interaction was refused.
    - The folder was emptied and the attribute cleared; the next event was scheduled about 21 minutes later.
  - **Containment Crisis (solo):** the Blob's need came early. Holding **F** on the real Feed prompt counted, then Success. This found a bug (below); after the fix the payout was 560 CR + 70 XP.
  - **Anomalous Surge in Blackwood:** Void and Shard spawned during the surge. A capture with the scanner equipped counted (1/3); a capture without it was refused (NoScanner, so scanner rules hold). On expiry it failed and paid the 25 % share (95 CR, 12 XP).
  - **Reality Collapse in Site Zero:**
    - The solo targets were 3 tears and 2 pylons.
    - A strike ring appeared; standing still cost 20 HP, and moving out of the ring took no damage.
    - Sealing every object gave Success, "+2,250 CR, 200 XP". Nothing was left in the event folder (0 objects).
  - **Event card:** after the second fix (below) it shows the name, "STARTS IN 0:15", then "2:56 REMAINING", the objective and the contribution line, and clears when the event ends.
- **Studio, two clients (Server & Clients):**
  - **Co-op recapture:**
    - Player1's Eclipse breached and Player1 and Player2 recaptured it together in 24.5 s. Blackouts interrupted both players and they resumed.
    - The Unknown was recaptured together in 20.3 s.
    - Both helpers were credited ("recaptured … by Player1, Player2") and both anomalies went back to their chamber.
  - **Crisis with fresh players:** both new players were still in the tutorial, so the crisis treated them as beginners. Target 1, no needs were forced. This is the beginner protection working.
  - **Crisis with veterans:** after both skipped the tutorial, the target scaled to 3 and needs came early in both facilities.
    - Player1 held Player2's real Feed prompt; the server logged "Player1 maintained 2:A during the crisis" and Player1 scored 1.
    - On Player1's client, Player2's transfer terminal stayed unusable (activation distance 0).
- **Bugs found in Studio and fixed:**
  - **A solo Containment Crisis could never pay.** One chamber gives a target of 1, but `MinScore` was 2. `EventRun:MinScore()` now caps the requirement at the run's total target. The same value is used in the payout and on the card. A regression test was added.
  - **The event card was a tall empty panel.** Its list layout also stacked the panel's full-height stripe, pushing the text out of view. The text now sits in its own Content frame.

**Not tested:**
- Live DataStore and two live servers (release blockers #32–#34, unchanged).
- A naturally scheduled event in a long live session: the schedule was tested in simulation, and events were started with the debug hook.
- Two players at once in a Power Failure, Surge or Collapse: tested with several simulated players in Lune.
- Phone profiling (#9).

**Open:** KNOWN_ISSUES #32–#34 (release blockers), #37–#41, #43, #44, #46, #48–#58. #47 is updated. Phase 7E was not started.

## 2026-12-10 — Phase 7C: Site Zero, CTU-009 The Eclipse, CTU-010 The Unknown

The Phase 7C brief was received in full, including its closing line ("END OF BRIEF"). Work started from commit b3a9f48. Phase 7D and monetisation were not started.

**Done**

- **Facility optimisation:** decorative trim, light housings and fixture merges were reduced without removing any device, light or function.

  | Measurement | Before (7B) | After trim | With the new Energy Console |
  | --- | --- | --- | --- |
  | Base facility | 339 parts | 310 parts | **312 parts** (28 under the 340 budget) |
  | Upgraded facility (C/D + all props) | 479 parts | 434 parts | **438 parts** (budget 520) |
  | Hub | 244 parts | **234 parts** | — |
  | Facility lights | 21 | 21 | 21 |

- **Site Zero** (abandoned experimental research facility):
  - 27 × 22 grid of 16-stud cells, built by reusing the mine shell builder with concrete styles.
  - Contents: damaged laboratories, two security checkpoints, three destroyed chambers, a central reactor hall with neon rings and coolant pipes, records room, debris, ten wall notes and three hidden passages behind false wall panels (marked by a vent grille).
  - Lighting: 12 red emergency lamps (every third flickers) and 6 ceiling strips. Total **381 parts, 22 lights, none casting shadows**.
  - Reached by a "Service elevator" in the hub's west corner. A safe entry and extraction checkpoint surrounds the lift; anomalies never enter it.
  - **Access** (checked on the server at the lift and by the 1 s sweep): rank 5, 6 discovered species, Advanced Scanner and Reinforced Containment. `ZoneAccess` gained `Upgrades`, reported as missing equipment.
  - Residents: Watcher (labs), Void (reactor), Shade (corridors), Mimic (checkpoints), plus the two new species.
- **CTU-009 The Eclipse** (Legendary, Site Zero only, reactor and chamber spawn points):
  - An original floating dark disc inside a burning corona ring, with a halo and orbiting motes.
  - **Blackouts:** a 1.2 s warning (the corona fades, "BLACKOUT INCOMING"), then a 26-stud blackout. Lights inside the radius go out for 6 s on clients, the view dims, and capture scanners in range are disrupted for 2.5 s. Every 16 s in the wild, every 14 s during a breach.
  - **Flare:** the only damaging attack. Within 12 studs it winds up for 1.6 s over a ring (radius 13), then flares. Damage applies only during a breach.
  - Needs the Advanced Scanner (10 s channel within 26 studs). Storage needs **Backup Power**. Maintenance: **energy recalibration** at the new Energy Console in front of each cell. Income **2,500 CR/min**.
- **CTU-010 The Unknown** (Mythic, Site Zero only, sealed and reactor spawn points):
  - An original reality-distorting creature: a dark core in a flickering rim, surrounded by drifting, glitching fragments.
  - **Three attack patterns**, each telegraphed and avoidable, never the same twice in a row:
    - **Rift:** a circle (radius 8) opens under the target after 1.5 s.
    - **Fold:** 3 lanes (6 wide, 34 long) from its body, the first aimed at the target, after 1.4 s.
    - **Collapse:** a circle (radius 13) around itself after 1.7 s, offered only when someone is close; afterwards it slips a few studs (never while held).
  - The strike always copies the announced shape exactly, so what the warning shows is what hits.
  - **Spawn conditions** (configurable): Mythic weight 0.3, then a 25 % `Chance` roll, at least 150 studs deep, at least one player in Site Zero (`MinZonePlayers`), one at a time, 30 min respawn cooldown.
  - Needs the Advanced Scanner (12 s channel, it holds still while being captured). Storage needs **Reinforced Containment and Backup Power**. Income **5,000 CR/min**.
  - **Multi-stage maintenance:** Stage 1 integrity check (Integrity Panel), Stage 2 energy recalibration (Energy Console), Stage 3 seal 3 reality tears. Stages must be done in order ("STAGE i OF 3"), and only the last seal maintains the chamber.
  - No server-wide emergencies (as briefed).
- **Integration:**
  - Contracts (once each): Abandoned Science (enter Site Zero, 1,500 CR), Total Eclipse (discover the Eclipse, 2,500), Catching the Dark (capture the Eclipse, 6,000), Legendary Custody (contain any Legendary, 5,000), Unknown Quantity (discover the Unknown, 5,000), Contain the Unknown (contain any Mythic, 10,000).
  - Archive entries with care instructions, animations (client poses), sounds (shipped Roblox sounds, re-pitched) and the blackout sound.
  - Saved profiles: CTU-009/010 are ordinary inventory and chamber entries and reconcile like every species (tested).
  - **No existing price changed.** Beginner zones, beginner pools and the tutorial are untouched (tested).
- **Shared systems:**
  - `AttackShapes` (circles and lanes) is used by the server for hits and disruption, and by the client to draw warnings.
  - Ordered maintenance steps live in `ContainmentManager`.
  - Lift arrivals are defined per zone.
  - Spawn conditions gained `Chance` and `MinZonePlayers`.
- **Fixes found along the way:**
  - **Hollow Mines wall notes** hung on the opposite wall for north/south walls (`MineBuilder.WALL_DIRS` had N and S swapped). Fixed, so mine notes moved to the intended wall.
  - **Studio play-test found three bugs, all fixed with regression tests:**
    - The last reality-tear seal was refused as "Move closer to the chamber": the range check knew crystals and cracks but not tears. Fixed with `ChamberLayout.isMark`.
    - An escaped Eclipse could never be recaptured alone. Breach blackouts every 10 s left only about 8 s of working scanner, and each 3 s disruption also dropped shared recapture progress, which is kept for only 3 s. The breach cooldown is now 14 s and scanner disruption 2.5 s, so a blackout pauses a recapture instead of resetting it.
- **Decisions:** ARCHITECTURE.md decision log #77–#84.

**High-tier economy (inflation review)**

| | Echo | Colossus | Eclipse | Unknown |
| --- | --- | --- | --- | --- |
| Income | 750/min | 1,000/min | 2,500/min | 5,000/min |
| Gate | rank 3 zone + Advanced Scanner | + Reinforced | rank 5 zone + Reinforced + Backup Power | same + 25 % roll, 30 min cooldown |

- **Cost to reach them:** rank 5 (3,500 XP), 6 species, Advanced Scanner 15,000, Reinforced Containment 3,500 and Backup Power 7,500, about 26,000 CR of upgrades. A new player is many hours away.
- **How rare they are:**
  - A Legendary is about 1 % of Site Zero spawns, one at a time, 10 min respawn cooldown.
  - A Mythic is 0.3 % of spawns × 25 %, about 1 in 1,300 spawn rolls, with a 30 min cooldown.
- **Income limits:** income accrues only while the chamber is contained and stable. The Unknown's three-stage maintenance (every 3.5–5 min) and the Eclipse's recalibration need presence; offline, nothing accrues (Phase 6 rules).
- **Risk:** a single Unknown doubles the best previous income source, and an owner with one of each earns 7,500 CR/min, enough to buy any existing upgrade within minutes. That is acceptable at this point because nothing costs more than 15,000 CR yet, but credits will pile up with nothing to spend them on.
- **Decision:** no prices changed (as briefed). This is logged as KNOWN_ISSUES #50 for a balance pass before release: new sinks, or high-tier income scaled by maintenance quality.

**Tested**

- `stylua src tests` and `selene src` (0 warnings, 0 errors) pass; `rojo build` passes.
- `lune run tests/run`: **344 passed, 0 failed** (300 before).
  - 42 new tests in `phase7c.spec`: facility headroom, Site Zero layout and budget, hidden passages, safe zone, access, elevator, attack shapes, Eclipse, Unknown, containment, integration, plus the regressions above.
- **Changed existing tests (2):**
  - `anomalies7a.spec`: Site Zero access now answers "Requirements" instead of "NotBuilt" (renamed, and it now checks that each zone's upgrade requirements exist).
  - `anomaly.spec`: the spawn-tag test includes Site Zero's tags, because existing species now also spawn there.
- **Studio, single player (<player>, in-memory store), no project errors:**
  - **Access:**
    - A rank-1 player at the service elevator was denied, listing all four missing requirements.
    - After qualifying (upgrades bought only at the facility; elsewhere refused with NotAtFacility), the player rode down; "Abandoned Science +1,500" paid.
    - The reactor hall, emergency lamps and the existing species spawned naturally.
  - **Eclipse:**
    - Spawned at SZ07 and discovered ("Total Eclipse +2,500").
    - Two blackouts observed: lights out, dimmed view, "BLACKOUT - SCANNERS DOWN".
    - Captured with the Advanced Scanner ("Catching the Dark +6,000").
    - Storage was refused with NeedsBackupPower, then accepted; "Legendary Custody +5,000".
    - Energy recalibration: "Chamber A stabilised".
    - **Breach:** alarm, blackout inside the facility, flare damage. After the fix it was recaptured alone in about 16 s, with the blackout pausing the recapture.
  - **Unknown:**
    - Stored ("Unknown Quantity +5,000", "Contain the Unknown +10,000").
    - Maintenance went "STAGE 1 OF 3" → "STAGE 2 OF 3" → three tears, "SEALED (n LEFT)" → "Chamber B stabilised" (after the fix).
    - **Breach:** "Caught in the fold" (−18), "Rift opening under you" and scanner disruption.
    - A player standing still dies; a player sidestepping each telegraph recaptured it in about 19 s with no damage (2 dodges).
  - **Reduce Motion:** turned on in Settings during an Eclipse breach. There is no camera shake, poses are damped and the Unknown's glitch and rim flicker are off. No errors.
  - **Performance:** Site Zero 381 parts / 22 lights (0 shadows); its hub elevator 31 parts; the whole workspace 6,191 parts during play. Clients disable Site Zero lights while outside it (enclosed zone).
- **Studio, two clients (Server & Clients):**
  - The unqualified Player2, moved into Site Zero, was returned to the hub within a second by the server sweep, twice. The qualified Player1 stayed.
  - Player2's capture of the Eclipse was refused with ScannerTooWeak, while Player1's capture started.
  - Player1's capture was interrupted by a flare after drifting within 12 studs, as designed.
  - The only client errors were Roblox CoreGui ones (KNOWN_ISSUES #20).

**Not tested:**
- Live DataStore, two live servers and the two-player tutorial (release blockers #32–#34, unchanged).
- A natural Unknown spawn: it is extremely rare by design, so it was spawned and given with the debug hooks.
- A two-player co-operative recapture of the new species (covered by recapture unit tests).
- Phone profiling (#9, #39, #49).

**Open:** KNOWN_ISSUES #32–#34 (release blockers), #37–#41, #43, #44, #46, #47–#52 (#45 resolved by the facility trim). Phase 7D and monetisation were not started.

## 2026-12-09 — Phase 7B completed: Echo breaches, CTU-008 The Colossus, mine contracts

The final part of the Phase 7B brief arrived and was received in full, including its closing line ("END OF BRIEF"). It was compared item by item with the code; KNOWN_ISSUES #42 is resolved.

**Done**

- **The Echo finished:**
  - Research income is now **750 CR/min** (it was 800).
  - During a breach the escaped Echo projects a false signal near itself every `DecoyInterval`, inside the breach area, so they look real.
  - False signals can never be captured (`FalseSignal` refusal, "FALSE SIGNAL: THERE IS NOTHING THERE TO CAPTURE"), never discovered, and never pay credits or add inventory items. They fade after their lifetime.
  - An escaped Echo stays revealed and never hides again.
- **CTU-008 The Colossus** (Epic, Danger 5, Hollow Mines only, cavern spawn points, 1,000 CR/min):
  - **Model and sounds:** a large original stone creature built from 18 parts, with glowing orange seams, core and brow. It has its own wind-up, slam and footstep sounds (shipped sounds, re-pitched).
  - **Movement and slam:** it moves slowly. When a player comes within 13 studs it raises both arms for **1.8 s**; a ring and a growing fill disc on the ground show exactly where it will land ("GROUND SLAM - GET OUT OF THE RING"). The slam centre is fixed when the wind-up starts.
  - **Slam effects:** in the wild, the slam disrupts capture equipment within 15 studs and knocks players back. Escaped, it covers 17 studs and deals 20 damage. Leaving the ring needs 15 studs of walking in 1.8 s (normal walk speed covers about 29), so every slam can be avoided. The camera shakes unless Reduce Motion is on.
  - **Capture:** needs the Advanced Scanner; a 9 s channel within 24 studs. It holds still while being captured, but anyone inside the ring when a slam lands is disrupted. The intended way is to capture from outside the 13-stud trigger.
  - **Storage:** refused with "This anomaly needs Reinforced Containment (facility upgrade)" until the facility owns Reinforced Containment (`ContainmentManager.Store` → `NeedsReinforced`).
  - **Maintenance (Integrity):** a new **Integrity Panel** console stands in front of every cell. When the need starts, the panel turns red. "Run integrity check" (hold F, 2.5 s) marks **2 glowing structural cracks** in the chamber, and each is repaired with hold E, 2 s. Only the last repair maintains the chamber.
  - **Saving and archive:** it is saved, listed in the archive and has income like every species (definition-driven).
- **Contracts** (each pays once per profile; saved):
  - Into the Dark: enter the mines, 500 CR.
  - Which One Is Real: discover the Echo, 1,200 CR.
  - Moving Mountains: capture the Colossus, 3,000 CR.
  - Epic Custody: contain any Epic anomaly, 2,500 CR.
  - Specialist Upkeep: 3 maintenance tasks on Epic anomalies, 1,500 CR.
  - Contracts can now filter by anomaly `Rarity` and by `Zone` (new `EnteredZone` event from the lift).
- **Advanced Scanner review:** no prices changed (Advanced Scanner 15,000, Reinforced Containment 3,500). Into the Dark and Which One Is Real (1,700 CR) can both be earned before owning the Advanced Scanner, so the mines now help pay for it.
- **Performance:**
  - The mine is down from 840 to **810 parts** (rail sleepers every 8 studs, fewer loose rocks). It keeps its 40 lights, none casting shadows.
  - Clients switch the mine's lights off while their player is not in the mine (`ZoneInfo.Enclosed`), so hub players render none of them.
  - The integrity console is one part per chamber; a base facility is 339 parts (budget 340).
- **Mobile and accessibility:** every interaction is a proximity prompt (tappable), and slam warnings are toasts plus ground rings. Reduce Motion removes the camera shake and keeps the wind-up readable.
- **Polish:** crack repairs say "REPAIRED (n LEFT)" instead of "REMOVED".
- **Decisions:** ARCHITECTURE.md decision log #69–#76.

**Tested**

- `stylua src tests`, `selene src` (0 warnings, 0 errors), `rojo build`: pass.
- `lune run tests/run`: **300 passed, 0 failed** (271 before, all unchanged). 29 new tests are in `colossus.spec`: slams, avoidability, breach tuning, reinforced storage, the integrity flow, Echo breach signals, contracts, save and load, unchanged prices, and light switching.
- **Studio, single player (<player>, memory store):**
  - Clean boot with no project errors.
  - Rode the real lift down, and "Into the Dark +500 CR" paid once.
  - **Colossus attacks:** spawned at HM07. Alerted → Hostile, then a wind-up with radius 15 over 1.8 s, followed by the slam 2.1 s later.
    - Standing in the ring: "HIT BY THE SLAM" and "EQUIPMENT DISRUPTED".
    - Walking away at wind-up start from 5 studs: 22 studs out at impact, no hit.
    - The raised-arm wind-up and the ring were visible from the front.
  - **Capture:** first refused "NoScanner" (not equipped). With the scanner equipped, from 20 studs: "CTU-008 THE COLOSSUS / EPIC / CAPTURING", captured in 6.3 s (Advanced Scanner), and "Moving Mountains +3,000 CR" paid once.
  - **Storage:** refused with the Reinforced Containment message. After buying Reinforced Containment it was stored in 1:A; "Epic Custody +2,500" paid; income showed +1,000/min.
  - **Maintenance:** "needs structural integrity check" with a red panel. Hold F → "2 cracks marked". Two hold-E repairs → "STABILISED (73 %)".
  - **Breach:** alarm and red frame; slams at radius 17 hit for 20 damage (health 100 → 80 → 65 → 51). Recapture was refused through a wall (line of sight), then succeeded from 19 studs; "HelpRecapture +600".
  - **Echo breach:** the escaped Echo projected false signals marked as escaped. Capturing one was refused with "FALSE SIGNAL". Credits grew only by passive income during that time (+79 CR in ≈5 s) and no item was added. Epic Custody did not pay a second time for the Echo.
- **Studio, two clients (Server & Clients):**
  - Player1 inside the ring: capture "Disrupted". Player2 at 20 studs was not affected.
  - Once Player1 left, the Colossus chased Player2, the nearest player.
  - Player2 captured it from range right after a slam. Only Player2 got Moving Mountains (+3,000); Player1's balance was unchanged.
- **Changed tests:** none. The 340-part facility budget is kept by making the console a single part.

**Not tested:** live DataStore and two servers (release blockers #32–#34, unchanged); phone profiling of the mine (#39); the Colossus ring as seen from the second client's screen (the server logs confirmed which player was hit).

**Open:** KNOWN_ISSUES #32–#34 (release blockers), #37–#41, #43–#46. Phase 7C has not been started.

## 2026-12-08 — Phase 7B: The Hollow Mines and CTU-007 The Echo

**Done**

- **Phase 7A follow-ups:**
  - **Breach alarm fixed:** the old `electronicpingshort.wav` no longer ships with Roblox. The alarm is now a client beep pattern (`AnomalyAudio.Alarm`, `rbxasset://sounds/volume_slider.ogg` re-pitched, a file that ships with the client) played by `AmbienceController` near a breached facility. There is also a visual fallback: a red "CONTAINMENT BREACH - ALARM" screen frame, so the alarm still reads with the sound off. The server only sets the `Alarm` attribute.
  - Shade lighting panel and Mimic identity scanner clicked live (see Tested).
  - **Debug hooks:** every `CTU_*Debug` hook is created only behind `if not DebugAccess.enabled() then return` and parented to ServerStorage. A new test scans the server source and fails if a hook is added without the guard.
- **The Hollow Mines** (`World/MineLayout`, `World/MineBuilder`):
  - A grid-built mine reached by a lift: an industrial headframe on the hub sends players to a safe entrance and extraction checkpoint.
  - Timber-braced tunnels with rails and lamps, a large central cavern with a great crystal formation and four work-light towers, abandoned machinery (a flywheel, ore carts, a drill), and a research station.
  - Notes on the walls tell what happened to the last survey team. Spawn points HM01–HM13 are hidden in side galleries.
  - Merged geometry: 840 parts, 40 lights, none casting shadows (the test budget is 1,200 parts and 48 lights). Darker ambient lighting in the mine (`ZoneInfo`). `LayoutValidator.checkMine` checks the mine every time it is built.
- **Zone access enforced** (`ZoneService`, Priority 88):
  - The lift panels have prompts. The server checks the player is alive, within 14 studs and off cooldown, and then checks `ZoneAccess`: Field Investigator (rank 3), 3 discovered species and the Improved Scanner.
  - When access is refused, the toast lists exactly what is still missing.
  - A 1 s sweep returns anyone in the mine without access (for example a teleport exploit) to the hub. The Research terminal uses the same wording (`ZoneAccess.describe`).
- **CTU-007 The Echo** (Epic, 800 CR/min, Hollow Mines only):
  - A floating spectral figure inside a hexagonal ring. While unverified, the scanner shows "UNVERIFIED SIGNAL", and it projects up to 2 false signals (decoys) at other hidden spawn points that call out with directional sound.
  - Scanning a decoy for 2 s dissolves it ("FALSE SIGNAL"). Scanning the real Echo verifies it, and that collapses all of its decoys.
  - Capture needs the Advanced Scanner and the Echo must be verified first.
  - Contained, it needs a **sound-dampened** chamber: its need is **Acoustics** (recalibrate the sound suppressor). While the need is active it keeps calling out.
  - Contract "Silence" (4,000 CR).
- The Blob, Watcher, Shade and Shard also live in the mines, with their own tags. `AnomalyService` now runs every zone with its own spawn points and limits.
- Studio-only `CTU_ResearchDebug` (`Discover`, `AddXp`, `Zones`) and `CTU_EconomyDebug` `Buy` for testing access.
- Decisions: ARCHITECTURE.md decision log #61–#68.

**Tested**

- `stylua src tests`, `selene src`, `rojo build`: pass.
- `lune run tests/run`: **271 passed, 0 failed** (238 before; 11 new in `mines.spec`, 22 new in `phase7b.spec`).
- **Changed tests** (generalised, none removed):
  - `anomalies7a.spec`: the "zone not built" check now uses Site Zero instead of The Hollow Mines.
  - `anomalies7a.spec`: "every species can spawn in Blackwood" became "every species can spawn in at least one built zone", which builds the mine.
  - `anomaly.spec`: the spawn-tag check is now per zone and uses `MineLayout`.
- **Studio (<player>, memory store):**
  - Clean boot: "zones Blackwood 14 points, HollowMines 13 points", 2 lift panels. No errors from project scripts.
  - A fresh player was refused at the lift with all three missing requirements listed. At rank 3 with 3 discoveries, only the Improved Scanner was listed. After buying it (2,750 → 1,250 CR) the lift took the player down to the checkpoint.
  - The Echo projected 2 decoys at different points. Scanning one showed "FALSE SIGNAL" and the server logged that it was exposed by a scanner. Scanning the real one showed "CTU-007 THE ECHO / EPIC", collapsed both false signals, and discovered CTU-007.
  - Chamber A (Echo) "NEEDS SUPPRESSOR RECALIBRATION" → hold F → "STABILISED (64 %)". Chamber B (Shade) repair lighting → 73 %. Chamber C (Mimic) disguised until "Verify identity" → 77 %.
  - Breach of the Echo chamber: toast, red alarm frame, and one alarm sound playing.
  - **Two clients (Server & Clients):** the sweep kept the qualified Player1 in the mine and returned the unqualified Player2 to the hub.

**Not tested:** live DataStore, two servers and the full multiplayer tutorial (release blockers #32–#34, still open); mine performance on a phone.

**Open:** KNOWN_ISSUES #32–#34 (release blockers), #37–#42. The Phase 7B brief arrived cut off partway through the Echo's containment section ("maintenance is recalibrating a sound suppressor"). Everything after that point was not available, so tests, documentation and release steps followed the earlier phases.

## 2026-12-08 — Phase 7A: anomaly expansion, zone access, archive statistics

**Done**

- **Anomaly framework:** six rarity tiers (Common → Mythic, with order, colour and label). Spawn weight is per tier and shared by the species in it, so adding a species never changes how often a tier appears. Per-species spawn rules on spawn points: `MaxLight`, `MinLight`, `MinDepth` (points now carry `Light`, from the nearest lamp, and `Depth`, distance into the zone). Capture gates: `ScannerTier` (wild captures only; anyone may help recapture) and `RequiresReveal`. Every definition has archive containment `Instructions`. The header of `AnomalyDefinitions` lists the steps to add a species; no gameplay code is copied per species.
- **CTU-004 The Shade** (Uncommon, 120 CR/min): smoke figure that keeps to the dark, creeps up to about 14 studs behind players and retreats fast when a scanner lamp (new SpotLight on the scanner) is on it. Spawns only at dark points. Contained, its chamber lights fail when neglected: need **Lighting** (repair panel).
- **CTU-005 The Shard** (Rare, 300 CR/min): glass quadruped with a pulsing core; grows up to 3 crystal clusters while calm (scenery, removed after 45 s), fires splinter pulses when close. Spawns deep in the zone. Needs the Improved Scanner. Contained, it grows 3 crystals in the chamber: each can be removed once, and only the last removal maintains the chamber (pure `CrystalGrowths` tracker; never gives items or rewards).
- **CTU-006 The Mimic** (Rare, 450 CR/min): looks like a generic facility worker (no name, no text, no chat, never a player's appearance) with small wrong details: over-long sleeves that sway, a head that turns too far, footsteps when it stands still. Scanners show "UNIDENTIFIED // STAFF SIGNAL"; 2.5 s of continuous scanning reveals the true form, which flees and blinks. It re-disguises after 75 s alone. Cannot be captured or discovered while disguised; needs the Improved Scanner. Contained, it puts the disguise back on when it needs **Verification** (identity scanner).
- **Models and animation:** original stylised builders with jointed parts (Motor6D). New client `AnomalyAnimationController` animates every species locally (Blob wobble, Watcher head scans and twitches, Void halo spin, Shade drift, Shard core pulse and stepping legs, Mimic clues and true-form arms); only within 140 studs; Reduce Motion makes it smaller and slower and removes twitches. Contained display models now anchor only their root so they animate too.
- **Audio:** `Shared/Anomalies/AnomalyAudio`, a per-species sound table using only sound files that ship with Roblox (re-pitched). Pulse rings now take the anomaly's colour.
- **Zone access:** `Shared/ZoneAccess` with rank, discoveries and equipment requirements. Blackwood is open to everyone; The Hollow Mines (rank 3, 4 discoveries, Improved Scanner) and Site Zero (rank 5, 6 discoveries, Advanced Scanner) are defined but **not built**. The Research tab lists them as OPEN / LOCKED / NOT YET SURVEYED with what is missing.
- **Archive:** numbered containment instructions; FIELD DATA (habitat, encounters, captured, contained, first sighted, required scanner); classified entries show rarity and a redacted habitat. Statistics are saved (`Research.Stats`, additive; schema stays Version 1, unknown species dropped and counters clamped on load).
- **Balance:** rarer species pay more, take longer to capture and drain faster in containment; Blob, Watcher and Void keep their income; beginners need no scanner upgrade (Blob, Watcher, Shade). New contracts: Lights Out, Cut Glass, Not One of Us.
- **Release preparation:** `docs/RELEASE_TESTING.md` (private development place, DEV/PROD isolation, live persistence, cross-server lock and multiplayer tutorial test plans). Release blockers KNOWN_ISSUES #32–#34. Nothing was published; `ProductionPlaceIds` stays empty.
- Studio-only `CTU_AnomalyDebug` hook (`Spawn`, `List`).
- Decisions: ARCHITECTURE.md decision log #51–#60.

**Tested**

- `stylua src tests`, `selene src` (0 errors, 0 warnings), `rojo build`: pass.
- `lune run tests/run`: **238 passed, 0 failed** (210 before; 25 new in `anomalies7a.spec`, 3 new model tests generated per definition). One existing test in `containment.spec` was generalised (it listed the three original requirement keys; it now checks every definition), not removed.
- Built-zone spawn eligibility (printed by the tests): Shade 7 points, Shard 3, Mimic 2.
- **Studio single player (<player>, memory store):**
  - Mimic at an outpost: shown as a staff member, scanner "UNIDENTIFIED // STAFF SIGNAL – ANALYSING 82 %", then revealed as CTU-006, "Not One of Us" +900 CR, fled; re-disguised later when left alone.
  - Shard: discovered; capture refused on the server with `ScannerTooWeak`; grew 2 crystals once the player moved away.
  - Shade: lingered 14 studs behind the player; when the scanner lamp was turned on it, it retreated to 47 studs within 2.5 s.
  - Chamber A with a Shard: "Cut Glass" +1800 CR; need started → 3 crystals; held E on each: "2 LEFT", "1 LEFT", then "CHAMBER A STABILISED (74 %)".
  - Chamber B with a Mimic: shown in true form, disguise back on while "THE MIMIC NEEDS IDENTITY VERIFICATION".
  - Animation: Shard joint transforms change frame to frame on the client. No errors from project scripts.

**Not tested:** live DataStore, two servers, two players (release blockers #32–#34); Shade Lighting repair and Mimic verification devices were not clicked live (same code path as the existing devices, unit-tested); no phone profiling.

**Open:** KNOWN_ISSUES #32–#38. The Phase 7A brief arrived cut off in section 7 (visual/audio); the rest of that section was not available.

## 2026-12-08 — Phase 6: saved progress, UI framework and onboarding

**Done**

- **DataService** (Priority 90): one profile per player in a DataStore (`CTU_Players_DEV_v1` in Studio and test places, `CTU_Players_PROD_v1` only for place ids listed in `DataConfig.ProductionPlaceIds`; an unpublished place falls back to an in-memory store). Versioned schema (`ProfileSchema`, Version 1) with migrations and reconciliation: unknown fields dropped, missing ones defaulted, every value clamped and checked against the catalog (anomaly ids, upgrade ids, contracts, capacity).
- **Protection:** session lock in the record (`Lock` = session id + time; stale after 600 s), held through `UpdateAsync`; a second server waits and retries, then the load fails safely. Requests retry with exponential backoff (1→16 s, 5 attempts) and wait for request budget. Autosave every 120 s (spread across players), save on leave, `BindToClose` saves everyone (25 s). Losing the lock kicks the player instead of overwriting newer data. A failed load never gives a fresh profile: the player sees **RETRY / LEAVE** and nothing is saved for them.
- **What is saved:** credits (balance, earned, spent, once-ids), owned upgrades, XP, discoveries, contained species, contract progress, inventory items (uids kept), chambers by slot, tutorial step, settings. **No plot number**: the facility is rebuilt on whichever plot is free.
- **Offline containment (`OfflineRules`):** no decay and no income while away; contained anomalies come back with exactly the saved stability and need, plus the usual return grace. An anomaly that was breached when the owner left comes back in its chamber in a **recovery state** (35 % stability, need active), with no XP, contract progress or credits, so leaving during a breach is never better than recapturing (70 %).
- **TutorialService** (Priority 95): 10 server-checked steps (facility, scanner, zone, discover, capture, return, store, income, maintain, shop), saved, skippable with a confirmation, restartable from Settings, per player (works with several players).
- **UI framework** (`Ui/Theme`, `Ui/Components`): charcoal and metal panels, amber accents, white text, red only for danger; buttons, chips, tabs, lists, progress bars, windows and confirmation dialogs; 40 px touch targets; UIScale from the viewport (0.7–1) times the HudScale setting; Reduce motion turns tweens off.
- **HUD:** status card at the top right (credits, income/min, rank, XP bar, cells), menu buttons TERMINAL [T], CELLS [B], CONTROL [C], SETTINGS; objective card at the top left (tutorial step or next contract); up to three warnings. The centre of the screen stays clear.
- **Windows:** FACILITY TERMINAL (Shop with details, requirements, funds and confirmation from 5,000 CR; Contracts; Archive with a 3D preview and CLASSIFIED entries for undiscovered species; Research); CONTAINMENT CELLS (list and detail); CONTAINMENT CONTROL dashboard updated in place with an emergency strip and LOCATE DEVICE; Settings; loading and failed-load overlay.
- **Performance pass:** parts under 1.5 studs no longer cast shadows; only the first ceiling fixture in a room and every third hub street lamp cast shadows. Shadow-casting lights: hub 22 → 7, facility 13 → 6. Dashboard and shop rows update in place instead of being rebuilt (KNOWN_ISSUES #26 closed). New budgets in `world.spec`.
- Decisions: ARCHITECTURE.md decision log #41–#50.

**Fixed during Studio verification**

- A debug profile reload put the player back on the same plot; `FacilityService:DebugReassign` now holds the old plot while assigning, so reconstruction is always tested on a different plot.
- After that reload the character spawned at HQ ("Character appeared near HQ instead of facility 2"); the reload now respawns through `SpawnService:Respawn`, which places the character at the facility.

**Tested**

- `stylua src tests`, `selene src` (0 errors, 0 warnings), `rojo build`: pass.
- `lune run tests/run`: **210 passed, 0 failed** (168 before; 42 new in `data.spec`: schema defaults, migration, reconciliation and clamping, mock-DataStore load/save/release, session locking, stale locks, lock loss, retries and failed loads, saved progress round trips, offline containment and breach recovery, tutorial steps, skip and restart).
- **Studio single player (in-memory DEV store):** 30,000 CR granted, a Blob and a Watcher given, the Blob stored in chamber A (stability set to 63.2). ImprovedScanner and Chamber C bought through the terminal (1:C built); HUD scale 1.1 applied. Debug reload: profile saved and released, facility 1 cleared, **facility 2** assigned, chamber 2:C rebuilt, chamber A restored, profile loaded (19,017 CR, 1 item, both upgrades, tutorial step 2, settings kept), character placed at facility 2. Shutdown path: "saved (released)" and "BindToClose completed".

**Open:** KNOWN_ISSUES #28–#31.

## 2026-12-07 — Phase 5: research economy and facility upgrades

**Phase 4 finalization (verified live in Studio, no debug acceleration)**

- **Natural containment timing.** A Blob (A) and a Watcher (B) were stored at 19:53:35 and left alone: first Blob need ≈ 4 min after storing, Warning ≈ 8.2 min, Critical ≈ 10.5 min, breach at 20:05:52 (12 min 17 s). KNOWN_ISSUES #22 closed.
- **Watcher surveillance maintenance.** At 19:59:30 the surveillance panel was serviced by holding F for 2.5 s: "CHAMBER B STABILISED" and the screen returned to normal. The Watcher breached at 20:10:25 when no longer serviced.
- **Watcher damage.** While on screen (observed) the escaped Watcher stayed frozen next to the player; with the camera turned away it hit once for 15 (health 100 → 85 at 20:12:30), and health then regenerated. KNOWN_ISSUES #21 closed.
- **Bug fixed:** the control-room console prompt had `RequiresLineOfSight = false`, so it reached through the wall and hid chamber B's F-key maintenance prompts (Roblox shows one prompt per key). Now true; verified live.
- **Debug tools** are behind one gate, `Util/DebugAccess` (`IsStudio` and `Config.DEBUG`); hooks are BindableFunctions in ServerStorage; no remote carries debug commands. Covered by `tests/specs/debug.spec.luau`.
- Phase 4 was confirmed pushed (`c88409d`, main up to date with origin).

**Done**

- **EconomyService** (Priority 80): Research Credits, 500 to start; every change through the pure `Ledger` (positive whole amounts, no negatives, once-ids against duplicate rewards, 50-entry log). Session only.
- **Income** every 5 s: Blob 60, Watcher 150, Void 350 CR/min × stability / 100; 0 for empty, breached or escaped. Shown on the HUD, the dashboard (per chamber and total) and the RESEARCH tab.
- **ResearchService** (Priority 85): server-validated scanner discoveries (`ScanDiscover`: exists, ≤ 80 studs, line of sight), capture and storing also count; XP and six ranks; six contracts with anti-farming rules (unique uids, once-ids, continuous secure streak, helpers-only recapture reward).
- **Upgrades** (`PurchaseUpgrade`, only inside your own facility): Improved/Advanced Scanner (capture time × 0.85 / × 0.70, best one applies, scanner stripe recoloured), Inventory Expansion (8 cells), Reinforced Containment (decay × 0.75, braces and hazard headers), Automatic Feeder (Blob needs 1.65× rarer, feeder boxes), Backup Power (disruptions × 0.4, Void drain × 0.75, generator in the equipment room), Chambers C (10,000) and D (25,000, needs C) built in the rear expansion bay with dashboard, maintenance, breach and recapture support.
- **UI:** HUD (credits with count-up, +income/min, rank, XP bar, SHOP/RESEARCH buttons); research terminal panel with EQUIPMENT, FACILITY, CONTRACTS, ARCHIVE, RESEARCH tabs, scaled for desktop and phones; Shop terminal (equipment room) and Research console (research room) prompts for the owner; toasts for purchases, refusals, contracts, ranks and discoveries. Dashboard became a scrolling grid for up to four chambers.
- All balance in `Shared/Economy/EconomyConfig`. No Robux, passes, products or premium currency.
- Decisions: ARCHITECTURE.md decision log #31–#40.

**Fixed during Studio verification**

- Storing a species now also marks it discovered (the archive showed stored anomalies as undiscovered when they had been given rather than captured).
- The scanner readout drew over the research terminal; full-screen panels now sit above HUD widgets (ZIndex 5) and toasts above both (10).

**Tested**

- `stylua --check src tests`: pass. `selene src`: 0 errors, 0 warnings. `rojo build`: pass.
- `lune run tests/run`: **168 passed, 0 failed** (130 before; 38 new: ledger transactions, insufficient funds, invalid and duplicate purchases, income and stability scaling, no income when breached/empty, scanner no-stacking, inventory expansion, chambers C/D and removal, contract progress and duplicate rewards, anti-farming, ranks, discoveries, disconnect cleanup, debug gating, expansion layout, upgraded-facility budget). Upgraded facility: 451 parts, 29 lights (budget 520).
- Balance simulation (real rules, scripted beginner): first upgrade (1,500 CR) after **11.9 min**.
- **Studio single player:** HUD 500 CR / RESEARCH ASSISTANT; storing a Blob and a Void completed *Null Containment* (+1,500) and promoted to Junior Researcher; income 410 CR/min, server paid 34–35 CR every 5 s. Advanced Scanner refused with "NOT ENOUGH RESEARCH CREDITS"; Improved Scanner, Inventory Expansion (CELLS 0/8), Advanced Scanner and all five facility upgrades bought through the panel; `Built expansion chamber 1:C` / `1:D`; a Blob stored in C raised income to 470 CR/min; dashboard showed four cards (A +60, B +350, C +60, D empty); chamber C shown with sign, cell and reinforcement braces. Contracts, archive and research tabs rendered. Fresh session: "NEED 1,000" labels, Improved Scanner bought at the shop terminal; a wild Blob capture took 2.65 s (base 3 s; 2.55 s + tick granularity); aiming at the Watcher completed *Eyes in the Dark* (+250); storing an unscanned Void unlocked its archive entry.
- **Studio multiplayer (Server & Clients, 2 players):** Player2 standing in facility 01 fired `PurchaseUpgrade` from its client: `ThirdChamber` and `ImprovedScanner` refused `NotAtFacility`, `Robux` refused `UnknownUpgrade`, a number argument rejected by validation. At home: `FourthChamber` refused `RequiresUpgrade`, `ThirdChamber` built 2:C only (facility 01 unchanged), a repeat refused `AlreadyOwned`. Player1 storing into Player2's chamber C refused `NotOwner`; Player2 stored a Watcher there (+150 CR/min on its HUD). Player2 left: `left with 40800 CR (session only, not saved)`, chamber cleared, facility released, chamber C and the Upgrades attribute removed. No project errors.

**Estimated beginner progression:** first upgrade ≈ 12 min; Inventory Expansion and Reinforced Containment within ≈ 30–40 min; all upgrades (70,000 CR) ≈ 2–3 h of active play in one session.

**Open:** KNOWN_ISSUES #14 (session only), #24–#27.

## 2026-12-07 — Phase 4: containment, stability and breaches

**Done**

- **ContainmentService** (server-authoritative): two chambers per facility with transfer terminal, three maintenance devices, glass cell, camera and signs. Store from the capture inventory (chooser when several are held), view the contained anomaly and its status, retrieve at Stable or better. Owner, distance, inventory and state are checked on the server; visitors are refused and do not see the prompts. Uids are unique and cannot be stored twice.
- **Stability** 0–100 with configurable bands (Secure 76+, Stable 51+, Warning 26+, Critical 1+, Breach 0), per-type maintenance needs and decay, recovery when serviced, warnings at need/Warning/Critical, ≥60 s at Critical before a breach, reduced decay and no breach while the owner is away, 60 s grace on return.
- **Maintenance:** Blob feeding hatch (harmless manifestations at Critical), Watcher surveillance panel, Void power stabilizer.
- **Dashboard** in the control room (console prompt, CONTROL button, C key), sized for desktop and mobile.
- **BreachService:** alarm and strobing lights, broken cell with shards, escape with the same uid bounded to the facility, alerts to owner and nearby players, recapture objective, max 4 escaped, owner-left policy (Remove / Wild).
- **Emergency recapture:** 1.6× longer channel, cooperative shared progress, returns to the owner's chamber at 70 %, no rewards.
- **Damage** (`DamageRules`): Blob 0, Watcher 15 when unobserved, Void 10 per pulse; cooldowns, 8 s spawn protection, safe areas (HQ, spawn pads, zone checkpoint, facility spawns).
- `ContainmentGlass` switched from Glass material to SmoothPlastic (transparent parts are not drawn behind Glass material, which hid the contained Blob). Facility budget raised 310 → 340 parts (facility now 323).
- Config, rules and decisions: ARCHITECTURE.md "Containment and breaches" and decision log #24–#30.

**Tested**

- `stylua --check src tests`: pass. `selene src`: 0 errors, 0 warnings. `rojo build`: pass.
- `lune run tests/run`: **130 passed, 0 failed** (103 before, 27 new: containment, damage, recapture, chamber transfer, chamber geometry).
- **Studio single player:** stored the Blob through the prompt and chooser (CELLS 3 → 2); feeding need toast and red hatch light; dashboard showed 37 % WARNING "feeding overdue"; feeding → "STABILISED (50 %)"; Critical toast, breach 60.6 s later with the same uid, objective banner; scanner recapture in 4.9 s returned it to 1:A at 76 %, alarm off, glass restored, debris gone, inventory unchanged. After the glass change both the Blob (chamber A) and the Watcher (chamber B) are clearly visible in their cells.
- **Studio multiplayer (Server & Clients, 2 players):** visitor store refused (`NotOwner`); Void breach; Void pulse damaged Player1 by 10 with cooldowns while Player2 out of range was unhurt; Player2 got "BREACH AT FACILITY 01 … HELP"; both players recaptured together (no Busy), a pulse disrupted both, shared progress continued with one player out of range; returned to 1:B at 70 %. Owner kicked mid-breach: chambers cleared, escaped anomaly removed, facility rebuilt, no errors.

**Open:** KNOWN_ISSUES #21–#24.

## 2026-12-07 — Phase 3 finalization

**Verified**

- **Keyboard capture works.** A key-event logger showed a 3 s E hold arriving as one Began/Ended pair 3.0 s apart; holding E then captured a Blob (`started capturing … A1` 17:08:39.2 → `captured` 17:08:42.3). The earlier failure (KNOWN_ISSUES #18, closed) came from the test setup: the click used to focus the viewport also activated the equipped scanner (click-to-capture), so a start+release reached the server together and the E press hit the 0.5 s release cooldown.
- **Live two-player Studio test (Server & Clients, 2 players), no project errors:**
  ```
  Player1 started capturing The Blob (A1)
  Player2 capture of A1 refused: Busy          (0.64 s later, same Blob)
  Player1 captured CTU-001 The Blob (A1)        (one reward; Player2 CELLS 0/5)
  Player1 left during a capture of A2; attempt cancelled
  Released facility 1 from Player1
  Player2 started capturing The Blob (A2)
  Player2 captured CTU-001 The Blob (A2)
  ```
  KNOWN_ISSUES #17 closed. Only Roblox's own core-script warning appeared in the clients (#20).

**Changed**

- **Obstacle avoidance** (`Anomalies/Steering`, pure): once per decision, a sphere cast (radius 1.4, `RespectCanCollide`) checks 10 studs ahead; when blocked it tries 30°/60°/90°/130° on the side that worked last, then the other, and moves to a detour waypoint (or holds when boxed in). At most 9 casts per decision, only for awake anomalies (≤6). Config: `AnomalyConfig.SteerRadius`, `SteerHeight`.
- Drizzle drops made thinner (they looked like snow up close in the multiplayer client).

**Tested:** `lune run tests/run` **103 passed, 0 failed** (95 from Phase 3 + 3 forest + 5 steering). Format, lint, build pass.

## 2026-12-07 — Blackwood forest visual pass (owner request)

Restyled the Blackwood Exclusion Zone after four reference images from the owner (misty blue conifer forest, a bunker portal in a rock face, a catwalk to a research building, a red beacon tower). Original builds, no copied assets.

**Changed**

- **Conifers:** 110 layered trees (2-3 pyramid tiers of four CornerWedges, turned so the bases never line up; reddish trunks) replace the dead-tree scatter; 14 dead snags kept; 44 silhouette trees on the cliff tops.
- **Undergrowth** (no collision): 52 ferns, 26 bushes, broad-leaf ground cover and small blue flowers along the trail edges, puddles on the trails.
- **Landmarks:** Birch station rebuilt as a teal corrugated building with lit glass doors, a raised catwalk with railings and a water tank; Relay 9 gets a 44-stud lattice tower with a pulsing red beacon and halo; new **Sealed Bunker** in the north cliff (round steel portal, half-open lit door, warning signs, drainage grate, vines) with its own trail; wooden power line along the main trail with sagging Beam cables (broken after pole 5, last pole leaning); an old fence near Alder.
- **Atmosphere** (`Shared/ZoneInfo`, applied client-side on entry): blue-teal fog, brighter moonlit ambient and `ExposureCompensation = 1.1` so the forest reads as silhouettes rather than black; light drizzle (one client particle emitter above the camera, about half the rate on low graphics settings).
- Measured in Studio that a CornerWedge's peak is above its (+X, −Z) corner and a Wedge rises towards +Z (`Parts.cornerWedge` / `Parts.wedge`).

**Budget:** zone 602 → 2,137 parts (test budget raised 800 → 2,600, lights 12 → 14); 8 lights, 0 shadow-casting. Tier pieces are identical CornerWedges, which the engine instances efficiently. Not yet profiled on a phone (KNOWN_ISSUES #9).

**Tested**

- `stylua --check`, `selene src` (0/0), `rojo build`, `lune run tests/run`: **98 passed, 0 failed** (new: conifer tiers, power-line cables and break, bunker/catwalk/beacon present; layout validator also checks power poles and fences).
- Studio Play: walked the checkpoint, power line, Birch station, Relay tower and bunker; no script errors. Lighting/rain values were tuned live and then copied into `ZoneInfo`.

## 2026-12-07 — Phase 3: anomaly exploration and capturing

**Done**

- **Blackwood Exclusion Zone** (`ZoneLayout`, `ZoneBuilder`, `Shared/ZoneInfo`): cliff-walled forest south of the hub with four trails, checkpoint/extraction area, outposts Alder, Birch and Relay 9, scorched clearing, wrecked truck, leaking barrels, toppled floodlight, four notes, 135 trees and 48 rocks from seed 1337, 14 hidden spawn points. Validated at start-up (`LayoutValidator.checkZone`). 602 parts, 5 lights, no shadows. Zone fog/colour grading on entry.
- **Gate opened:** `WorldLayout.Gate.Open = true`; the doors are retracted and the seal strip is no longer built.
- **Anomaly framework:** definitions, state machine, spawner, behaviours, observation, capture manager and inventory as pure modules; `AnomalyService` (Priority 40) schedules them at 0.2 s with per-type think intervals and dormancy, moves them with AlignPosition; `CaptureService` (Priority 50) gives scanners and runs captures.
- **Anomalies:** CTU-001 The Blob, CTU-002 The Watcher, CTU-003 The Void (values in ARCHITECTURE "Exploration and anomalies"). Original procedural part models; no Toolbox content.
- **Containment Scanner** tool + HUD (`ScannerController`): signals list, target name/rarity/danger/distance, progress bar, highlight, reasons for refusals; E / mouse / touch CAPTURE button / tool activation; observation reports for the Watcher.
- **Inventory** (`CaptureInventory`, `InventoryController`): 5 cells, server-held, `InventoryUpdate` remote, B / CELLS button.
- **Effects** (`AnomalyEffectsController`): capture beam, Void pulse ring, capture flash, flickering outpost lights, zone toasts.
- New remotes: CaptureStart, CaptureStop, ObserveReport, CaptureFeedback, InventoryUpdate; `Validate.UnitVector3`.
- Scanner tool shows as "Containment Scanner" in the hotbar; refused captures logged at Debug level.

**Tested**

- `stylua --check src tests`: pass. `selene src`: 0 errors, 0 warnings. `rojo build`: pass.
- `lune run tests/run`: **95 passed, 0 failed** (Phase 2 tests unchanged except the gate test, now expecting an open gate). New specs: `zone`, `anomaly` (definitions, state transitions, behaviours, observation, models, tool), `spawner` (limits, per-type limits, cooldowns, rarity weights, validation reasons, hidden spawns), `capture` (success with single reward, every refusal reason, range/sight grace, Watcher observation, cooldowns, disruption, contested capture, simultaneous captures, disconnect mid-capture, anomaly removed, inventory full, capacity, duplicates).
- **Studio single-player playtest (2026-12-07, Test → Play), no script errors:**
  ```
  [CTU][Server][WorldService] World built in … (8 plots, zone Blackwood with 14 spawn points)
  [CTU][Server][AnomalyService] Ready: 14 spawn points, max 6 active
  [CTU][Server][AnomalyService] Spawned CTU-002 The Watcher (A1) at BW01   (+4 Blobs, 1 Void)
  [CTU][Server][CaptureService] <player> started capturing The Blob (A2)
  [CTU][Server][AnomalyService] Removed CTU-001 (A2): captured
  [CTU][Server][CaptureService] <player> captured CTU-001 The Blob (A2)
  ```
  Checked by eye: open gate, zone entry toast, discovery toasts for all three types, capture beam and progress, "CAPTURE SUCCESSFUL", CELLS 1/5, inventory panel, scanner recharge. Watcher reported `Stunned` while looked at, and once unobserved reached the player and relocated. Void went `Hostile` and pulsed (PulseCount 2). Blob fled when approached (out-of-range refusal shown). Idle cleanup removed an unattended Watcher.

**Not done / open**

- Live multiplayer Studio session for Phase 3 (KNOWN_ISSUES #17); keyboard-hold confirmation (#18).

**Decisions:** ARCHITECTURE.md decision log #17–#22.

## 2026-12-07 — Phase 2 fixes and verification

Follow-up to ChatGPT's partial Studio verification.

**Fixed**

- **Asset type mismatch** (`rbxassetid://203785492`): traced to the Rojo Studio plugin's notification sound, not project code. Studio-only and harmless; documented as KNOWN_ISSUES #11.
- **Temporary HQ spawn:** new `SpawnService` (Priority 30). `Players.CharacterAutoLoads` is off (project file + Init); the server loads each character itself and places it at the owner's facility spawn from `CharacterAdded`, then checks again after load. Respawn after death uses `Players.RespawnTime`. Late assignments move the existing character. Players no longer flash at HQ.
- **Mobile performance:** facility 385 → 303 parts, shadow-casting lights 15 → 13; hub 286 → 245 parts; total ≈3,366 → ≈2,669 (−21 %). Hazard stripes are one yellow base plus black stripes (was alternating parts), fewer centre-line dashes, yard lamps cast no shadows, every part has `CanTouch = false` (non-colliding decor also `CanQuery = false`). Layout and look unchanged. Server warns if `StreamingEnabled` is off.
- **Ownership protection refactor:** bookkeeping moved into pure `Facilities/FacilityRegistry` (testable); `LayoutValidator` extracted from WorldService. Visitors can still enter any facility; only the owner passes `AuthorizeModification`.
- **Security doors prepared:** each facility's main entrance has an invisible, non-colliding `SecurityDoors/MainEntrance` part (tag `SecurityDoor`, attributes `DoorId`, `Locked = false`). `FacilityService:GetSecurityDoor(facilityId, doorId)` returns it. No door behaviour yet.

**New dependency**

- **Lune 0.11.2** (`lune-org/lune`, MPL-2.0, free) via Rokit, for automated tests outside Studio. `lune run tests/run` builds the place with Rojo, loads it with `@lune/roblox`, and runs the specs.

**Tested**

- `stylua --check src tests`: pass. `selene src`: 0 errors, 0 warnings. `rojo build`: pass.
- `lune run tests/run`: **37 passed, 0 failed** (registry, layout validator, validators, loader order, world/facility build, budgets, security door slot, spawn inside plot).
- Studio single player (Play): world and 8 facilities built, no `[CTU]` errors, `Character appeared at (-42, -70), facility 1` — spawned at facility 01, not HQ.
- Studio multiplayer (Server & Clients, 2 players): facilities 1 and 2 assigned with no duplicates; each client spawned at its own facility (`(-42, -70)` and `(42, -70)`); a player leaving logged `Released facility 2 from <player>`; shutdown released facility 1. No script errors on server or clients.

**Decisions:** ARCHITECTURE.md decision log #12–#16.

## 2026-12-07 — Phase 2: hub world and player facilities

**Done**

- `WorldService` builds the hub at server start from `World/WorldLayout`: ground, HQ lobby with spawn plaza, main avenue with sidewalks, lamps, centre line and crossings, driveways to eight plots, perimeter wall, sealed exploration gate (tagged marker for the future zone). Applies night lighting, Atmosphere fog, colour correction and bloom. Removes the Baseplate template's baseplate and spawn. Validates the layout (plot overlaps, avenue, perimeter, expansion slots).
- `FacilityBuilder` builds a facility per plot from `World/FacilityLayout`: security entrance (scanner gate, guard booth), control room (consoles, monitor bank, observation window into chamber B), two empty containment chambers (reinforced walls, containment-glass windows, hazard boundary, red beacons), research station, equipment area, two marked expansion slots, owner sign, driveway, lamps.
- Reusable components in `World/Components`: Parts, Wall (openings), Room, Trim, Hazard, Lights, Sign; room interiors in `World/Fixtures`; palette in `World/Theme`.
- `FacilityService`: lowest free plot on join, one plot per player, spawn/respawn at own facility, rebuild and free on leave, hand a freed plot to anyone waiting, `AuthorizeModification` for future features, Studio-only invariant checks.
- Client: `FacilityController` HUD tag; `AmbienceController` pulses emergency lights.
- Shared `Keys` module for attribute and tag names.

**Tested**

- `stylua --check src`: pass. `selene src`: 0 errors, 0 warnings (2 unused-variable warnings fixed). `rojo build`: pass.

**Pending** (done in the follow-up entry above)

- Single-player and multiplayer Studio playtests.

**Decisions:** ARCHITECTURE.md decision log #7–#11.

## 2026-12-07 — Phase 1: development foundation

**Done**

- Installed Git 2.56.1, GitHub CLI 2.106.1 and Rokit 1.2.0 (via winget); Rokit installed Rojo 7.7.1, Selene 0.33.0 and StyLua 2.6.0, pinned in `rokit.toml`.
- Connected the GitHub repository (push access confirmed with an empty first commit).
- Created the Rojo project (`default.project.json`) with `src/shared`, `src/server`, `src/client`.
- Server/client start-up: `Shared/Loader` runs Init then Start on every service/controller, isolating failures.
- Networking: remotes declared in `Shared/Net/Remotes`; `NetService` creates them and enforces rate limits and argument validation (`Shared/Net/Validate`); `NetController` for the client.
- `PlayerSessionService` + `SessionController`: ClientReady → SessionWelcome handshake as an end-to-end check.
- Lint/format config (`selene.toml`, `stylua.toml`), `.gitignore`, `.gitattributes`.
- README with setup and Studio instructions; docs set in `docs/`.

**Tested**

- `stylua --check src`: pass.
- `selene src`: 0 errors, 0 warnings.
- `rojo build`: builds `build/ContainTheUnknown.rbxlx`; instance tree checked (Shared, Server with Services/Util, Client with Controllers in the expected places and classes).

- **Studio playtest (owner, 2026-12-07): passed.** Rojo synced the project into a Baseplate; two Play sessions each showed, with no warnings or errors from project scripts:
  ```
  [CTU][Server][Loader] Services: 2 loaded, 2 started in 0.9 ms
  [CTU][Server][Boot] Server ready
  [CTU][Server][PlayerSession] <player> joined (1/8)
  [CTU][Client][Loader] Controllers: 2 loaded, 2 started in 0.3 ms
  [CTU][Client][Boot] Client ready
  [CTU][Server][PlayerSession] <player> client ready after 0.09 s
  [CTU][Client][Session] Connected to server v0.1.0
  ```
  (Read from Studio's local log file.)

**Decisions:** see ARCHITECTURE.md, decision log #1–#6.
