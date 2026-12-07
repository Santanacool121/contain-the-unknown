# Contain the Unknown

A multiplayer Roblox horror, exploration, collection and tycoon game. Players explore dangerous places, capture supernatural anomalies, bring them back to their own containment facilities, and research them for income — while keeping them from breaching.

Code is written in **Luau** and synced into Roblox Studio with **Rojo**. Design and architecture notes live in [`docs/`](docs/).

## Requirements

All free:

| Tool | Version | Purpose |
| --- | --- | --- |
| [Roblox Studio](https://create.roblox.com/) | latest | Building and playtesting |
| [Git](https://git-scm.com/) | 2.40+ | Version control |
| [Rokit](https://github.com/rojo-rbx/rokit) | 1.2+ | Installs the pinned tools below |
| Rojo | 7.7.1 (pinned) | Syncs `src/` into Studio, builds place files |
| Selene | 0.33.0 (pinned) | Luau linter |
| StyLua | 2.6.0 (pinned) | Luau formatter |

Tool versions are pinned in [`rokit.toml`](rokit.toml) so everyone uses the same ones.

## First-time setup (Windows)

```powershell
winget install --id Git.Git -e
winget install --id Rojo.Rokit -e
rokit self-install          # adds ~/.rokit/bin to PATH; open a new terminal afterwards
git clone https://github.com/Santanacool121/contain-the-unknown.git
cd contain-the-unknown
rokit install               # installs rojo, selene, stylua at the pinned versions
rojo plugin install         # installs the Rojo plugin into Roblox Studio
```

## Working in Roblox Studio

1. In the repository folder, start the sync server:
   ```powershell
   rojo serve
   ```
   It prints `Rojo server listening on port 34872`. Leave it running.
2. Open Roblox Studio and create a new **Baseplate** place (or open the game's place).
3. Open the **Plugins** tab, click **Rojo**, then **Connect** (default `localhost:34872`).
4. Studio now mirrors `src/`. Edit `.luau` files in your editor; changes appear in Studio within a second.
   Do not edit synced scripts inside Studio — Rojo overwrites them from disk.
5. Press **Play** (F5). The Output window should show, among others:
   ```
   [CTU][Server][Boot] Server ready
   [CTU][Client][Boot] Client ready
   [CTU][Client][Session] Connected to server v0.1.0
   ```

## Everyday commands

```powershell
rojo serve                                              # live sync into Studio
rojo build -o build/ContainTheUnknown.rbxlx             # build a place file (git-ignored)
selene src                                              # lint
stylua src                                              # format (stylua --check src to only check)
```

Before committing: `stylua --check src`, `selene src` and `rojo build` must all pass.

## Project layout

```
default.project.json   Rojo project: maps src/ into the Roblox DataModel
rokit.toml             Pinned tool versions
selene.toml            Linter settings
stylua.toml            Formatter settings
src/
  shared/   -> ReplicatedStorage.Shared              code and data both sides use
  server/   -> ServerScriptService.Server            server-only, authoritative game logic
  client/   -> StarterPlayer.StarterPlayerScripts.Client   input, UI, presentation
docs/
  GAME_DESIGN.md  ARCHITECTURE.md  ROADMAP.md  DEVELOPMENT_LOG.md  KNOWN_ISSUES.md
```

See [docs/ARCHITECTURE.md](docs/ARCHITECTURE.md) for how start-up, services, controllers and networking fit together.

## Team

- **Project owner / creative director:** approves features and direction.
- **ChatGPT:** game design, development planning, technical instructions, code review.
- **Claude Code:** implementation and testing.

Never commit credentials, API keys, `.env` files or personal information.
