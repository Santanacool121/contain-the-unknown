# Architecture — Contain the Unknown

How the codebase is organised and why. Update this file whenever an architectural decision is made (see the decision log at the end).

## Toolchain

- **Luau** for all code, with `--!strict` at the top of every file.
- **Rojo 7.7.1** maps files in `src/` to instances in Roblox (`default.project.json`).
- **Rokit** pins tool versions in `rokit.toml`.
- **Selene** (lint) and **StyLua** (format) must pass before a commit.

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
