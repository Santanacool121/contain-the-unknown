# Known Issues — Contain the Unknown

Open problems, limitations and risks. Remove an entry (and note it in DEVELOPMENT_LOG.md) when it is resolved.

| # | Opened | Issue | Impact | Next step |
| --- | --- | --- | --- | --- |
| 2 | 2026-12-07 | No full Luau type check outside Studio (`--!strict` warnings only appear in Studio's Script Analysis). Lune tests cover behaviour, not types. | Type mistakes may slip past lint and tests. | Consider `luau-lsp analyze` in CI later (free); needs approval. |
| 3 | 2026-12-07 | Repository folder is inside OneDrive (`Documents`). | OneDrive sync can lock or duplicate files during Git operations or `rojo serve`. | If problems appear, move the clone outside OneDrive (e.g. `C:\dev\contain-the-unknown`). |
| 4 | 2026-12-07 | Server size is not enforced in code; `Config.MAX_PLAYERS = 8` is a design value only. | Server size depends on the experience settings. | Set Max Players to 8 in the experience settings when the game is published. |
| 5 | 2026-12-07 | The world is generated when the server starts, so it is not visible in Studio's edit view. | Layout can only be seen in Play / Start Server. | Acceptable for now; a Studio preview tool could be added later if needed. |
| 7 | 2026-12-07 | Doorways are open frames; players can walk into any facility. The main entrance has an inactive `SecurityDoor` slot. | Visitors can enter any facility (intended for now); modification stays owner-only on the server. | Owner-controlled door behaviour in a later phase (see ARCHITECTURE "Security doors"). |
| 9 | 2026-12-07 | Geometry trimmed ~21 % (≈2,670 parts total) and budgets are enforced by tests, but not yet profiled on a real phone. | Possible cost on low-end mobile. | Test on a phone with the Studio device emulator / MicroProfiler; keep `Workspace.StreamingEnabled` on in the place (the server warns if it is off). |
| 10 | 2026-12-07 | `Lighting.Technology` cannot be set from scripts. | Lighting quality depends on the place setting. | In Studio set Lighting → Technology to **Future** for the intended look (one-time place setting). |
| 11 | 2026-12-07 | Studio Output shows `ContentId: rbxassetid://203785492 failed due to: Asset type does not match requested type`. | None for the game. The asset is the Rojo Studio plugin's notification sound ("Pop Close Sound"), not referenced by project code; it also appeared before Phase 2. Only in Studio, only with the Rojo plugin. | None needed; disappears if the Rojo plugin is disabled. Report upstream to Rojo if it becomes noisy. |
| 12 | 2026-12-07 | Studio logs repeated `Failed to connect to localhost port 13469` errors. | None for the game; a local Studio integration (not this project) retrying a connection. | None. |
