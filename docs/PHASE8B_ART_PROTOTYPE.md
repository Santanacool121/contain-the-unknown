# Phase 8B: art direction and quality prototype

Branch `phase-8-overhaul`. Everything here lives in the sandbox (`sandbox/`, a local unpublished place and a Blender file). The game's code, environments and anomalies are unchanged, **nothing has been uploaded to Roblox**, and the private alpha was not opened or published.

- First pass: 2026-12-11 (commit 13144ad). Kept below as "First pass" for the record.
- Second pass: 2026-12-12. This is the current state and comes first.

## Second pass (2026-12-12)

### Status in one table

| Asked for | State |
| --- | --- |
| Real animated movement in Roblox | **Working as a local preview.** The Blob is a skinned mesh with 13 bones, driven every frame in Studio. Not yet an uploaded asset (see "Upload"). |
| Surface detail, translucency, visible core | Done: baked colour, normal and roughness maps; see-through gel windows over a glowing core. |
| Idle, crawl, flee, capture animations | Done in Blender and played back in Studio; stills and short videos in `sandbox/screenshots/`. |
| Geometry and transparency cost | Three levels of detail; see-through surface cut to about half the body. |
| Lighting and visibility | Brighter moonlit ambient and thinner fog; still night. |
| Vegetation variation, tree surfaces | Kit grew from 9 to 23 meshes: furrowed trunks, a third pine, aspens, bushes, reeds, fungus, a second fern. |
| Resin puddles | Rebuilt as ground-hugging irregular pools with smears. |
| Distance-based detail, streaming | Forest in 48-stud cells with near and far versions; content streaming switched on. |
| 150k–250k triangles on lower settings | Measured 117k–159k at reduced graphics quality and 183k–288k at Studio's automatic quality (table below). |
| Storytelling and landmarks | Seven new set pieces (truck, camp, lookout tower, jetty, sample stakes, larder tree, track markers). |
| Reset Studio layout | Explorer and Properties closed and the toolbar collapsed through Studio's own toggles; captures are 1736 × 744. |
| Upload of the Blob and two maps | **Not done.** Studio's MCP is not permitted to publish assets yet; the owner has to switch that on. |

### The Blob

Built by `sandbox/blender/texture_blob.py` and `animate_blob.py`, sent to Studio by `tools/blob_to_studio.py`, driven by `sandbox/roblox/blackwood/05_blob.luau`.

- **Surface.** Colour, bump and gloss are baked from the 186k-triangle sculpt onto the game mesh: dark crusted "hide", raised veins, pores and wrinkles, wet amber gel. Roughness varies across the body, so highlights break up instead of sliding over it like plastic.
- **Translucency and core.** The body is split in two. The hide is opaque. The gel "windows" (flanks, arch and the area over the core) are see-through, and the core behind them is a separate glowing mesh with its own warm light that casts shadows.
- **Maps.** Three 1024 px maps exist in `sandbox/blender/tex/` (colour with translucency in its alpha, normal, roughness). The Studio preview uses 512 px copies.
- **Skinning.** 13 bones, at most four per vertex. Roblox deforms the mesh on the graphics card, as it would for an imported model.

| Level | Used within (high / low detail) | Body | With strands and core | See-through triangles |
| --- | --- | --- | --- | --- |
| LOD0 | 55 / 30 studs | 5,143 | 6,395 | 2,592 |
| LOD1 | 130 / 80 studs | 1,498 | 2,750 | 795 |
| LOD2 | beyond | 519 | 1,281 | 297 |

First pass: the whole 5,143-triangle body was one see-through surface, and only the nearest level existed in Studio. Now about half of it is, and the far level drops the strands.

**Animations** (24 frames a second, bones only, plus a core-glow track):

| Name | Length | What happens |
| --- | --- | --- |
| Idle | 4.0 s, loops | Slow breathing swell, the arch sways, tendrils feel around, core pulses. |
| Crawl | 2.4 s, loops | Front reaches and plants, body heaves forward, rear drags up. Moves 1.3 studs a second and follows the ground. |
| Flee | 1.0 s, loops | Flattened, fast gallop with the arch thrown back. Moves 7 studs a second. Core flares. |
| Capture | 5.0 s, once | Rears, strains against the pull, shudders, collapses inward and dims. |

In Studio: `_G.ctuBlob.play("Crawl")`, `.poseAt(name, seconds)`, `.place(cframe)`, `.lod(0|1|2|nil)`.

### Blackwood

- **Lighting** (`02_lighting.luau`): ambient light and exposure raised and fog thinned so the ground, trunks and paths read at night without a torch; lamps, the red beacon and the Blob's core remain the brightest things in view.
- **Forest kit** (`build_forest_assets.py`): trunks have furrows and root flare; bark colour varies with height and has lichen patches; each tree gets its own needle tint and some dead lower boughs. New: a third pine, aspens (in groves), bush, reeds (round the pond), bracket fungus (on trunks, logs and stumps), a second fern.
- **Resin** (`05_blob.luau`): pools are irregular meshes that follow the ground, with drag smears between them and a wallow under the Blob. Dark amber, slightly reflective, slightly see-through.
- **Landmarks** (`07_landmarks.luau`, 172 parts): a dead supply truck on the track; an abandoned camp with a "NIGHT COUNT" tally board; a 62-stud lookout tower with a green lamp, visible from most of the map; a sampling jetty with a swamped boat and a "NO SAMPLING AFTER DUSK" sign; numbered sample stakes S-01 to S-07 along the trail; the "larder", a dead tree hung with resin sacs; and lit track markers.

**Kit triangle counts**

| Mesh | Near | Far |
| --- | --- | --- |
| Pine A / B / C | 746 / 842 / 754 (trunk 370 + needles) | 116 each |
| Aspen | 413 | 88 |
| Snag, Sapling | 340, 215 | not drawn far away |
| Fern, Fern B, Bush, Reeds, Fungus | 160, 160, 192, 92, 84 | not drawn far away |
| Rock A / B, Log, Stump | 320, 124, 81 | same |

### Detail reduction and streaming

`03_forest.luau` builds the forest in 98 cells of 48 studs. Each cell has an always-on set (rocks, logs), a near set (full trees and undergrowth) and a far set (one-piece low trees). A small loop swaps sets by distance four times a second.

| Setting (`Detail` on the Blackwood folder) | Near set within | Far set within | Beyond |
| --- | --- | --- | --- |
| high | 150 studs | 460 studs | nothing |
| low | 58 studs | 200 studs | nothing |

Whole forest: 639,387 triangles if every cell were near, 92,633 if every cell were far. Each cell is one streaming unit, and Workspace streaming is on (minimum radius 96, target 320, opportunistic stream-out), so a live server would also only send nearby cells.

### Rendering statistics

Read from Studio's own render statistics, camera at player height, edit mode, this PC, 1736 × 744. Run with `run.sh stats`.

| View | First pass | High detail | Low detail | Low detail, graphics quality 3 of 21 |
| --- | --- | --- | --- | --- |
| Gate | 478,330 | 345,401 | 262,591 | 147,992 |
| Compound | 257,929 | 217,624 | 183,260 | 116,879 |
| At the Blob | 408,790 | 318,477 | 240,616 | 152,615 |
| Deep forest | 533,062 | 378,640 | 287,692 | 159,248 |
| Camp | n/a | 336,396 | 224,465 | 151,783 |
| Pond | n/a | 335,465 | 258,984 | 149,482 |

- **Draw calls:** 118–198 (high), 120–196 (low), 102–168 (low at quality 3). First pass: 103–137. Higher because trunks and needles are now separate meshes and there are more kinds of plant.
- **Render CPU time:** about 4–11 ms a frame.
- **Lights:** 19, of which 7 cast shadows. **See-through parts:** 114 (fence panels, resin, glass, Blob gel).
- **Against the 150k–250k target:** at reduced graphics quality all six views are 117k–159k: the Blob, deep forest and camp views are inside the range, and the gate, pond and compound are under it (148k, 149k, 117k). At Studio's automatic quality on this PC, low detail gives 183k–288k: three views inside, and the gate, pond and deep forest 4–15% over.
- **What the numbers include:** the forest itself is only 84k–112k of the low-detail totals. The rest is terrain, grass, water and shadow passes, which Roblox scales with the player's graphics setting.
- **Not measured:** a phone, a live server, or frame rate in play. These are desktop Studio readings.

### Screenshots (`sandbox/screenshots/`)

All Roblox captures: camera at a character's eye height, field of view 70.

| File | Shows |
| --- | --- |
| `compare_*.jpg` | First pass (left) and second pass (right) from the same spot: gate, compound, tank, Blob close, Blob medium, forest, pond |
| `bw_06_blob_close`, `_medium`, `_long` | The Blob from about 10, 27 and 85 studs |
| `blob_anim_idle`, `_crawl`, `_flee`, `_capture` (`.jpg`) | Four moments from each animation |
| `blob_anim_*.mp4` | Each animation as a short video, 10 captures a second |
| `bw_01`–`bw_05`, `bw_08`, `bw_09` | Gate, compound, tank, lab door, resin trail, deep forest, pond |
| `bw_11`–`bw_15` | New landmarks: truck, camp, lookout tower, jetty, larder tree |
| `before/` | First-pass captures used for the comparisons |

The videos are assembled from 158 Studio captures taken pose by pose (`anim_frames.py`; the individual captures go to `anim/`, which is not committed), because Studio's own video recorder only works during a playtest and the preview meshes do not exist in one.

### Upload: approved, not done

The owner approved uploading the rigged Blob and two texture maps as private assets. It has not happened:

- Studio's MCP reports that the `asset:read` and `asset:write` permissions "have not been granted". They are switched on by the owner in Studio: Assistant settings → MCP Permissions → "Publish & manage assets", plus an approved upload folder. This was not worked around.
- The Blob uses **three** maps (colour, normal, roughness). The approval names two. Roughness can be dropped (a single gloss value) or approved as a third map.
- Uploaded assets are permanent on the account (they can be archived, not truly deleted).

Until then the Blob in Studio is rebuilt by script each session and is **not saved** with the place.

### What is still not there

- **No uploaded asset**, so nothing here can run in a playtest or in the alpha yet.
- **Animations are not Roblox animation assets.** They are played by a script moving bones. For the game they should be imported as animations (another upload) and played through an Animator.
- **Nothing measured on a phone.**
- **Deep forest is still the darkest view** (`bw_08`); trunks read as silhouettes against the sky rather than as lit surfaces.
- **Detail swapping pops.** Trees change between near and far versions without a fade.
- **Tree surfaces are geometry and vertex colour**, not bark textures; that would need uploaded texture maps.
- **Blob game logic** (how it tracks, flees and is captured in play) is untouched; this pass is appearance and motion only.

### Quirks found (for whoever rebuilds the scene)

- Rebuild order: `python tools/kit_to_studio.py sandbox/blender/forest_export.json`, `python tools/blob_to_studio.py`, then `run.sh 01_terrain 02_lighting 03_forest 04_outpost 05_blob 07_landmarks 06_refresh`. The forest must come before the Blob and landmarks, which clear trees around themselves.
- A skinned EditableMesh does not create its Bone objects; the builder adds them by name, and a bone is posed with `Transform = rest:Inverse() * pose * rest`.
- `LeafyGrass` and `Glass` materials render badly on these meshes at night (orange speckle, bright red); foliage uses `Fabric`, resin uses `SmoothPlastic`.
- Studio's drag tool leaves white guide lines over the last thing the mouse touched; the capture scripts hide them (`DraggerUI` in CoreGui).
- Studio drew terrain as a flat blue sheet after the lighting objects were rebuilt. `06_refresh.luau` redraws it; run it last.
- Studio would not let a script switch the lighting technology; the "Realistic" lighting style was set instead.
- Closing Studio discards the preview meshes. The whole scene rebuilds in about ten minutes.

## First pass (2026-12-11), for the record

Superseded where the second pass says otherwise.

### Direction

Target: semi-realistic, stylized industrial horror with its own identity.

- **Palette:** night blue-grey forest, cold moon and fog; warm sodium and ember accents; one hard red (beacon, emergency lamp). Rust and faded teal on built things.
- **Shape language:** nature is tall, vertical and repeating (black pines); the outpost is low, boxy and broken; the anomaly is the only soft, asymmetric shape in view.
- **Storytelling by placement:** a tank burst outward, glass thrown east, a flattened fence, a resin trail to the pond, and the Blob at the end of it.
- **No textures yet:** every mesh carries vertex colours, and parts use Roblox's built-in materials. Texture maps are the main quality step still to come, and they need uploads.

### The Blob ("Pitch Blob", working name)

Original design: a slumped mass of dark amber resin. One thick limb leaves its back, arches over the body and plunges back into the ground. Strands sag inside the arch, blunt papillae ridge its back, and an ember-coloured ribbed core hangs inside on cords next to a half-digested sample canister. It has no eyes or face, and it is not based on the reference images.

| Brief item | How it is met |
| --- | --- |
| Distinctive silhouette | Mound plus arch plus papillae; reads from any side (`blob_01`, `blob_08`). |
| Detailed geometry | Built from merged metaballs, re-meshed and displaced with sagging folds, raised vessels and pore fields: a 186,476-triangle sculpt, reduced to the game mesh. |
| Translucent body, visible core | Blender: refractive resin. Roblox: semi-transparent body with the glowing core, cords and canister visible inside (`bw_06`, `bw_07`). |
| Unnatural movement, deformation | 13-bone skeleton and four poses (rest, rear, surge, wrench), plus a stepped "snap and hold" action in Blender. Poses shown in Blender (`blob_05`–`07`) and in the scene (`bw_10_*`). |
| Optimized for Roblox and mobile | See the table below. Bones move and rotate only (Roblox bones cannot scale) and each vertex uses at most four bones. |

#### Blob polygon counts

| Piece | Triangles | Vertices | Notes |
| --- | --- | --- | --- |
| Sculpt (not for the game) | 186,476 | 93,240 | Beauty renders and the source for future texture baking |
| Body, near (LOD0) | 5,143 | 2,602 | Underside removed |
| Body, far (LOD1) | 1,498 | 752 | |
| Strands | 490 | 280 | Shared by both levels |
| Core, cords, canister | 762 | 413 | |
| **In game, near** | **6,395** | 3,295 | 3 draw calls, 1 shadow-casting light |
| **In game, far** | **2,750** | 1,445 | |

Size: 4.8 × 3.8 × 2.3 m in Blender, about 10.6 × 8.4 × 5.1 studs in Roblox (a character is about 5 studs tall).

Estimated cost of one Blob: small. 6,395 triangles is about 1–2% of the scene; the real costs are its one transparent layer (overdraw when it fills the screen) and its shadow-casting light. A phone should manage three or four on screen; beyond that, switch the light's shadows off for the far ones.

### Blackwood environment prototype

A 480 × 480 stud area built by scripts in `sandbox/roblox/blackwood/`:

- **Terrain:** Roblox terrain with rolling ground, a flattened pad, a pond with water, a mud track and long grass.
- **Forest:** 1,255 pieces from an original nine-mesh kit made in Blender.
- **Outpost:** "Blackwood Field Station 04", 458 parts: raised lab module with lit rooms, breached containment tank, shipping container, generator yard, floodlight tower, leaning mast with beacon, perimeter fence with a gate and a breach, original signage.
- **Lighting:** night, moon through cloud, fog, colour grading, bloom, depth of field; 8 lights, 5 casting shadows.

#### Forest kit

| Mesh | Triangles | Placed | Total |
| --- | --- | --- | --- |
| Pine A | 724 | 208 | 150,592 |
| Pine B | 716 | 223 | 159,668 |
| Snag | 340 | 61 | 20,740 |
| Sapling | 215 | 219 | 47,085 |
| Fern | 160 | 427 | 68,320 |
| Rock A / B | 320 | 75 | 24,000 |
| Log | 124 | 22 | 2,728 |
| Stump | 81 | 20 | 1,620 |
| **Forest** | | **1,255** | **474,753** |

Outpost: 458 parts, roughly 7,000 triangles.

#### Measured in Studio (this PC, edit mode, 1736 × 784)

Read from Studio's own render statistics with the camera at player height:

| View | Triangles drawn | Draw calls |
| --- | --- | --- |
| At the gate | 478,330 | 134 |
| Inside the compound | 257,929 | 103 |
| At the Blob | 408,790 | 111 |
| Deep forest | 533,062 | 137 |

Render CPU time was about 12 ms a frame. These are desktop Studio readings, not phone measurements.

#### Estimated performance cost

- **Draw calls (103–137):** fine for phones. The kit is nine meshes repeated, so it batches well.
- **Triangles (258k–533k):** too many for low-end phones. A sensible phone budget is roughly 150k–250k. Almost the whole forest is drawn at once because nothing culls it yet.
- **Memory:** very low so far. No textures, about 5,400 unique vertices for the kit and Blob together.
- **Biggest costs, in order:** forest triangles, five shadow-casting lights, terrain grass, transparent surfaces (77 parts, mostly fence panels).
- **How to reach the phone budget (not done yet):** far versions of the two pines at about 200 triangles, content streaming so distant forest is not loaded, about 30% fewer trees outside the player's reach, shadows on two lights instead of five.

### First-pass screenshots

The first-pass Roblox captures that the second pass replaced are kept in `sandbox/screenshots/before/` (`bw_06_blob` and `bw_07_blob_close` are there as `bw_06_blob_medium` and `bw_06_blob_close`); the three `bw_10` pose stills were removed, since the animations replace them.

Roblox captures are taken with the camera 5 studs above the ground (a character's eye height), field of view 70.

| File | Shows |
| --- | --- |
| `blob_01_sculpt`, `blob_08_sculpt_back` | Blob sculpt, front and back (Blender) |
| `blob_02_game_mesh` | The 5,143-triangle game body with the same material |
| `blob_03_wire_lod0`, `blob_04_wire_lod1` | Triangle layout, near and far |
| `blob_05`–`07_pose_*` | Rear, surge and wrench poses on the game mesh |
| `bw_01_gate` | Arriving at the gate along the track |
| `bw_02_compound` | Field Station 04 from inside the gate |
| `bw_03_tank` | The breached tank under the floodlight |
| `bw_04_lab_door` | Lab door and steps |
| `bw_05_breach` | Looking through the flattened fence along the resin trail |
| `bw_06_blob`, `bw_07_blob_close` | The Blob at the pond |
| `bw_08_forest` | Deep forest |
| `bw_09_pond` | Across the pond |
| `bw_10_blob_rear`, `_surge`, `_wrench` | Blob poses in the scene |
