# Development Log — Contain the Unknown

Newest entries first. Add an entry after each development milestone: what changed, how it was tested, and anything left open.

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
