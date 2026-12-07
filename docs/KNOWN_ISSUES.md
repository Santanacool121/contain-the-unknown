# Known Issues — Contain the Unknown

Open problems, limitations and risks. Remove an entry (and note it in DEVELOPMENT_LOG.md) when it is resolved.

| # | Opened | Issue | Impact | Next step |
| --- | --- | --- | --- | --- |
| 2 | 2026-12-07 | No automated tests or full Luau type check (`--!strict` warnings only appear in Studio's Script Analysis). | Type mistakes may slip past lint. | Consider adding a free test runner/type checker (e.g. Lune, luau-lsp) when there is logic worth unit-testing; needs approval. |
| 3 | 2026-12-07 | Repository folder is inside OneDrive (`Documents`). | OneDrive sync can lock or duplicate files during Git operations or `rojo serve`. | If problems appear, move the clone outside OneDrive (e.g. `C:\dev\contain-the-unknown`). |
| 4 | 2026-12-07 | Server size is not enforced in code; `Config.MAX_PLAYERS = 8` is a design value only. | Server size depends on the experience settings. | Set Max Players to 8 in the experience settings when the game is published. |
