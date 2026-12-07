# Development Log — Contain the Unknown

Newest entries first. Add an entry after each development milestone: what changed, how it was tested, and anything left open.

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
