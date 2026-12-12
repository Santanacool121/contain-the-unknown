# Phase 8A tooling: Roblox Studio MCP and Blender MCP

Set up on 2026-12-11 on the `phase-8-overhaul` branch. Free tools only; nothing here is part of the game, and none of it touches the private alpha or its saves.

## What is connected

| Tool | Where it comes from | How Claude reaches it |
| --- | --- | --- |
| Roblox Studio MCP | Built into Roblox Studio (no download). Studio's status bar shows **MCP Ready**. | `%LOCALAPPDATA%\Roblox\mcp.bat`; `.mcp.json` registers it for Claude Code as `Roblox_Studio`, and `tools/studio_mcp.py` is a small direct client. |
| Blender 5.3.1 | Official portable build from download.blender.org (SHA-256 checked against Blender's published list). Unpacked to `C:\Users\<player>\Apps\Blender\blender-5.3.1-windows-x64`; settings stay in its own `portable` folder. No administrator rights. | The **MCP** add-on from the Blender Lab extensions repository (`https://lab.blender.org/`), server on `localhost:9876`, set to start with Blender. Claude's Blender connector talks to it. |

Not used: Studio's AI generation tools (`generate_mesh`, `generate_avatar`, `generate_scene` and similar) and its asset search and insert. Models are made by hand or by script so they stay original and free.

## Starting the tools

- **Studio:** open Studio; Assistant → … → Manage MCP Servers → "Enable Studio as MCP server" must be on. It needs a few seconds after a place opens before it answers.
- **Blender:** run `blender.exe --online-mode --python sandbox/blender/start_mcp.py` from the repository folder. It opens `sandbox/blender/ctu_phase8_sandbox.blend` and starts the MCP server.

## The sandbox (isolated)

- `sandbox/roblox/sandbox.project.json` builds a blank local place (`rojo build … -o sandbox/roblox/ctu_phase8_sandbox.rbxl`). It is a local file with PlaceId 0: not published, no DataStore, not the alpha place. Do not connect the Rojo plugin to the game project while it is open.
- Every sandbox script starts with `assert(game.PlaceId == 0, …)`, so it refuses to run in a published place.
- `sandbox/blender/` holds the Blender scripts; the `.blend`, `.glb` and mesh `.json` files are generated and not committed.
- Studio can hold one place at a time: the alpha place is closed while the sandbox is open, and the other way round.

## Capability check (2026-12-11)

| Check | Result |
| --- | --- |
| Blender: create | `build_creature.py` built the "Tidewick" test creature: 27 meshes, 9 curves, 5 materials, lights and camera. |
| Blender: edit | Changed material emission and roughness, moved and scaled objects through MCP. |
| Blender: inspect | Read back evaluated geometry: 21,802 triangles, 6.4 × 4.3 × 2.9 m. |
| Blender: render and export | EEVEE renders to `sandbox/screenshots/`; glTF export of the creature (545 KB). |
| Studio: environment | `phase8a/build_environment.luau` built a night clearing: 821 parts, 30 branching trees, rocks, pool, lamp, beacon. |
| Studio: materials | `phase8a/tune_lighting.luau` re-materialled 787 parts. |
| Studio: lighting | Atmosphere fog, colour correction, bloom, sky, spot and point lights with shadows. |
| Studio: meshes | A loader script (now `tools/kit_to_studio.py`) rebuilt the Blender creature as four mesh parts (11,187 vertices). |
| Studio: screenshots | `screen_capture` from a chosen camera position. |

## Limits found

- The mesh route used here (EditableMesh) is a preview: it is **not saved** with the place. A real game model has to go through Studio's importer, which uploads it to the owner's Roblox account as a private asset. That needs the owner's go-ahead each time.
- The test creature is about 21,800 triangles, far too heavy for a phone; game models need a low-polygon pass (the part budgets in KNOWN_ISSUES #9 still apply).
- Studio's viewport was a thin strip during the test, so Studio captures are wide and short. Resetting Studio's layout fixes that.
- Rojo still owns all game code. The MCP is for looking, building sandbox scenes and playtesting; game changes keep going through files, tests and Git.

## Added in Phase 8B, second pass (2026-12-12)

| Tool | What it does |
| --- | --- |
| `tools/studio_mcp.py call <tool> '<json>'` | Now fills in the Studio id itself and prints text results. |
| `tools/blob_to_studio.py` | Builds the skinned, textured Blob (three levels of detail) and its animation data in `ReplicatedStorage.Phase8Kit`. Takes several minutes. |
| `sandbox/blender/texture_blob.py`, `animate_blob.py` | Bake the Blob's maps and write its four animations and the rig export. |
| `sandbox/roblox/blackwood/stats.luau` | Reads render statistics for six views at three settings (`run.sh stats`). |
| `sandbox/roblox/blackwood/anim_frames.py` | Captures each animation pose by pose into `sandbox/screenshots/anim/`. |
| `tools/compose_review.py` | Run with Blender's Python (`blender -b --python tools/compose_review.py`): before/after sheets, animation sheets and MP4s. No extra packages. |

More limits found:

- **Publishing assets through the MCP needs the owner's switch.** Studio → Assistant settings → MCP Permissions → "Publish & manage assets" (`asset:read`, `asset:write`), and an approved upload folder. Both read "not granted" today, so nothing has been uploaded.
- Studio's panels can be opened and closed without the mouse through `list_plugin_actions` / `open_plugin` (Explorer, Properties, "Collapse toolbar"). Third-party panels such as Rojo's are closed by setting their widget's `Enabled` to false.
- `video_capture` records only during a playtest, where the preview meshes do not exist; videos are assembled from stills instead.
- A skinned EditableMesh needs its Bone objects added by hand.
- Studio's edit-mode graphics quality (`settings().Rendering.EditQualityLevel`) can be set by script to imitate a low graphics setting; `stats.luau` puts it back to Automatic.
- Closing Studio loses every preview mesh; the sandbox place on disk holds only parts, terrain and lighting.
