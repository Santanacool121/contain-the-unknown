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

## Later phases (to be defined)

Placeholders in core-loop order. Scope, order and details are decided by design and approval, not here.

- Player data and saving
- Exploration environments
- Anomaly framework (behaviours, requirements, risks)
- Capture
- Transport
- Containment
- Research and income
- Breaches
- Facility expansions
- Multiplayer interaction, polish, balancing, release preparation
