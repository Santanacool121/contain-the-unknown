# Architecture — Contain the Unknown

How the codebase is organised and why. Update this file whenever an architectural decision is made (see the decision log at the end).

## Toolchain

- **Luau** for all code, with `--!strict` at the top of every file.
- **Rojo 7.7.1** maps files in `src/` to instances in Roblox (`default.project.json`).
- **Rokit** pins tool versions in `rokit.toml`.
- **Selene** (lint) and **StyLua** (format) must pass before a commit.
- **Lune** runs automated tests outside Studio (`lune run tests/run`); they must pass before a commit.

## Automated tests

`tests/` is not synced into the game. `lune run tests/run [filter]`:

1. Builds the place with `rojo build` into `build/test-place.rbxl`.
2. Loads it with `@lune/roblox` and runs each `tests/specs/*.spec.luau`.
3. `tests/harness/Runtime` gives every module its own environment (`game`, `workspace`, `task`, `script`, captured `print`/`warn`) and a small set of engine polyfills (`RunService`, `WaitForChild`), so pure modules and the world builders run unchanged.

Specs cover: FacilityRegistry, LayoutValidator, Net/Validate, Loader order, and a full build of the world and one facility (all rooms present, sign, expansion slots, security door slot, spawn inside the plot, all geometry inside the plot, all facilities identical, everything anchored, `CanTouch` off, no logged errors) with **performance budgets** (parts and lights per facility, hub parts). Raising a budget is a deliberate change in `world.spec.luau`.

Not covered by Lune: physics, replication, players and characters. Those are checked by Studio playtests (README).

## Where code lives

| Folder | Roblox location | Who can see it | What goes here |
| --- | --- | --- | --- |
| `src/shared` | `ReplicatedStorage.Shared` | Server **and every client** | Constants, network definitions, validation, pure helpers |
| `src/server` | `ServerScriptService.Server` | Server only | All authoritative game logic and state |
| `src/client` | `StarterPlayer.StarterPlayerScripts.Client` | Client only | Input, UI, camera, effects, presentation |

Rules:

- **The server is the authority.** Currency, inventory, capture results, containment state, breaches, damage and anything else that matters is decided and stored on the server. Clients ask; the server checks and decides.
- **Nothing secret in `shared`.** Exploiters can read everything in ReplicatedStorage, including server-only tuning values if placed there.
- Rojo file naming: `init.server.luau` becomes a `Script`, `init.client.luau` a `LocalScript`, any other `.luau` a `ModuleScript`, a folder a `Folder`.

## Start-up lifecycle

Each side has a single entry script that hands off to `Shared/Loader`:

- Server: `src/server/init.server.luau` loads every ModuleScript in `Server/Services`.
- Client: `src/client/init.client.luau` loads every ModuleScript in `Client/Controllers`.

`Loader.Run(folder, label)`:

1. **Load** — `require` each module. Order: ascending `Priority` (default 100), then name. Same order every time.
2. **Init(self, registry)** — called one module at a time. `registry` maps module names to modules, so services find each other here rather than through circular `require`s. Init **must not yield**; the loader reports it if it does.
3. **Start(self)** — called for every successfully initialised module, each in its own thread. Connect events, start loops, wait on things here.

A module that fails to load or initialise is logged and skipped; others still start. The entry script logs `Server ready` / `Client ready`, or that it started with errors. The server also sets the attribute `ReplicatedStorage.ServerReady = true` after start-up.

**Adding a service or controller:** create a ModuleScript in `Services/` or `Controllers/` returning a table with optional `Priority`, `Init` and `Start`. Nothing needs registering.

## Networking

All remotes are declared in one place: `src/shared/Net/Remotes.luau`. Each has a direction:

- `ClientToServer` — clients fire it; the server must validate every call.
- `ServerToClient` — only the server fires it.

**Server (`NetService`):** creates a `RemoteEvent` for each declared remote inside `ReplicatedStorage.Remotes` during Init (`Priority = 0`, so it runs first). Server code listens to clients only through:

```lua
NetService:Connect(name, validator, handler)
```

Every client call then passes, in order:

1. **Rate limit** — per player, per remote, from the remote's `RateLimit` in `Remotes.luau`.
2. **Validation** — `validator(...)` must return `true`. Build validators with `Shared/Net/Validate` (`Validate.Args(Validate.String(32), Validate.Integer(1, 10))`, `Validate.NoArgs`, …). They reject wrong types, NaN/infinite numbers, overlong or invalid strings, and wrong argument counts.
3. **Handler** — runs protected; an error is logged and does not break the remote.

Rejected calls are dropped and logged (log output itself is throttled per player). Clients firing a `ServerToClient` remote are logged and ignored. A `ClientToServer` remote with no handler is warned about at start-up.

The server never trusts the player identity in arguments — it uses the `player` that Roblox passes to the handler.

**Client (`NetController`):** `NetController:Fire(name, ...)` and `NetController:On(name, callback)`. Both check the remote exists and has the right direction.

`RemoteFunction`s are not used yet. If one is needed, the server must never invoke a client (a client can hang the call).

## Current modules

| Module | Side | Purpose |
| --- | --- | --- |
| `Shared/Config` | both | Game name, version, design player cap, debug flag |
| `Shared/Logger` | both | `[CTU][Server|Client][Name]` prefixed logging |
| `Shared/Loader` | both | Init/Start lifecycle |
| `Shared/Net/Remotes` | both | Declared remotes |
| `Shared/Net/Validate` | both | Argument checkers |
| `Server/Services/NetService` | server | Creates remotes; rate limit + validation |
| `Server/Services/PlayerSessionService` | server | Tracks players; ClientReady → SessionWelcome handshake |
| `Server/Util/RateLimiter` | server | Sliding-window limiter |
| `Client/Controllers/NetController` | client | Client remote access |
| `Client/Controllers/SessionController` | client | Sends ClientReady, receives SessionWelcome |
| `Shared/Keys` | both | Attribute and CollectionService tag names |
| `Server/Services/WorldService` | server | Builds the hub world, applies lighting/atmosphere, validates the layout |
| `Server/Services/FacilityService` | server | Builds facilities; plot assignment, ownership, cleanup, modification checks, security door lookup |
| `Server/Services/SpawnService` | server | Loads characters and places them at the owner's facility; respawns |
| `Server/Facilities/FacilityRegistry` | server | Pure ownership bookkeeping (assign, release, owner checks, invariants) |
| `Server/World/LayoutValidator` | server | Pure checks of WorldLayout + FacilityLayout; returns a list of problems |
| `Server/World/*` | server | Layout configs, builders and reusable geometry components (below) |
| `Client/Controllers/FacilityController` | client | HUD tag showing the assigned facility |
| `Client/Controllers/AmbienceController` | client | Pulses red emergency lights (cosmetic) |

| `Shared/ZoneInfo` | both | Exploration zone names, bounds, safe zone, atmosphere values; `at(position)` |
| `Shared/Equipment` | both | Containment Scanner and inventory tuning |
| `Shared/Anomalies/AnomalyDefinitions` | both | Data for every anomaly type (CTU-001…003), rarities, danger labels |
| `Server/World/ZoneLayout`, `ZoneBuilder` | server | Blackwood Exclusion Zone layout data and builder (trails, outposts, scatter, checkpoint, spawn points) |
| `Server/Util/Rng` | server | Small seeded RNG (deterministic scatter and testable spawning) |
| `Server/Anomalies/AnomalyStateMachine` | server | Pure state machine (Idle, Roaming, Alerted, Fleeing, Hostile, Stunned, Captured) |
| `Server/Anomalies/AnomalySpawner` | server | Pure spawn rules: limits, rarity weights, cooldowns, spawn validation |
| `Server/Anomalies/Behaviors/*` | server | Pure per-type decision functions (Blob, Watcher, Void) + shared helpers |
| `Server/Anomalies/Observation` | server | Pure view-cone / report freshness checks for the Watcher |
| `Server/Anomalies/Steering` | server | Pure obstacle avoidance: probe ahead, detour on the remembered side |
| `Server/Anomalies/CaptureManager` | server | Pure capture rules: sessions, claims, range/sight/observation, cooldowns, disruption |
| `Server/Anomalies/CaptureInventory` | server | Pure per-player capture storage (capacity, no duplicates) |
| `Server/Anomalies/AnomalyModels`, `ScannerTool` | server | Procedural anomaly models and the scanner tool |
| `Server/Anomalies/AnomalyConfig` | server | Spawner and AI scheduling config |
| `Server/Services/AnomalyService` | server | Spawns, schedules and moves anomalies; observation reports; line of sight |
| `Server/Services/CaptureService` | server | Gives scanners, handles CaptureStart/Stop, runs captures, owns inventories |
| `Client/Controllers/ScannerController` | client | Scanner HUD, targeting, capture input, observation reports |
| `Client/Controllers/InventoryController` | client | Containment-cell panel |
| `Client/Controllers/AnomalyEffectsController` | client | Beams, pulses, capture flash, flicker lights, zone atmosphere |
| `Client/Ui/Hud` | client | Shared HUD widgets and toasts |

| `Server/Containment/ContainmentConfig` | server | All Phase 4 tuning: thresholds, decay, maintenance, breach, recapture, damage |
| `Server/Containment/ContainmentManager` | server | Pure chamber rules: store, retrieve, maintain, stability tick, breach decision |
| `Server/Containment/DamageRules` | server | Pure damage rules: amounts, cooldowns, spawn protection, safe areas |
| `Server/World/ChamberLayout` | server | Chamber cell and maintenance device positions (shared by fixtures and service) |
| `Server/Services/ContainmentService` | server | Chamber prompts, contained models, stability tick, dashboards, alerts |
| `Server/Services/BreachService` | server | Breach effects, escaped anomalies, recapture objective, damage, owner-left policy |
| `Client/Controllers/ContainmentController` | client | Store chooser, control-room dashboard, breach banner, alerts, prompt hiding |

| `Shared/Economy/EconomyConfig` | both | All Phase 5 balance: currency, income, upgrades, contracts, XP, ranks, ranges |
| `Server/Economy/Ledger` | server | Pure credit accounts: validated credit/debit, no negatives, once-only rewards, bounded transaction log |
| `Server/Economy/Income` | server | Pure income rules (rate × stability / 100, only when Contained) and a fractional accumulator |
| `Server/Economy/Upgrades` | server | Pure purchases (ownership, prerequisites, facility checks) and combined effects |
| `Server/Economy/Progression` | server | Pure XP, ranks, discoveries and contract progress with anti-farming rules |
| `Server/Util/DebugAccess` | server | Single gate for Studio-only debug tools (`IsStudio` and `Config.DEBUG`) |
| `Server/World/UpgradeVisuals` | server | Idempotent visible upgrade props (braces, feeders, backup generator) |
| `Server/Services/EconomyService` | server | Balances, purchases, effects on capture/containment, income loop, state sync |
| `Server/Services/ResearchService` | server | Discoveries (ScanDiscover), XP, ranks, contracts from server events |
| `Client/Controllers/EconomyController` | client | HUD (credits, income, rank), research terminal panel with five tabs, toasts |

Service start order (by `Priority`): NetService (0) → WorldService (10) → FacilityService (20) → SpawnService (30) → AnomalyService (40) → CaptureService (50) → ContainmentService (60) → BreachService (70) → EconomyService (80) → ResearchService (85) → PlayerSessionService (100).

## World and facilities

The hub world and all facilities are **generated by server code from layout tables** when the server starts. Nothing is hand-placed in the place file, so the whole layout is in Git, reviewable, and synced by Rojo. Consequence: the world appears only when the game runs (Play / Start Server), not in Studio's edit view.

```
src/server/World/
  WorldLayout.luau        hub layout: ground, avenue, plaza/spawn, HQ, 8 plot positions, perimeter, gate, lighting
  FacilityLayout.luau     starting facility: rooms, doors/windows between them, expansion slots, sign, spawn
  Theme.luau              named styles (materials + colours) and light colours
  WorldBuilder.luau       builds Workspace.World from WorldLayout; returns plot CFrames
  FacilityBuilder.luau    builds one facility on a plot from FacilityLayout
  Fixtures.luau           placeholder interiors per room Type (Security, Control, Equipment, Research, Containment)
  Components/
    Parts.luau            anchored, locked placeholder parts; floor markings
    Wall.luau             straight wall with door/window openings (optional glass fill)
    Room.luau             floor + 4 walls + ceiling + lights; walls inset so rooms can touch
    Trim.luau             door/window frames, hazard-striped thresholds
    Hazard.luau           yellow/black stripes, borders, painted lines
    Lights.luau           ceiling strips, red emergency beacons (tagged), street lamps
    Sign.luau             metal panel with SurfaceGui text; returns the label for updates
```

**World layout:** north is −Z. HQ and the spawn plaza are at the south end; a main avenue runs north between two columns of four plots to the sealed exploration gate in the perimeter wall. Each plot's front (its −Z) faces the avenue; a driveway joins each plot to the avenue.

**Facility layout:** rooms are axis-aligned rectangles in plot space. A `Connection` between two touching rooms cuts a door or window through both walls; the builder finds the shared wall, checks the opening fits, and adds a frame. Layout mistakes (unknown room, rooms not touching, overlapping openings) raise a clear error at start-up. `WorldService` also checks plots don't overlap each other, the avenue or the perimeter, and that expansion slots stay inside a plot.

**Changing the look or layout:** edit `Theme.luau`, `WorldLayout.luau` or `FacilityLayout.luau`; all eight facilities follow.

### Facility ownership (FacilityService)

- Ownership is held only in a `FacilityRegistry` owned by FacilityService (pure module, unit-tested). Attributes (`Player.FacilityId`, facility `OwnerUserId`/`OwnerName`) are display copies written by the server and never read back for decisions.
- **Assignment:** on join, the lowest-numbered free plot. Assignment never yields, so two simultaneous joins cannot take the same plot; a player already holding a plot gets the same one back. With no free plot the player stays at HQ (`FacilityId = 0`) and is assigned when a plot frees up.
- **Spawning (SpawnService):** `Players.CharacterAutoLoads` is off. The server calls `LoadCharacter` itself and pivots the character to `FacilityService:GetSpawnCFrame(player)` inside `CharacterAdded` (before the client sees it), then re-checks after loading. After death it waits `Players.RespawnTime` and loads again. Players without a facility spawn at the HQ SpawnLocation; if a plot frees up later, their current character is moved there.
- **Visitors:** facilities are open; anyone can walk in. Only modification is owner-only.
- **Cleanup:** when the owner leaves, the facility model is destroyed and rebuilt from the layout, so nothing changed during their session survives, and the sign returns to VACANT.
- **Modification protection:** all geometry is anchored and server-created, so client-side changes never replicate. Any future feature that changes a facility must call `FacilityService:AuthorizeModification(player, facilityId)` (type-checks the id, checks the player is in the game and is the owner) before acting on a request.
- In Studio, an invariant check runs after every assignment change and logs an error if a player owns two plots or the tables disagree.

### Security doors (prepared, not active)

Rooms in `FacilityLayout` can give an exterior door a `SecurityDoor = "<DoorId>"`. The builder then puts an invisible, non-colliding, non-queryable part at that doorway, in the facility model's `SecurityDoors` folder, tagged `SecurityDoor` with attributes `DoorId` and `Locked = false`. The starting facility has one: `MainEntrance`. `FacilityService:GetSecurityDoor(facilityId, doorId)` returns it.

Planned use (later phase, needs design approval): a `ClientToServer` remote such as `SetDoorLocked(facilityId, doorId, locked)` validated by `NetService`, authorised with `AuthorizeModification`, then the server sets `Locked`, collision and visuals. The `Locked` attribute stays a display copy; the server keeps the real state. Doors reset on release because the facility is rebuilt.

### Performance

Placeholder geometry is plain parts, so the budget is enforced by tests: about 300 parts and 21 lights (13 shadow-casting) per facility, about 250 parts in the hub. Rules: every part `CanTouch = false` (no touch events are used); decor that does not collide also has `CanQuery = false`; stripes are drawn as a base plus contrasting stripes rather than alternating parts; small outdoor lamps cast no shadows. Streaming should stay on (`WorldService` warns if it is off).

## Exploration and anomalies (Phase 3)

### Blackwood Exclusion Zone

Built at runtime by `ZoneBuilder` from `ZoneLayout` (south of the hub gate, which is now open: `WorldLayout.Gate.Open = true` retracts the doors). Contents: cliff walls, five trails, a safe checkpoint (extraction pad, sandbags, lamps), Outpost Alder, the Birch catwalk station, Relay 9 with its red beacon tower, a sealed bunker in the north cliff, a scorched clearing, wreckage props, a power line (Beam cables), an old fence, four readable notes, and a seeded scatter (seed 1337, so every server is identical): 110 layered conifers, 14 dead snags, 44 cliff-top silhouette trees, 48 rocks, ferns, bushes, ground cover, flowers and puddles. Conifer tiers are square pyramids of four identical `CornerWedgePart`s (peak above the part's +X/−Z corner); foliage, undergrowth and cables never collide. `LayoutValidator.checkZone` checks bounds, safe-zone overlap, spawn points, trails, power poles and fences at start-up. Budget (tests): ≤2,600 parts, ≤14 lights, 0 shadow-casting (actual ≈2,140 / 8 / 0). On entering the zone the client tweens fog, colour grading, ambient light and exposure (`ZoneInfo`) and starts a light drizzle (one particle emitter that follows the camera).

### Anomaly framework

- **Definitions** (`AnomalyDefinitions`): id, name, rarity, danger 1–5, speed, detection range, think interval, spawn conditions (zones, spawn-point tags, max active, respawn cooldown, min player distance), capture spec (channel time, range, line of sight, observation, hold target, speed while captured, difficulty), behaviour list, future containment requirements, model spec, future research value, per-type tuning. Adding a type = a definition + a behaviour module + a model builder.
- **States** (`AnomalyStateMachine`): Idle, Roaming, Alerted, Fleeing, Hostile, Stunned, Captured. Each type lists the states it may use; Captured is terminal; invalid transitions are refused.
- **Scheduling:** no per-frame AI. `AnomalyService` ticks every 0.2 s; each anomaly thinks only when its own `ThinkInterval` has passed (1 s when no player is within 150 studs). A think takes a snapshot of players and returns a `Decision` (state, target, speed, teleport, pulse, disrupt); the engine carries out movement with `AlignPosition`/`AlignOrientation` on an unanchored root owned by the server.
- **Spawning** (`AnomalySpawner`, `AnomalyConfig`): only while a player is in the zone; one attempt every 3 s; zone cap 6; per-type caps; rarity weights Common 70 / Uncommon 22 / Rare 8; per-type respawn cooldown; spawn-point cooldown 30 s; points must match tags, be free and be at least `MinPlayerDistance` from every player (so spawns happen out of sight). Despawn: idle anomalies with no player nearby after 120 s; everything once the zone has been empty for 60 s.

| Anomaly | Rarity / danger | Behaviour | Capture |
| --- | --- | --- | --- |
| CTU-001 The Blob | Common / Low | Wanders; alerted then flees when a player is within 26 studs | 3 s, 20 studs, line of sight; held in place while captured |
| CTU-002 The Watcher | Uncommon / Moderate | Frozen while any player observes it; otherwise stalks the nearest player, disrupts their scanner on reach and relocates | 5 s, 16 studs, line of sight **and** the capturer must be observing it |
| CTU-003 The Void | Rare / High | Erratic jitter movement; pulses every 9–14 s, disrupting scanners within 26 studs for 3 s | 6 s, 18 studs, line of sight; slowed to 45 % while captured |

### Capture and inventory

`CaptureManager` (pure) owns the rules; `CaptureService` connects it to the engine.

- One capture session per player, one capturer per anomaly; a captured uid is claimed forever, so a reward can only be granted once.
- Start checks: alive, scanner equipped (the exact tool the server created for that character), not disrupted, not on cooldown, target available and not busy, inventory not full, in range (+2 tolerance), line of sight (server raycast), observation where required.
- During the channel (checked every 0.1 s) the same range/sight/observation conditions must hold, with 0.5 s grace for brief loss of sight/observation. Failure interrupts with a reason.
- Cooldowns: 3 s after success, 1.5 s after interruption, 0.5 s after release.
- Disconnect: the session is dropped and the anomaly freed. Anomaly removed mid-capture: the session is interrupted.
- Inventory (`CaptureInventory`): capacity 5 (`Equipment.Inventory.Capacity`), server-only, not saved; sent to the owner with `InventoryUpdate`.

### Observation trust model (Watcher)

The client sends `ObserveReport(lookVector)` about 4×/s while a Watcher is within 95 studs. The server never trusts "I see it": it accepts a report only if it is fresh (≤0.75 s), a unit vector, and the Watcher is within 70 studs, inside a 38° cone from the player's **server-side head position**, with a clear server raycast. A client can only lie about *where it is looking* (it could claim to look at a Watcher it is facing away from); it cannot observe through walls or from far away. Not reporting only makes the Watcher more dangerous for the cheater.

### Networking (new remotes)

| Remote | Direction | Args | Rate limit |
| --- | --- | --- | --- |
| `CaptureStart` | C→S | anomaly uid (string) | 6 / 3 s |
| `CaptureStop` | C→S | — | 10 / 3 s |
| `ObserveReport` | C→S | unit `Vector3` | 14 / 2 s |
| `CaptureFeedback` | S→C | kind (Started/Interrupted/Success/Rejected/Disrupted), data | — |
| `InventoryUpdate` | S→C | `{Capacity, Items}` | — |

All anomaly state is replicated as attributes (`AnomalyId`, `AnomalyUid`, `AnomalyState`, `CapturingUserId`, `PulseCount`); the client only presents it.

## Containment and breaches (Phase 4)

All numbers below live in `Server/Containment/ContainmentConfig` and can be changed there without touching code.

### Chambers

Each facility has two chambers (A, B), keyed `"<facilityId>:<slot>"`. `ContainmentManager` (pure) holds a chamber's `State` (Empty / Contained / Breached), the anomaly uid and id, and its stability. `ContainmentService` is the only writer.

- **Store:** the owner uses the transfer terminal prompt; if more than one anomaly is held, a chooser lists the inventory (`ContainmentChoose` → `ContainmentStore`). The server checks owner, distance (`InteractRange` 14 studs from the terminal), chamber empty and not breached, and that the uid is in that player's inventory. The item is *taken* (marked stored), so it cannot be stored twice or in two chambers.
- **Retrieve:** owner only, stability ≥ `RetrieveMinStability` (51, Stable or better), inventory has room. The uid goes back to the inventory.
- **View:** chamber state is written as attributes on the chamber room (`ChamberState`, `ChamberAnomalyId`, `Stability`, `StabilityStatus`, `ChamberNeed`, `NeedActive`) once a second; the contained anomaly is shown as an anchored, untagged model on the cell's `CellCore` attachment. The owner also receives a diffed dashboard snapshot (`ContainmentDashboard`), so it works even if StreamingEnabled has streamed the facility out.
- **Visitors** can see everything but every action is refused server-side (`NotOwner`); the client also hides the prompts on facilities it does not own (`MaxActivationDistance = 0` locally).

### Stability

0–100, banded by `Thresholds`: Secure 76–100, Stable 51–75, Warning 26–50, Critical 1–25, Breach 0.

- Each type has one maintenance need that starts at a random time `NeedInterval` (Blob 240–360 s, Watcher 200–320 s, Void 160–260 s) after the last service. While it is active, stability drains (`DecayPerSecond` 0.2 / 0.25 / 0.3). With no need active it recovers at `RecoverPerSecond` 0.5 up to 100.
- Servicing (hold the device prompt 1.5 / 2.5 / 3 s) ends the need, adds `Bonus` 15 and schedules the next need.
- Fair warnings: alert on need start, on Warning, and on Critical. Stability then stops at 1 and the chamber breaches only after `MinCriticalTime` (60 s) at Critical. Full drain from 100 takes several minutes.
- Owner away from the facility (beyond `HomeMargin`) → decay ×0.5, stability never below `AwayFloor` (1), and no breach; after returning there is a `ReturnGrace` of 60 s before a breach can happen.

| Anomaly | Need | Device | Notes |
| --- | --- | --- | --- |
| CTU-001 Blob | Feeding | Feeding hatch | Harmless wobble/slime manifestations at Critical (max 2, every 20 s); flees when escaped, no damage |
| CTU-002 Watcher | Surveillance | Surveillance panel | "Restore cameras"; freezes when observed; hurts only when unobserved and close |
| CTU-003 Void | Power | Stabilizer terminal | Pulses disrupt equipment (scanners, control-room lights flicker, power status) and deal pulse damage |

### Breach

When the manager reports `Breach`, `BreachService`:

1. Marks the chamber Breached (stability 0), opens the cell, scatters glass shards (`BreachDebris`), sets `Alarm` on room and facility (client strobe + alarm sound).
2. Spawns the **same uid** as an escaped anomaly (`AnomalyService:SpawnEscaped`, refuses duplicates) bounded to the facility plot + `BoundsMargin` 12. At most `MaxEscaped` 4 escaped in the server.
3. Alerts the owner (objective banner) and players within `NotifyRadius` 90 studs.
4. Reopens the uid for capture (`CaptureService:ReopenForRecapture`).

**Emergency recapture** uses the normal scanner, but the channel is `ChannelMultiplier` 1.6× longer. Several players may channel together (no Busy refusal); shared progress advances at `1 + HelperBonus × (helpers − 1)`; if everyone stops, progress resets after 3 s. On success the anomaly returns to the **owner's** chamber at `RecapturedStability` 70, cell and alarm restored, debris removed. No reward and no inventory change for anyone.

**Owner leaves mid-breach:** `OwnerLeftPolicy` "Remove" (default; escaped anomaly removed, facility rebuilt) or "Wild" (it becomes a normal wild anomaly, capturable by anyone).

### Damage (`DamageRules`)

Non-graphic `Humanoid:TakeDamage` only; on by default only for escaped anomalies (`InBreach`), off in the wild (`InWild`).

- Amounts: Blob 0, Watcher 15, Void 10 (pulse).
- Cooldowns: 4 s per attacker per player, 1.5 s per player from any source.
- Spawn protection 8 s after each spawn; no damage within 14 studs of a spawn, in the HQ, on the hub spawn pad or in the zone safe checkpoint.

### Networking (Phase 4 remotes)

| Remote | Direction | Args | Rate limit |
| --- | --- | --- | --- |
| `ContainmentChoose` | S→C | facility id, slot, inventory items | — |
| `ContainmentStore` | C→S | facility id, slot, uid | 6 / 5 s |
| `ContainmentDashboard` | S→C | owner's chamber snapshot | — |
| `ContainmentAlert` | S→C | kind, data | — |

Maintenance, retrieval and transfer use ProximityPrompts handled on the server.

### Studio debug hook

In Studio only, `ServerStorage.CTU_ContainmentDebug` (BindableFunction) supports `SetStability`, `Give`, `Store`, `Capture` and `State` to drive scenarios quickly. It is not created in live servers.

## Research economy (Phase 5)

All balance values are in `Shared/Economy/EconomyConfig` (frozen; shared so the client can show prices and the archive). Rules live in four pure modules under `Server/Economy`, tested in Lune; the two services only wire them to Roblox.

### Credits (Ledger)

- Every account change goes through `Ledger:Credit` / `Ledger:Debit` with a reason and is kept in a bounded log (50 entries). Amounts must be positive whole numbers; debits never go below zero.
- One-time rewards pass a `once` id (`Contract:<id>`); a second credit with the same id is refused (`Duplicate`).
- Accounts open on join with `StartingBalance` (500) and close on leave. Since Phase 6 the account is opened from the saved profile.

### Income

- `EconomyService` adds up time on Heartbeat and pays every `IncomeInterval` (5 s), not per frame. Rate per chamber = `Income[key] × stability / 100` when the chamber is Contained, else 0. Fractions carry over between payouts.
- `ContainmentService` publishes each chamber's rate as the `IncomeRate` attribute and in the dashboard snapshot.

### Upgrades

- `PurchaseUpgrade(id)` (validated string, 4 per 3 s). The server checks: known id, not owned, prerequisite owned, the player has a facility and is standing inside it, enough credits. Refusals are sent back as `EconomyFeedback`.
- `Upgrades:Effects` combines owned upgrades: scanner multiplier = the minimum (no stacking), capacity = the maximum, decay/disruption multipliers multiply, chambers listed as slots. `EconomyService.applyEffects` pushes them to `CaptureService:SetScanner/SetCapacity` and `ContainmentService:SetFacilityUpgrades/AddExpansionChamber`, again after a late facility assignment.
- Chambers C/D are built by `FacilityBuilder.buildExpansionChamber` in the rear expansion bay (`FacilityLayout.ExpansionChambers`), rigged like A/B, and removed when the facility is released. `LayoutValidator` checks they stay inside their bay and do not overlap.

### Research, contracts and ranks

- `ResearchService` listens to server events only: `CaptureService:OnCaptured` (also a discovery), `ContainmentService:OnStored` (also a discovery) and `OnMaintained`, `CaptureService:OnRecaptured` (helpers of another player's anomaly), `EconomyService:OnIncome` (XP per credit and the secure-chamber timer).
- `ScanDiscover(uid)` from the scanner is accepted only if the anomaly exists, is within `DiscoveryRange` (80) and in line of sight.
- Anti-farming: capture XP and contract progress count each uid once server-wide; recapture rewards only helpers, once per uid; contract rewards use once ids; first-containment XP once per species; the secure timer needs a continuous streak.

### Networking (Phase 5 remotes)

| Remote | Direction | Args | Rate limit |
| --- | --- | --- | --- |
| `PurchaseUpgrade` | C→S | upgrade id | 4 / 3 s |
| `ScanDiscover` | C→S | anomaly uid | 10 / 5 s |
| `EconomyUpdate` | S→C | balance, earned, income/min, owned, research snapshot (sent only when changed, ≤ 2 per s) | — |
| `EconomyFeedback` | S→C | kind (Purchased, Refused, ContractComplete, RankUp, Discovered), data | — |

### Debug tools in published servers

`DebugAccess.enabled()` is the only gate: it needs `RunService:IsStudio()` **and** `Config.DEBUG`. Both debug hooks (`CTU_ContainmentDebug`, `CTU_EconomyDebug`) are BindableFunctions in ServerStorage, which clients cannot see, and no remote carries a debug command. `tests/specs/debug.spec.luau` checks the gate, the remote list and that services use `DebugAccess` rather than calling `IsStudio` themselves. `CTU_EconomyDebug` supports `Grant(player, amount)` and `State(player)`.

## Saved progress (Phase 6)

Rules are pure modules in `Server/Data` (tested in Lune with a mock DataStore); `DataService` wires them to Roblox.

### Profile schema (Version 1)

| Section | Contents |
| --- | --- |
| `Version`, `SavedAt`, `SaveCount` | schema version, last save time, number of saves |
| `Economy` | `Balance`, `Earned`, `Spent`, `Once` (one-time reward ids), `Owned` (upgrade ids) |
| `Research` | `Xp`, `Discovered`, `Contained`, `Contracts` (progress, done, counted uids), `ResearchCarry`, `Helped` |
| `Inventory` | `Capacity`, `Items` (`Uid`, `AnomalyId`, `CapturedAt`) |
| `Chambers` | by slot A–D: `Uid`, `AnomalyId`, `State` (Contained/Breached), `Stability`, `NeedActive` |
| `Tutorial` | `Step`, `Done`, `Skipped` |
| `Settings` | `ReduceMotion`, `ShowHints`, `HudScale` (0.8–1.3) |

No plot or facility number is stored: chambers are saved by slot and rebuilt on whichever plot the player gets. `ProfileSchema.migrate` upgrades older versions step by step; `reconcile` drops unknown fields, fills defaults, clamps numbers (`MaxBalance`, `MaxXp`) and removes ids that are not in the catalog.

### Protection

- **Namespaces:** `DataConfig.StoreNames`, chosen by `Data/StoreChoice` (pure, Phase 7E): DEV for Studio, PROD only for a live place listed in `ProductionPlaceIds` (empty until release), ALPHA for every other live server (the private alpha). An unpublished place uses `MemoryStore` (in memory, lost on stop).
- **Session lock:** `ProfileStore` writes `Lock = { Session, Time }` (session = job id + GUID) inside `UpdateAsync`; another server waits (`LockRetries` × `LockRetryDelay`) and a lock older than `LockTimeout` (600 s) is treated as stale. Every save checks the lock is still ours; if not, the player is kicked rather than overwriting newer data.
- **Retries:** failed requests retry with backoff `BackoffBase × 2^(n-1)`, capped at 16 s, up to 5 attempts, after waiting for `GetRequestBudgetForRequestType`.
- **Failed load:** status `Failed` with RETRY / LEAVE; the player is never given a blank profile that could overwrite the real one, and nothing is saved for them. Captures are refused (`NotReady`) until the profile is loaded.
- **Saving:** autosave every 120 s (players spread 4 s apart), on leave (snapshot taken by `DataService:Capture` before services forget the player), and in `BindToClose`. Saves increment `SaveCount`.

### Load order

`DataService` loads the profile, then `ProfileSections.applyAccount` (economy, research, inventory), `EconomyService:ApplyEffects` (upgrades, chambers C/D) and `ContainmentService:RestoreChambers` (`ProfileSections.applyChambers` → Restored / Recovered / Kept / Dropped). `TutorialService` reads `GetSection("Tutorial")` after `OnLoaded`.

### Offline rules (`OfflineRules`)

No time-based effects: no decay and no income while away. Contained chambers return with the saved stability and need plus the normal return grace. A chamber that was breached when saved returns contained at `BreachRecoveryStability` (35 %) with its need active and no rewards. The escaped anomaly is removed from the world on leave and never released to the wild, so its uid stays unique.

### UI framework (client)

`Ui/Theme` holds colours, fonts, sizes and the player's settings (with a `SettingsChanged` event); `Ui/Components` builds buttons, chips, rows, lists, tabs, progress bars, windows and confirmation dialogs. Windows update rows in place. `Hud.scaled` applies a UIScale from the viewport (0.7–1) times `HudScale`. Controllers: `HudController`, `ProfileController` (loading/failed overlay, settings), `EconomyController` (terminal), `InventoryController` (cells), `ContainmentController` (dashboard).

### Networking (Phase 6 remotes)

| Remote | Direction | Args | Rate limit |
| --- | --- | --- | --- |
| `ProfileStatus` | S→C | status (Loading, Loaded, Retrying, Failed), { Message, Settings } | — |
| `ProfileRetry` | C→S | none | 2 / 10 s |
| `UpdateSetting` | C→S | key (one of the settings), value (checked against `SettingsSpec`) | 10 / 5 s |
| `TutorialUpdate` | S→C | { Active, Step, Count, Title, Text, Done, Skipped } | — |
| `TutorialAction` | C→S | Skip, OpenedShop, Restart | 6 / 5 s |

### Studio debug hook

`CTU_DataDebug` (Studio only, through `DebugAccess`): `State`, `Save`, `Peek`, `PeekId`, and `Reload [userId]`, which saves and releases the profile, clears the player from every service, assigns a **different** plot and loads the profile again, so reconstruction can be tested in a single-player session.

## Anomaly expansion (Phase 7A)

- **Adding a species** needs no new gameplay code beyond its behaviour: a definition in `AnomalyDefinitions` (rarity, spawn rules, capture spec, containment requirements and instructions), a pure behaviour in `Anomalies/Behaviors`, a model builder in `AnomalyModels`, and config keys (`EconomyConfig.Income`, `Experience.Capture`, `ContainmentConfig.Requirements` / `Damage`, optional `AnomalyAudio`). `anomalies7a.spec` fails if any key is missing.
- **Spawning:** `AnomalySpawner.Choose` picks a tier by weight among tiers with an eligible species, then a species evenly, then a point. Spawn points carry `Light` (0–1 from the nearest enabled lamp, `ZoneLayout.LightReach`) and `Depth`; a rule with no measurement fails.
- **Capture gates (CaptureManager):** `Unidentified` while `Concealed` (disguised Mimic), `ScannerTooWeak` below `Capture.ScannerTier` for wild captures. Scanner tier comes from the equipped scanner upgrade (`Equipment.ScannerTiers`).
- **Perception:** `PlayerView.Scanning` and `Lit` = looking at it (client look report, checked for range, cone and line of sight) while holding a scanner. `Perception.Lamps` lists zone lamps. Decisions may set `Grow` (Shard crystal) and `Disguised` (Mimic).
- **Containment extras:** `CrystalGrowths` (pure) issues ids per chamber; `ContainmentService` builds the crystals with prompts, checks owner and range, and calls the normal maintain only on the last removal. The contained Mimic shows its disguise while Verification is needed.
- **Animation:** jointed parts hang on Motor6Ds named `Joint`; the client sets `Motor6D.Transform` (no server or network cost). Contained models anchor only the root.
- **Statistics:** `Progression.RecordStat` (Encounters, Captures, Contained; deduped per individual per session; first-seen time), saved as `Research.Stats`.
- **Zone access:** `Shared/ZoneAccess` (pure, shared by server and client). Since Phase 7B, `ZoneService` enforces it at the lift and with a sweep; `ZoneAccess.describe` turns missing requirements into player-facing lines.
- **Studio hook:** `ServerStorage.CTU_AnomalyDebug` (`Spawn`, `List`), behind `DebugAccess` like the others.

## The Hollow Mines and zones (Phase 7B)

- **Zones:**
  - `WorldService:GetZones()` returns every built zone (Blackwood, HollowMines), each with spawn points, safe areas and an entrance.
  - `AnomalyService` runs a spawn loop per zone, using that zone's tags and max active count.
  - `BreachService.buildSafeAreas(zones)` keeps anomalies out of every zone's checkpoint.
- **Mine geometry:**
  - `MineLayout` is a character grid: walls, tunnels, the cavern, the safe entrance. It also lists spawn points, props, notes and work lights.
  - `MineBuilder` merges runs of wall, floor and ceiling into long parts, so the mine stays near 840 parts.
  - `LayoutValidator.checkMine` checks connectivity from the lift and that spawn points, props, notes and lights are placed correctly.
- **Lifts:**
  - `MineBuilder.buildHubLift` builds the headframe. Panels carry `LiftTo` and `LiftLabel` attributes.
  - `ZoneService` adds the prompts. `RequestLift` refuses with `NoLift`, `NotAlive`, `TooFar` (14 studs), `Cooldown` (2.5 s) or `Denied`; when refused, it fires `ZoneFeedback` with the missing lines.
  - Travel: `ZoneFeedback "Travel"`, then a 0.45 s fade, `RequestStreamAroundAsync`, and `PivotTo` to the arrival point.
  - `ZoneService:Sweep()` (every 1 s) returns players in a gated zone who lack access, so a client-side teleport gains nothing.
- **Decoys:**
  - Echo decoys are ordinary anomaly records with `Decoy = true` and a `Source` id. They are never counted in active limits, never captured or discovered, and are removed with their source.
  - `Behaviors/Echo` returns `Echo` (spawn a decoy or call), `Dissolve`, `Fade` or `Collapse`.
  - `dissolve` sets the `FalseSignal` attribute so the client can play the burst.
  - The concealed label (`Capture.ConcealedLabel`) reuses the Mimic's `RequiresReveal` path.
- **Alarm:** the server sets the `Alarm` attribute. The client's `AmbienceController` plays a beep pattern from `AnomalyAudio.Alarm` and shows a red screen frame as a visual fallback.
- **Studio hooks:**
  - `CTU_ResearchDebug` (`Discover`, `AddXp`, `Zones`) and `CTU_EconomyDebug` `Buy`.
  - `phase7b.spec` scans the server source and fails if any `CTU_*` hook is created without the `DebugAccess` guard.

- **Phase 7B completion (2026-12-09):**
  - **Slam (Colossus):**
    - `Behaviors/Colossus` returns `Windup` (centre and radius, locked at the start) and later `Slam`.
    - `AnomalyService` publishes `SlamCenter`, `SlamRadius` and `SlamWindup` and bumps `SlamWarn`. On impact it bumps `SlamCount` and calls the pulse and attack listeners with the centre and radius.
    - Hits are decided at impact: CaptureService disrupts in-radius captures, and BreachService deals damage only while escaped.
    - The client draws the ring and fill, the knockback for its own character, the shake and the sounds.
  - **Reinforced storage:** `ContainmentConfig.Requirements[*].RequiresReinforced`. `ContainmentService:SetModifiers` passes `Reinforced` from owned upgrades, and `ContainmentManager.Store` refuses with `NeedsReinforced`.
  - **Integrity need:**
    - `ChamberLayout.Consoles` (the `IntegrityPanel` in front of the cell, one part, its own indicator).
    - The check (`CheckDevice`) is allowed only while the need is active and unchecked, and records `CheckedNeedSince`.
    - Cracks reuse the crystal growth tracker (`CrackName`, `structuralCrack` model). The last repair maintains the chamber.
  - **Breach false signals:**
    - An escaped Echo's decoys are placed by `breachDecoySpot` inside the escape bounds and carry `Area`, so they stay there.
    - `GetCaptureInfo` marks them `FalseSignal`, and `CaptureManager.CanStart` refuses them before any other capture check.
  - **Contract filters:** `Progression` contracts may set `Rarity` (looked up through a `rarityOf` map from the definitions) and `Zone`. `ZoneService` reports `ResearchService:ZoneEntered` after a lift ride.
  - **Mine lights:** `ZoneInfo` marks the mine `Enclosed` with its `ModelName`. `AnomalyEffectsController.setZoneLights` disables its lights on clients whose player is not in it.

## Site Zero and high-tier anomalies (Phase 7C)

- **Site Zero geometry:**
  - `SiteZeroLayout` is a character grid like `MineLayout`, with spawn points, sites, lights, notes and hidden panels.
  - `SiteZeroBuilder` reuses `MineBuilder.buildShell` (merged wall, floor and ceiling runs) with concrete styles, then builds each site kind.
  - `LayoutValidator.checkMine` validates it too.
  - False panels have collision, query and touch off; a vent grille is the visual hint.
- **Zone arrivals:**
  - `ZoneService.Arrivals` maps each zone to its `Down` arrival (inside) and `Up` arrival (at its hub lift).
  - A "Hub" panel returns a player to the hub lift of the zone it stands in, and the sweep uses the same table.
  - `MineBuilder.liftCage` labels its prompt from the `LiftObject` attribute.
- **Access:** `ZoneAccess.Requirements.Upgrades` lists facility upgrades. Missing ones report as `Equipment`. Site Zero requires `ReinforcedContainment`.
- **Attack shapes:**
  - `shared/Anomalies/AttackShapes` defines circles and lanes, with `contains`, `escapeDistance` and angle encoding.
  - A `Windup` decision may carry `AttackKind`, `Lanes`, `LaneWidth` and `LaneLength`.
  - `AnomalyService` publishes `AttackKind`, `AttackLanes`, `AttackLaneWidth` and `AttackLaneLength` with the slam attributes.
  - On impact, circles go to the pulse listeners as before. Lanes go to `OnShapedPulse`, and both go to the attack listeners with `info.Shape` and `info.Kind`.
  - CaptureService disrupts, and BreachService damages, only players inside the shape.
- **Blackouts:**
  - `BlackoutWarn` sets `BlackoutRadius` and bumps the `BlackoutWarn` attribute.
  - `Blackout` bumps `BlackoutCount` and calls `OnBlackout(position, radius, scannerDuration)`; CaptureService disrupts scanners in range.
  - Clients disable lights in range inside the zone model and add a temporary `ColorCorrectionEffect`.
- **Behaviours:**
  - `Behaviors/Eclipse`: blackout and flare timers in `agent.Data`; hovers at `KeepDistance`.
  - `Behaviors/Unknown`: `choose` never repeats a pattern and offers Collapse only up close; `attack` builds the shape; the strike copies the pending shape exactly; a slip after a Collapse, never while held.
- **Spawn conditions:** `SpawnRules.Chance`, rolled once per check in `AnomalySpawner.Choose`, and `MinZonePlayers`, checked against `WorldState.ZonePlayers`.
- **Ordered maintenance:**
  - `Requirement.Steps` is a list of `{Device, Label, HoldDuration}`.
  - `ContainmentManager.stepsOf` wraps the Colossus's single `CheckDevice`.
  - Progress is `StepsFor` (the need's `NeedSince`) and `StepCount`.
  - `Step` refuses with `WrongDevice`, `NotNeeded`, `AlreadyDone` or `OutOfOrder`. `Maintain` refuses with `StepsPending` only for explicit `Steps`.
  - Marks (cracks, tears) appear once all steps are done; `ChamberLayout.isMark` gives floor marks their range check from the last mark's position.
- **Storage modifiers:** `BackupPower` joins `Reinforced`; `Store` refuses with `NeedsBackupPower`. A second console, `EnergyConsole`, stands in front of every cell.

## World events (Phase 7D)

- **Modules:**
  - `shared/Events/EventDefinitions`: schedule, protection and per-event data (weight, cooldown, duration, minimum players, colour, reward, tuning). `scaled(spec, players)` sizes targets: Base + PerExtraPlayer × (players − 1), capped at Max.
  - `server/Events/EventScheduler` (pure): `Due`, `Pick` (weighted among eligible events off cooldown), `Begin` (refuses "Busy"), `Advance` (Warning → Active → expired) and `Finish` (sets the cooldown and the next gap of 20–35 min).
  - `server/Events/EventRun` (pure): objectives, contributions keyed by UserId with per-object tokens, `Rescale` (only lowers, never below progress), `MinScore` (capped at the total target), `Payouts` and `MarkPaid`.
  - `server/Events/EventRules` (pure): beginner check, eligibility from server facts, surge zone choice, crisis target, strike targets and hit test.
  - `server/Services/EventService` (Priority 89): ticks once a second; builds and removes event objects in `workspace.WorldEvent`; applies and clears each event's effect; pays through the ledger; debug hook `CTU_EventDebug`.
  - `client/Controllers/EventController`: event card in the HUD status column, notices, result toast, power-failure dim.
- **Engine hooks:**
  - `ContainmentManager:SetPressure(p)` and `GetPressure()`: a drain applied in `Tick` after recovery, to stability above `Floor`, × `BackupPowerMultiplier` with Backup Power, skipping `Exempt` facilities.
  - `ContainmentManager:BringNeedsForward(facilityId, within, now)` makes needs due sooner (never later).
  - `World.canAssist(key, facilityId)` lets non-owners `Maintain` and `Step`; `Store` and `Retrieve` stay owner-only. `ContainmentService:SetAssistRule(fn)` installs it during a crisis.
  - `AnomalySpawner:SetWeightMultipliers` multiplies tier weights inside `Choose` (eligibility, caps and conditions unchanged). It is reached through `AnomalyService:SetZoneWeightMultipliers(zone, mults)`; `AnomalyService:ZoneAt(position)` names the zone a point is in.
  - `ResearchService:GrantXp(player, amount)` grants XP and reports ranks like any other XP.
- **Contributions:**

  | Event | What counts |
  | --- | --- |
  | Power Failure | A generator prompt (server checks phase, alive and 14 studs) |
  | Crisis | `OnMaintained`, and `OnRecaptured` (each helper, token per anomaly) |
  | Surge | `OnCaptured` in the surge zone |
  | Collapse | Tear and pylon prompts |

- **Networking:**
  - Remote `WorldEvent` (server → client) carries `State` (sent on change, with server-time `StartsAt`/`EndsAt`, objectives, your score and `MinScore`), `Clear`, `Announce` and `Result`.
  - ReplicatedStorage attributes: `WorldEvent` (active event id) and `CrisisAssist` (bool).
- **Studio debug hook:** `ServerStorage.CTU_EventDebug` takes `Start(id, warningSeconds, zone?)`, `Status`, `Interact(playerName, objectName)`, `End(outcome)`, `Expire`, `Next(seconds)` and `Strike`. It is gated like the other hooks (DebugAccess).

## Balance simulations (Phase 7E)

Offline tools in `tests/sim`, run with Lune. They are not part of the game and change no game data.

- `Rarity.luau`: agent model of players walking between the real spawn points of a built zone, driving the real `AnomalySpawner` every 3 s. Counts spawns per zone hour and meetings per player hour; overrides (cooldowns, chances) apply to copies of the definitions only.
- `Progression.luau`: an efficient fresh player over 25 hours, using the real `Ledger`, `Progression` and `Upgrades` with `EconomyConfig`, `ZoneAccess`, `ContainmentConfig` and `EventDefinitions`; meetings come from `Rarity`.
- `Proposal.luau`: the proposed values (docs/BALANCE_REPORT.md), applied to copies only.
- `run.luau` prints the report tables; `scaling.luau` sweeps the proposed player-count cooldown scaling.
- `tests/specs/phase7e.spec.luau` runs short smoke versions so the tools keep working, and checks the proposals are not applied.

## Coding conventions

- `--!strict` in every file; tabs; 120-column lines (StyLua enforces).
- Services are named `<Thing>Service`, controllers `<Thing>Controller`.
- Use `Logger.new("Name")`, not bare `print`, so output is filterable.
- Keep tunable numbers in config modules, not scattered literals.

## Decision log

| # | Date | Decision | Reason |
| --- | --- | --- | --- |
| 1 | 2026-12-07 | Rojo + Rokit, with pinned versions in `rokit.toml` | Free, standard for Roblox; identical tools on every machine. |
| 2 | 2026-12-07 | `src/shared`, `src/server`, `src/client` mapped to ReplicatedStorage, ServerScriptService, StarterPlayerScripts | Clear split of trust boundaries; server code never replicates to clients. |
| 3 | 2026-12-07 | Single entry script per side plus a Loader with Init/Start phases | Predictable start-up order, no circular requires, failures isolated per module. No third-party framework, to avoid external dependencies. |
| 4 | 2026-12-07 | All remotes declared in one shared file; server handlers must go through `NetService:Connect` with a validator and rate limit | Makes it hard to add an unvalidated remote; one place to audit the network surface. |
| 5 | 2026-12-07 | Selene + StyLua required before commit | Catches mistakes early; consistent formatting for reviews. |
| 6 | 2026-12-07 | `.gitattributes` stores text with LF endings | Clean diffs between Windows and other machines. |
| 7 | 2026-12-07 | World and facilities generated at runtime from Luau layout tables, not hand-built in the place file | Layouts are configurable, versioned and reviewable in Git; every plot is identical by construction. Cost: not visible in edit mode. |
| 8 | 2026-12-07 | Facility ownership held only in server tables; attributes are display copies | Clients can't influence ownership; one source of truth. |
| 9 | 2026-12-07 | Released facilities are destroyed and rebuilt from the layout | Guarantees a clean plot for the next owner without tracking individual changes. |
| 10 | 2026-12-07 | `AuthorizeModification` gate for all future facility changes | One place to enforce "only the owner can change their facility". |
| 11 | 2026-12-07 | Studio Baseplate template's `Baseplate` part and SpawnLocations are removed at runtime | They would overlap the generated ground and spawn players in the wrong place. |
| 12 | 2026-12-07 | Server loads characters itself (`CharacterAutoLoads = false`) and places them at the facility in `CharacterAdded` | Removes the HQ flash; one place owns spawn logic. Per-plot SpawnLocations were rejected (cannot target one player). |
| 13 | 2026-12-07 | Lune (free, MPL-2.0, pinned via Rokit) for automated tests against the Rojo-built place | Tests world building, ownership and validation without Studio; no new runtime dependency in the game. |
| 14 | 2026-12-07 | Ownership logic and layout checks split into pure modules (`FacilityRegistry`, `LayoutValidator`) | Unit-testable without the engine; services stay thin. |
| 15 | 2026-12-07 | Geometry budgets enforced by tests; `CanTouch` off on all world parts | Keeps mobile cost visible and stops silent growth. |
| 16 | 2026-12-07 | Security doors prepared as tagged, inactive slots; facilities stay open to visitors | Later door feature only adds behaviour; layout and ownership checks are already in place. |
| 17 | 2026-12-07 | Exploration zone generated from a seeded layout, attached to the hub through the existing gate | Same benefits as #7; seed keeps every server identical and tests deterministic. |
| 18 | 2026-12-07 | Anomaly AI, spawning, capture and inventory as pure modules; services only adapt them to the engine | Unit-testable in Lune (state transitions, limits, multiplayer races) without Studio. |
| 19 | 2026-12-07 | AI runs on a 0.2 s scheduler with per-type think intervals and dormancy; movement via AlignPosition on a server-owned root | No per-frame scripts; physics handles smooth motion; clients can't move anomalies. |
| 20 | 2026-12-07 | Watcher observation verified on the server (fresh report + view cone from server head position + raycast) | Requirement: never trust the client's claim of observation. |
| 21 | 2026-12-07 | Capture is a server-held channel; one capturer per anomaly; uids claimed once | Prevents duplicate rewards and multiple claimants. |
| 22 | 2026-12-07 | Procedural models from parts only; no Toolbox assets or scripts | Original look, no copyrighted characters, no untrusted code. Only a built-in Roblox particle texture is used. |
| 23 | 2026-12-07 | Obstacle avoidance by steering (sphere casts per decision) instead of PathfindingService | Bounded cost (≤9 casts per decision), no path requests or waypoints to manage; open forest rarely needs full paths. |
| 24 | 2026-12-07 | Containment rules in a pure `ContainmentManager`; engine glue in `ContainmentService`/`BreachService` | Same pattern as #14/#18: every rule (bands, decay, breach, ownership) is unit-tested in Lune. |
| 25 | 2026-12-07 | Breach needs ≥60 s at Critical, is paused while the owner is away and has a 60 s grace on return | Fair warnings: a breach is never instant or caused while the owner cannot react. |
| 26 | 2026-12-07 | An escaped anomaly keeps its uid and goes back to the owner's chamber | No duplicates and no way to farm recaptures for rewards. |
| 27 | 2026-12-07 | Cooperative recapture with shared progress instead of one capturer | Brief asks for cooperation; helpers speed it up but earn nothing. |
| 28 | 2026-12-07 | Chamber state as attributes plus an owner-only dashboard remote | Attributes let everyone see chambers; the remote keeps the owner's dashboard working under StreamingEnabled. |
| 29 | 2026-12-07 | `ContainmentGlass` uses SmoothPlastic (Transparency 0.68) instead of Glass material | Roblox does not draw transparent parts behind Glass material, which hid the contained Blob. |
| 30 | 2026-12-07 | Facility part budget raised 310 → 340 | Chamber devices, cell and camera added 13+ parts per chamber; still tested. |
| 31 | 2026-12-07 | Economy rules as four pure modules (Ledger, Income, Upgrades, Progression) behind two services | Same pattern as capture and containment: every rule is unit-tested in Lune without Roblox. |
| 32 | 2026-12-07 | Once-ids in the ledger for every one-time reward | Duplicate rewards are refused at the single place money enters, whatever the caller does. |
| 33 | 2026-12-07 | Purchases only while standing in your own facility | Matches "upgrade your facility" and stops buying for (or from) another player's plot. |
| 34 | 2026-12-07 | Scanner upgrades use the best multiplier, not the product | Brief: bonuses must not stack. |
| 35 | 2026-12-07 | Chambers C/D built in the existing rear expansion bay at purchase time | Bays were reserved in Phase 2; nothing is pre-built or hidden, and release removes them. |
| 36 | 2026-12-07 | Discovery = server-validated scan (range + sight), capture, or storing the species | The client can only report what it aims at; the server decides. Storing counts so the archive is never behind the chambers. |
| 37 | 2026-12-07 | Income paid every 5 s from a Heartbeat accumulator; UI state sent only when changed, at most twice a second | Low network and CPU cost; no per-frame work. |
| 38 | 2026-12-07 | One `DebugAccess` gate for all debug tools | One place to audit; a test fails if a service checks `IsStudio` on its own. |
| 39 | 2026-12-07 | Control-room console prompt requires line of sight | It reached through the wall and hid chamber B's F-key maintenance prompts (Roblox shows one prompt per key). |
| 40 | 2026-12-07 | Full-screen panels drawn above HUD widgets (ZIndex 5), toasts above both (10) | The scanner readout overlapped the research terminal. |
| 41 | 2026-12-08 | Own DataService (session lock in the record, `UpdateAsync` only) instead of a third-party profile library | Brief: no untrusted dependencies; the rules are small and fully tested with a mock store. |
| 42 | 2026-12-08 | Separate DEV and PROD stores chosen by place id allow-list | Studio and test places can never touch real player data. |
| 43 | 2026-12-08 | A failed load shows Retry/Leave and saves nothing | Never overwrite a real profile with defaults. |
| 44 | 2026-12-08 | Chambers saved by slot, no plot number | Facility can be rebuilt on any free plot. |
| 45 | 2026-12-08 | No offline decay or income | Deterministic, no reason to log off at a good moment, no punishment for being away. |
| 46 | 2026-12-08 | Breach on leave becomes recovery (35 %, need active, no rewards) | Disconnecting during a breach must never beat recapturing (70 %). |
| 47 | 2026-12-08 | Tutorial steps checked on the server from game facts | Cannot be skipped by a modified client except through the explicit Skip; works per player. |
| 48 | 2026-12-08 | Shared Theme + Components for all windows; rows updated in place | Consistent look; less work per update (closes the rebuild issue #26). |
| 49 | 2026-12-08 | Small parts and most lights do not cast shadows | Shadow lights: hub 22 → 7, facility 13 → 6, with the same look. |
| 50 | 2026-12-08 | Debug reload reassigns to a different plot and respawns through SpawnService | Tests reconstruction on another plot without a second player. |
| 51 | 2026-12-08 | Rarity weight per tier, shared among the tier's species | New species do not dilute Commons; beginner odds stay 70 %. |
| 52 | 2026-12-08 | Spawn rules measured on spawn points at build time (light, depth) | Cheap, deterministic, testable in Lune; no runtime light queries. |
| 53 | 2026-12-08 | Scanner tier gates wild captures only | Rare species need progress; anyone can still help end a breach. |
| 54 | 2026-12-08 | "Lit" = looking at it with a scanner (lamp cone), not real light sampling | Same trusted path as the Watcher; Roblox has no light query API. |
| 55 | 2026-12-08 | Mimic disguise is a generic worker with no text; disguised Mimics cannot be captured or discovered | Never impersonates players; reveal is the skill. |
| 56 | 2026-12-08 | Crystal growths are ids in a pure tracker; maintain once on the last removal | Cannot duplicate rewards or be farmed. |
| 57 | 2026-12-08 | Anomaly animation on the client via Motor6D.Transform | Distinct motion with zero server/network cost; range-limited for mobile. |
| 58 | 2026-12-08 | Sounds only from files shipped with Roblox, in a config table | Free, no uploads; swapping in uploaded assets later is a one-line change. |
| 59 | 2026-12-08 | Archive statistics added to Research as an optional field; schema stays Version 1 | Old profiles load unchanged; reconcile cleans bad values. |
| 60 | 2026-12-08 | Zone access rules defined now, future zones marked not built | UI and save data ready; no unfinished zones reachable. |
| 61 | 2026-12-08 | The mine is built from a character grid with merged runs | Easy to edit and validate in Lune; low part count. |
| 62 | 2026-12-08 | Lift teleport checked on the server, plus a 1 s sweep of gated zones | Clients cannot skip requirements by moving themselves. |
| 63 | 2026-12-08 | Echo decoys are anomaly records flagged `Decoy` | Reuses spawning, scanning and replication; excluded from limits, capture and discovery. |
| 64 | 2026-12-08 | Decoys appear only at the zone's hidden spawn points, never twice at the same one | Always reachable, never inside geometry; misleading but fair. |
| 65 | 2026-12-08 | Breach alarm as a client beep pattern from a shipped sound, plus a screen frame | No uploads; still noticeable with the sound off. |
| 66 | 2026-12-08 | Spawn tests run per built zone | Species may live in some zones only (the Echo is mines-only). |
| 67 | 2026-12-08 | Chamber devices respaced to 7 slots | Room for the sound suppressor without overlap. |
| 68 | 2026-12-08 | A test scans the source to check debug hooks are guarded | A new hook cannot reach published servers by mistake. |
| 69 | 2026-12-09 | Colossus slam centre locked when the wind-up starts; hit decided at impact | Telegraph is honest: leaving the shown ring always avoids the hit. |
| 70 | 2026-12-09 | Slam radius / walk speed must stay under 75 % of the wind-up time (tested) | Every slam stays avoidable after tuning changes. |
| 71 | 2026-12-09 | Reinforced storage checked in `ContainmentManager.Store` | One server rule for the remote and the debug path; pure and testable. |
| 72 | 2026-12-09 | Integrity check is a console in front of the cell | The wall device row is full; one part keeps the facility budget. |
| 73 | 2026-12-09 | Breach false signals placed inside the escape area and refused as `FalseSignal` | Misleading during a breach but never rewarding. |
| 74 | 2026-12-09 | Contracts filter by rarity and zone instead of new event types | "Contain any Epic" and "enter the mines" without per-species code. |
| 75 | 2026-12-09 | Clients switch off lights of enclosed zones they are not in | Hub players do not pay for 40 mine lights; atmosphere unchanged inside. |
| 76 | 2026-12-09 | Mine trimmed by spacing sleepers and rocks, not by removing lights or props | Saves parts without losing the mine's look. |
| 77 | 2026-12-10 | Facility headroom made by trimming trim, housings and fixtures, never devices or lights | 28 parts of headroom without losing any function; budgets stay test-enforced. |
| 78 | 2026-12-10 | Site Zero reuses the mine's grid, shell builder and validator | One proven pipeline for enclosed zones; merged runs keep it at 381 parts. |
| 79 | 2026-12-10 | Shared `AttackShapes` for server hits and client warnings | What the warning draws is exactly what the server tests, so every attack stays avoidable. |
| 80 | 2026-12-10 | The Unknown's strike copies the announced pending attack | No re-aiming after the telegraph; dodging always works. |
| 81 | 2026-12-10 | Rarity conditions as data (`Chance`, `MinZonePlayers`) in `SpawnRules` | Extremely rare spawns are configurable without code changes. |
| 82 | 2026-12-10 | Ordered maintenance steps generalise the Colossus integrity check | One path for single and multi-stage needs; the Colossus behaves exactly as before. |
| 83 | 2026-12-10 | Lift arrivals in one `ZoneService.Arrivals` table | Several zones and hub lifts without per-zone code; the sweep returns players to the right lift. |
| 84 | 2026-12-10 | Eclipse scanner disruption (2.5 s) kept under `Recapture.ProgressResetAfter` (3 s), breach blackout every 14 s (tested) | A blackout pauses a recapture instead of resetting it; a solo recapture is always possible. |
| 85 | 2026-12-10 | World events split into pure scheduler, run and rules modules plus one service | Scheduling, rewards and eligibility are unit-tested without the engine; the service only wires them up. |
| 86 | 2026-12-10 | One major event at a time, per-event cooldowns, 20–35 min gap | No stacking; events stay special. |
| 87 | 2026-12-10 | Contributions keyed by UserId with per-object tokens; one payout per UserId per run | No double rewards, and a rejoin keeps a player's score. |
| 88 | 2026-12-10 | Rewards need `MinScore` contributions, capped at the run's total target, and presence at the end | No AFK rewards, while a solo player can always qualify. |
| 89 | 2026-12-10 | Beginners (rank < 2 or in the tutorial) are exempt from event pressure, and events needing veterans are not picked without them | Events never punish new players. |
| 90 | 2026-12-10 | Crisis assist covers maintenance only (`canAssist`); storage and transfer stay owner-only | Helping can never remove or take an owned anomaly. |
| 91 | 2026-12-10 | Surge multiplies tier weights only (Rare, Epic, Legendary); eligibility, caps, zones and scanners unchanged | More rare encounters without bypassing progression or population limits. |
| 92 | 2026-12-10 | Collapse strikes target players, wait 2.5 s and hit only if the same run is still active | Telegraphed, dodgeable damage that cannot hit after an event ends. |
| 93 | 2026-12-10 | Live servers not listed in `ProductionPlaceIds` use a separate ALPHA store (`StoreChoice`, unit-tested) | Alpha testers never share profiles with Studio sessions, where debug hooks can grant credits; PROD stays unreachable. |
| 94 | 2026-12-10 | Balance is measured with simulations built on the real modules (`tests/sim`), and proposals live in a sim-only `Proposal` module until approved | Numbers stay comparable between current and proposed rules, and nothing changes in the game without approval. |
| 95 | 2026-12-10 | Transfer to the Archive retires the uid on the server (a frozen sentinel in `CaptureInventory`) and pays nothing; only inventory items, at the owner's own facility, with the confirmed species id | Removal can never be repeated, reversed on that server or farmed; the dialog's identity check stops a stale UI archiving the wrong specimen. |
| 96 | 2026-12-10 | Duplicate research is computed per facility in `Income.rates` (sorted by stability-weighted base rate) and shared by the payout, the dashboard and the chamber attributes | One formula everywhere, so the dashboard multiplier always matches what is paid. |
| 97 | 2026-12-10 | Applied Research is a chain of 15 ordinary upgrades (`Series`, `Level`) generated in `EconomyConfig`; the summed bonus is clamped by `MaxResearchBonus` (30 %) when paid | Reuses ownership, saving and purchase validation, and the cap keeps long-term income bounded. |
| 98 | 2026-12-10 | Expansion chambers may be turned (`Turn`); door trims are placed in the room frame and the validator uses the turned footprint | Two more chambers fit the east wing without enlarging the plot. |
| 99 | 2026-12-10 | Legendary/Mythic cooldowns are "active" in `AnomalySpawner`: advanced inside `Choose` by elapsed time (≤ `MaxStep`) × eligible-player scale, and started part-way on a new server | Rarity is per eligible exploration time; empty zones, pauses and server hopping never make them sooner. |
| 100 | 2026-12-10 | Player scaling is linear (×1 per extra eligible player, cap ×8) and eligibility needs dwell time and movement (`ZonePresence`) | Each player's encounter rate is independent of server size, so groups are not penalised and alts give their owner nothing. |
| 101 | 2026-12-10 | Rarity tier weights are fixed per zone; a roll on a tier with nothing eligible spawns nothing | The weight table means what it says; capped Commons no longer turn into extra Rares. |
| 102 | 2026-12-10 | Irreversible actions request an early save through a pure scheduler (`PrioritySave`: 5 s delay, ≤ 1 per player per 30 s, paused below 20 UpdateAsync budget); a per-profile `Saving` flag serialises all saves | Shrinks the archive rollback window from 2 min to about 5 s for at most 16 extra writes a minute per full server, and an older snapshot can never overwrite a newer one. |
| 103 | 2026-12-10 | Sprint is server-authoritative: clients send only SetSprint(boolean); SprintService runs the pure stamina rules (Shared/Movement/Stamina via Server/Movement/SprintManager) every 0.1 s, sets Humanoid.WalkSpeed and replicates stamina as player attributes; all tuning in Shared/Movement/MovementConfig | Clients cannot grant themselves stamina or speed through the game's own code; the rules are unit-tested and the values can change between playtests without touching logic. |
