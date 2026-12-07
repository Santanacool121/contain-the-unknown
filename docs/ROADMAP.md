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

## Later phases (to be defined)

Placeholders in core-loop order. Scope, order and details are decided by design and approval, not here.

- Player data and saving
- Exploration environments
- Anomaly framework (behaviours, requirements, risks)
- Capture
- Transport
- Research and income
- Facility expansions
- Multiplayer interaction, polish, balancing, release preparation
