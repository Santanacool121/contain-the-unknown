# Phase 8B: art direction and quality prototype (first pass)

Date: 2026-12-11. Branch `phase-8-overhaul`. Everything here lives in the sandbox (`sandbox/`, a local unpublished place and a Blender file). The game's code, environments and anomalies are unchanged, nothing was uploaded to Roblox, and the private alpha was not opened or published.

This is a first pass for review, not a final standard. The "What is not there yet" section lists what falls short.

## Direction

Target: semi-realistic, stylized industrial horror with its own identity.

- **Palette:** night blue-grey forest, cold moon and fog; warm sodium and ember accents; one hard red (beacon, emergency lamp). Rust and faded teal on built things.
- **Shape language:** nature is tall, vertical and repeating (black pines); the outpost is low, boxy and broken; the anomaly is the only soft, asymmetric shape in view.
- **Storytelling by placement:** a tank burst outward, glass thrown east, a flattened fence, a resin trail to the pond, and the Blob at the end of it.
- **No textures yet:** every mesh carries vertex colours, and parts use Roblox's built-in materials. Texture maps are the main quality step still to come, and they need uploads.

## The Blob ("Pitch Blob", working name)

Original design: a slumped mass of dark amber resin. One thick limb leaves its back, arches over the body and plunges back into the ground. Strands sag inside the arch, blunt papillae ridge its back, and an ember-coloured ribbed core hangs inside on cords next to a half-digested sample canister. It has no eyes or face, and it is not based on the reference images.

| Brief item | How it is met |
| --- | --- |
| Distinctive silhouette | Mound plus arch plus papillae; reads from any side (`blob_01`, `blob_08`). |
| Detailed geometry | Built from merged metaballs, re-meshed and displaced with sagging folds, raised vessels and pore fields: a 186,476-triangle sculpt, reduced to the game mesh. |
| Translucent body, visible core | Blender: refractive resin. Roblox: semi-transparent body with the glowing core, cords and canister visible inside (`bw_06`, `bw_07`). |
| Unnatural movement, deformation | 13-bone skeleton and four poses (rest, rear, surge, wrench), plus a stepped "snap and hold" action in Blender. Poses shown in Blender (`blob_05`–`07`) and in the scene (`bw_10_*`). |
| Optimized for Roblox and mobile | See the table below. Bones move and rotate only (Roblox bones cannot scale) and each vertex uses at most four bones. |

### Blob polygon counts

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

## Blackwood environment prototype

A 480 × 480 stud area built by scripts in `sandbox/roblox/blackwood/`:

- **Terrain:** Roblox terrain with rolling ground, a flattened pad, a pond with water, a mud track and long grass.
- **Forest:** 1,255 pieces from an original nine-mesh kit made in Blender.
- **Outpost:** "Blackwood Field Station 04", 458 parts: raised lab module with lit rooms, breached containment tank, shipping container, generator yard, floodlight tower, leaning mast with beacon, perimeter fence with a gate and a breach, original signage.
- **Lighting:** night, moon through cloud, fog, colour grading, bloom, depth of field; 8 lights, 5 casting shadows.

### Forest kit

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

### Measured in Studio (this PC, edit mode, 1736 × 784)

Read from Studio's own render statistics with the camera at player height:

| View | Triangles drawn | Draw calls |
| --- | --- | --- |
| At the gate | 478,330 | 134 |
| Inside the compound | 257,929 | 103 |
| At the Blob | 408,790 | 111 |
| Deep forest | 533,062 | 137 |

Render CPU time was about 12 ms a frame. These are desktop Studio readings, not phone measurements.

### Estimated performance cost

- **Draw calls (103–137):** fine for phones. The kit is nine meshes repeated, so it batches well.
- **Triangles (258k–533k):** too many for low-end phones. A sensible phone budget is roughly 150k–250k. Almost the whole forest is drawn at once because nothing culls it yet.
- **Memory:** very low so far. No textures, about 5,400 unique vertices for the kit and Blob together.
- **Biggest costs, in order:** forest triangles, five shadow-casting lights, terrain grass, transparent surfaces (77 parts, mostly fence panels).
- **How to reach the phone budget (not done yet):** far versions of the two pines at about 200 triangles, content streaming so distant forest is not loaded, about 30% fewer trees outside the player's reach, shadows on two lights instead of five.

## Screenshots (`sandbox/screenshots/`)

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

## What is not there yet

- **The Blob looks better in Blender than in Roblox.** Without texture maps Roblox shows it as a dark, semi-transparent shape with a bright core; the gloss, vessels and pores of the sculpt are mostly lost. Fixing this needs a baked normal map and colour map, which means an upload.
- **Movement is poses, not motion.** The skeleton and poses exist in Blender, and Studio shows each pose as a separate still mesh. A moving, skinned Blob in Roblox needs the rigged model imported (an upload).
- **Foliage is flat-shaded geometry.** Pines read well as silhouettes at night but are plain up close.
- **Resin puddles** are plain dark discs and read as holes.
- **Some captures are dark** (`bw_08`, `bw_09`); night readability on a phone screen needs a brightness pass.
- **Nothing was measured on a phone.**

## Quirks found (for whoever rebuilds the scene)

- Studio drew terrain as a flat blue sheet after the lighting objects were rebuilt. `06_refresh.luau` redraws it; run it last.
- `LeafyGrass` is not used for the same reason; grass is `Grass`.
- Mesh previews go through EditableMesh and are **not saved** with the place. Rebuild order: `tools/kit_to_studio.py` for both export files, then `run.sh 01_terrain 02_lighting 03_forest 04_outpost 05_blob 06_refresh`.
- Studio would not let a script switch the lighting technology; the "Realistic" lighting style was set instead.

## Approval needed before the next step

Importing the Blob (rigged mesh plus two texture maps) and the forest kit into Roblox uploads them to the owner's account as private assets. Nothing is uploaded until the owner says so.
