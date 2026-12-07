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

Service start order (by `Priority`): NetService (0) → WorldService (10) → FacilityService (20) → SpawnService (30) → PlayerSessionService (100).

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
