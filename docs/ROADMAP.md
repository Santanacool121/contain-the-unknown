# Roadmap — Contain the Unknown

Milestones are planned by ChatGPT and approved by the project owner. Only current and finished milestones are detailed; later phases are placeholders that follow the approved core loop and will be defined before work starts.

## Phase 1 — Development foundation ✅ (2026-12-07)

- [x] Git repository connected; toolchain pinned (Rojo, Selene, StyLua via Rokit)
- [x] Rojo project with shared / server / client split
- [x] Server and client start-up (Loader with Init/Start)
- [x] Validated, rate-limited networking layer (NetService / NetController)
- [x] Client–server handshake to prove end-to-end connectivity
- [x] README and documentation set
- [x] Owner confirms the handshake output in a Studio playtest

## Phase 2 — Hub world and player facilities ✅ (2026-12-07)

- [x] Hub world: HQ and spawn plaza, eight plots, avenue/sidewalks/driveways, perimeter wall, sealed exploration gate
- [x] Atmosphere: night lighting, fog (Atmosphere), colour grading, bloom, street lamps, pulsing red emergency lights
- [x] Starting facility: security entrance, control room, two containment chambers, research station, equipment area, expansion slots, owner sign
- [x] Configurable layouts (`WorldLayout`, `FacilityLayout`, `Theme`) and reusable components
- [x] FacilityService: assignment, ownership, spawning, cleanup, no duplicates, `AuthorizeModification`
- [x] HUD tag showing the assigned facility
- [x] Format, lint and build checks
- [x] Players spawn directly at their facility (SpawnService), no HQ flash
- [x] Geometry trimmed for mobile (−21 % parts) with test-enforced budgets
- [x] Inactive security door slot at each main entrance, ready for owner-controlled doors
- [x] Automated tests with Lune (`lune run tests/run`)
- [x] Single-player and multiplayer Studio playtests

Out of scope for Phase 2 (by brief): anomaly AI, income, monetisation, breaches.

## Phase 3 — Anomaly exploration and capturing ✅ (2026-12-07)

- [x] Blackwood Exclusion Zone: dark forest, cliffs, trails, three abandoned outposts, scorched clearing, wreckage, notes, safe checkpoint/extraction area
- [x] Hub gate opened onto the zone; zone atmosphere on entry
- [x] Server-authoritative anomaly framework: definitions, reusable states, scheduled (not per-frame) AI
- [x] CTU-001 The Blob, CTU-002 The Watcher, CTU-003 The Void with original procedural models
- [x] Containment Scanner: scan, name/danger readout, channelled capture, interruption; keyboard, mouse, touch
- [x] Temporary server-side inventory (capacity 5, no duplicates, no saving) with prototype UI
- [x] Spawning with limits, rarity weights, cooldowns, validation and cleanup
- [x] Feedback: discovered, started, progress, interrupted, success, full, disrupted
- [x] Automated tests (95) and Studio single-player playtest
- [x] Live two-player Studio playtest (contested capture refused as Busy, disconnect mid-capture)
- [x] Keyboard capture verified; obstacle avoidance; forest visual pass

Out of scope for Phase 3 (by brief): passive/research income, containment chamber interaction, breaches, monetisation, saving.

## Phase 4 — Containment, stability and breaches ✅ (2026-12-07)

- [x] ContainmentService: two chambers per facility; store, view, retrieve when safe; owner/distance/inventory/state checks; visitors refused
- [x] Stability 0–100 with configurable bands (Secure, Stable, Warning, Critical, Breach) and decay
- [x] Unique maintenance: Blob feeding, Watcher surveillance panel, Void power stabilizer
- [x] Control-room dashboard (desktop and mobile)
- [x] BreachService: alarm, lights, broken cell, escape with the same uid, alerts, recapture objective, bounded to the facility
- [x] Cooperative emergency recapture back to the owner's chamber, no rewards; owner-left policy
- [x] Configurable non-graphic damage with cooldowns, spawn protection and safe zones
- [x] Automated tests (130) and single-player + multiplayer Studio playtests

Out of scope for Phase 4 (by brief): passive income, purchases, monetisation, saving, premium equipment.

## Phase 5 — Research economy and facility upgrades ✅ (2026-12-07)

- [x] Phase 4 finalization: Watcher damage and surveillance maintenance verified live; natural containment timing measured without debug acceleration; debug tools gated by `DebugAccess`
- [x] EconomyService: Research Credits (start 500), validated and logged transactions, no negatives, no duplicate rewards, session-only
- [x] Research income from contained anomalies (60 / 150 / 350 CR/min × stability), none from empty, breached or escaped chambers; on dashboard and HUD
- [x] Research terminals (shop and research console) with equipment, facility, contracts, archive and research tabs
- [x] Equipment: Improved Scanner, Inventory Expansion, Advanced Scanner (bonuses do not stack)
- [x] Facility upgrades: Reinforced Containment, Automatic Feeder, Backup Power, Chambers C and D (fully integrated), with visible props
- [x] Six contracts with anti-farming rules; six ranks from meaningful actions; archive of discovered species
- [x] Centralised balance (`EconomyConfig`); first upgrade after ≈ 12 minutes of beginner play; no monetisation
- [x] Automated tests (168) and single-player + multiplayer Studio playtests

Out of scope for Phase 5 (by brief): saving progress (Phase 6), monetisation of any kind.

## Phase 6 — Saved progress, UI framework and onboarding ✅ (2026-12-08)

- [x] DataService: versioned schema, migrations, reconciliation; session locking; autosave, save on leave and shutdown; retries with backoff and request budget; safe failed-load screen (Retry/Leave); separate DEV and PROD stores
- [x] Saved credits, upgrades, rank/XP, archive, contracts, inventory, chambers, tutorial and settings; facility rebuilt on any plot
- [x] Offline containment: no decay or income while away; breach on leave becomes a safe recovery state
- [x] Industrial UI framework (theme + components), new HUD, terminal, cells, dashboard, settings windows; responsive scaling
- [x] 10-step tutorial: saved, skippable, multiplayer-safe
- [x] Performance pass on shadows and UI updates
- [x] Automated tests (210) and Studio save / reload / different-plot verification

Out of scope for Phase 6 (by brief): monetisation, new anomalies, new zones.

## Phase 7A — Anomaly expansion ✅ (2026-12-08)

- [x] Anomaly framework: six rarity tiers, per-tier spawn weights, spawn conditions (light, depth), scanner tier and reveal capture gates, archive instructions
- [x] CTU-004 The Shade, CTU-005 The Shard, CTU-006 The Mimic: models, behaviours, containment needs, income, contracts
- [x] Client animation for all six species; built-in sound table
- [x] Zone access rules; The Hollow Mines and Site Zero defined (built in Phases 7B and 7C)
- [x] Saved archive statistics; archive field data and classified entries
- [x] Release testing guide; release blockers recorded (KNOWN_ISSUES #32–#34)
- [x] Automated tests (238) and Studio verification

Release blockers before any public release: live persistence, cross-server session locking, multiplayer tutorial (docs/RELEASE_TESTING.md).

## Phase 7B — The Hollow Mines ✅ (2026-12-08)

- [x] Phase 7A follow-ups: breach alarm with a shipped sound and a screen fallback, Shade and Mimic devices verified live, debug hooks guarded by a test
- [x] The Hollow Mines: lift from the hub, entrance checkpoint, tunnels, central cavern, machinery, research station, hidden spawn points, wall notes
- [x] Server-checked zone access (rank 3, 3 discoveries, Improved Scanner) with clear feedback and a sweep
- [x] CTU-007 The Echo: false signals, verification before capture, Advanced Scanner, sound-suppressor containment
- [x] Automated tests (271), Studio single-player and two-client checks
- [x] Echo finished: 750 CR/min, misleading false signals during breaches that never reward anything
- [x] CTU-008 The Colossus: telegraphed, avoidable ground slams; Advanced Scanner; Reinforced Containment required; integrity check and crack repairs
- [x] Contracts for the mines, the Echo, the Colossus, any Epic containment and Epic maintenance (once each); prices unchanged
- [x] Mine trimmed to 810 parts; mine lights off for players outside it; Reduce Motion respected
- [x] Automated tests (300), Studio single-player and two-client checks (2026-12-09)

Release blockers before any public release are unchanged: #32–#34 (docs/RELEASE_TESTING.md).

## Phase 7C — Site Zero ✅ (2026-12-10)

- [x] Facility optimisation: base facility 339 → 312 parts, upgraded 479 → 438, hub 244 → 234 (all functions kept)
- [x] Site Zero: service elevator, safe entry and extraction checkpoint, security checkpoints, damaged labs, destroyed chambers, reactor hall, hidden passages, emergency lighting, wall notes
- [x] Server-checked access: rank 5, 6 species, Advanced Scanner, Reinforced Containment
- [x] CTU-009 The Eclipse: blackouts with scanner disruption, telegraphed flare, Backup Power storage, energy recalibration, 2,500 CR/min
- [x] CTU-010 The Unknown: Rift / Fold / Collapse attack patterns, configurable rare spawn conditions, three-stage maintenance, 5,000 CR/min
- [x] Spawn pools, contracts, archive, animations, sounds, saved data; prices unchanged; inflation reviewed
- [x] Automated tests (344), Studio single-player and two-client checks

Release blockers before any public release are unchanged: #32–#34 (docs/RELEASE_TESTING.md). Phase 7D and monetisation are not started.

## Phase 7D — World events ✅ (2026-12-10)

- [x] Phase 7C finalised: 344 tests, 312-part facility, natural Mythic spawning checked by seeded simulation, co-op recapture of the Eclipse and the Unknown
- [x] Server-authoritative event system: weights, cooldowns, durations, objectives, rewards; one event at a time; warnings, objective tracking, announcements
- [x] Critical Power Failure, Containment Crisis, Anomalous Surge, Reality Collapse
- [x] 20–35 minute interval; beginner protection; no stacking, double rewards or AFK rewards; prices unchanged; event income evaluated
- [x] Automated tests (382), Studio single-player and two-client checks

Release blockers before any public release are unchanged: #32–#34 (docs/RELEASE_TESTING.md).

## Phase 7E — Economy balancing and private alpha preparation ✅ (2026-12-10)

- [x] Fresh-player progression simulated at 15 min, 30 min, 1 h, 3 h, 10 h and 25 h (income, purchases, discoveries, zones, waiting)
- [x] High-tier income inflation analysed; income rates, credit sinks and upgrade tiers **proposed** (docs/BALANCE_REPORT.md, awaiting approval)
- [x] Natural spawn rates simulated in every zone with 1 and 8 players; Legendary/Mythic changes **proposed** (awaiting approval)
- [x] Private alpha place prepared: separate ALPHA DataStore, exact publishing steps (docs/RELEASE_TESTING.md section 1); nothing published
- [x] Fresh-player playtest checklist (docs/PLAYTEST_CHECKLIST.md)
- [x] Release blockers prioritised (KNOWN_ISSUES): persistence, session locking, multiplayer tutorial and economy, mobile performance, live event scheduling
- [x] Automated tests (389)

Not started: Phase 8 and monetisation.

### Part 2 — approved balance pass ✅ (2026-12-10)

- [x] Transfer to the Archive (fixes the inventory lock-up), with a confirmation naming specimen and rarity; no credits; discovery kept
- [x] Income Echo 600, Colossus 750, Eclipse 1,200, Unknown 2,000 CR/min; duplicate research ×0.5 per extra specimen, shown on the dashboard
- [x] Six upgrades and 15 Applied Research levels (bonus capped at +30 %); chambers E and F in the east wing within the 520-part budget
- [x] Rarity R1–R5: active Legendary/Mythic cooldowns, linear eligible-player scaling, anti-hopping start, fixed tier shares
- [x] 50-hour simulations with 1 and 8 players (docs/BALANCE_REPORT.md "Part 2")
- [x] Automated tests (416), Studio single-player check

Still open before release: live blockers #32–#34, #63 and mobile performance (#9, #39, #49); ranks 7–10 and other sinks await design.

## Phase 7F — Private alpha testing (in progress, 2026-12-10)

- [x] Alpha safety re-checked and tested: debug hooks Studio-only, live servers on the ALPHA store, production store unreachable, server-size warning
- [x] Archive transfers saved about 5 s later (early save within the DataStore budget)
- [x] Persistence round-trip tests for archive transfers, chambers E/F and the new upgrades
- [x] Owner's fresh-player session plan (docs/PLAYTEST_CHECKLIST.md) and Phase 7F live test order (docs/RELEASE_TESTING.md)
- [x] Publish the private alpha (owner, step by step; CTU Private Alpha, Private, 8 players, ALPHA store)
- [x] Sprint from alpha feedback (walk 16, sprint 25, 12 s stamina, 8 s recovery; server-authoritative)
- [x] Session A, part 1 (2026-12-11): server size 8, P2, P3, P4 pass live; cells-panel fix published (version 10)
- [ ] Session A, rest: P5, P6, P8 (owner), then P7
- [ ] Live tests: session locking (L1–L3), multiplayer (M1–M5), events, mobile
- [ ] Owner playtest and feedback, before any new progression system

## Phase 8 — Gameplay and visual overhaul (direction set, brief not yet approved)

Goals are in docs/GAME_DESIGN.md ("Phase 8 direction"): horror exploration, tracking through clues and scanner signals, a unique capture for each species, smarter and less predictable anomalies, hidden locations and rewards, visible facility progression, and meaningful co-op.

- [ ] Phase 8 brief approved
- [ ] Blackwood and its starter anomalies: polished gameplay prototype
- [ ] Prototype reviewed in the private alpha
- [ ] Then: the Hollow Mines and Site Zero

Not started. No implementation, plugins or major architecture changes before the brief is approved.

## Later phases (to be defined)

Placeholders in core-loop order. Scope, order and details are decided by design and approval, not here.

- Exploration environments
- Anomaly framework (behaviours, requirements, risks)
- Capture
- Transport
- Research and income
- Facility expansions
- Multiplayer interaction, polish, balancing, release preparation
