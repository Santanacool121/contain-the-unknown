# Development Log — Contain the Unknown

Newest entries first. Add an entry after each development milestone: what changed, how it was tested, and anything left open.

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
