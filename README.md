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
| [Lune](https://github.com/lune-org/lune) | 0.11.2 (pinned) | Runs automated tests outside Studio (MPL-2.0) |

Tool versions are pinned in [`rokit.toml`](rokit.toml) so everyone uses the same ones.

## First-time setup (Windows)

```powershell
winget install --id Git.Git -e
winget install --id Rojo.Rokit -e
rokit self-install          # adds ~/.rokit/bin to PATH; open a new terminal afterwards
git clone https://github.com/Santanacool121/contain-the-unknown.git
cd contain-the-unknown
rokit install               # installs rojo, selene, stylua, lune at the pinned versions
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
5. Press **Play** (F5). The world is generated when the game starts (it is not visible in edit mode). The Output window should show, among others:
   ```
   [CTU][Server][WorldService] World built in … ms (8 plots, zone Blackwood with 14 spawn points)
   [CTU][Server][FacilityService] Built 8 facilities in … ms
   [CTU][Server][Boot] Server ready
   [CTU][Server][FacilityService] Assigned facility 1 to <you>
   [CTU][Client][Boot] Client ready
   [CTU][Client][Session] Connected to server v0.1.0
   [CTU][Client][Facility] Assigned facility 1
   [CTU][Client][Facility] Character appeared at (-42, -70), facility 1
   ```
   You should appear directly in front of facility 01 (never at HQ), its sign showing your username, and a tag in the bottom-left corner reading `FACILITY 01 // ASSIGNED`.

Optional one-time place setting for the intended lighting: in the Explorer select **Lighting** and set **Technology** to **Future**.

Characters are loaded by the server (`Players.CharacterAutoLoads` is off in `default.project.json`), so do not turn it back on in the place.

## Multiplayer playtest in Studio

1. With Rojo connected, use the play-mode dropdown next to the Play button (or the **Test** tab).
2. Choose **Server & Clients** (older Studio: **Local Server**), set the player count to **2** or **3**, and click **Start**. Studio opens one server window and one window per player.
3. Check in the **server** window's Output:
   - `Assigned facility 1 …`, `Assigned facility 2 …`, `Assigned facility 3 …` — one per player, no number repeated.
   - No `ERROR` lines from `[CTU]`.
4. In each player window: the player stands at their own facility, the bottom-left tag shows a different number, and the signs on facilities 01–03 show the three usernames (04–08 show `VACANT`).
5. In one player window press **Esc → Leave**. The server Output shows `Released facility N from …`, and that facility's sign returns to `VACANT`.
6. Click the red **Cleanup/Stop** button to close all windows.

Expected Studio-only noise, not from this project: `rbxassetid://203785492 … Asset type does not match` (Rojo plugin sound) — see `docs/KNOWN_ISSUES.md`.

## Phase 3 playtest: exploring and capturing

Controls: **1** equips the Containment Scanner. Hold **E**, hold the **left mouse button**, or hold the on-screen **CAPTURE** button (mobile) to capture. **B** (or the CELLS button) opens the containment cells. Sprint (Phase 7F): hold **Left Shift**, tap the on-screen **SPRINT** button (mobile) or click the **left stick** (controller).

### Single player

1. Press **Play**. Walk out of your facility, follow the avenue to the south gate (it is open) and enter the **Blackwood Exclusion Zone**. A toast reads `ENTERING: BLACKWOOD EXCLUSION ZONE` and the fog thickens.
2. Within about 20 s the server Output shows `Spawned CTU-… at BW..` lines (up to 6 anomalies). Spawns are hidden, at least 40–60 studs from you.
3. Equip the scanner. The panel lists signals; point the camera at one to target it (name, rarity, danger, distance). An `ANOMALY DISCOVERED` toast appears the first time you scan each type.
4. **Blob (green):** it flees when you get close. Approach from behind or corner it, then hold capture within 20 studs for 3 s. Expect `CAPTURE SUCCESSFUL`, `CELLS 1/5`, and in the server Output `<you> captured CTU-001 The Blob (…)`.
5. **Watcher (shrouded figure):** while you look at it, it is frozen; look away and it moves towards you. Approach with it in view and hold capture within 16 studs for 5 s **without looking away** — turning the camera interrupts it (`KEEP YOUR EYES ON IT`). If it reaches you, your scanner is jammed for a few seconds.
6. **Void (dark purple orb, rare):** it moves erratically and pulses; a pulse near you shows `EQUIPMENT DISRUPTED` and cancels a capture. Hold capture within 18 studs for 6 s between pulses.
7. Check interruptions: release early (`CAPTURE CANCELLED`), or walk away mid-capture (`TARGET OUT OF RANGE`).
8. Fill all 5 cells: further attempts are refused with `CONTAINMENT CELLS FULL`. Cells are emptied when you leave (no saving yet).
9. Walk back to the lit checkpoint (`LEAVING …` toast). Anomalies never enter it.

### Multiplayer (Server & Clients, 2 players)

1. Start **Server & Clients** with **2** players. Both players walk into the zone.
2. **Contested capture:** both target the same Blob. The first player to start captures; the second sees `TARGET ALREADY BEING CAPTURED`. Only one player gets the cell.
3. **Simultaneous captures:** each player captures a different anomaly at the same time; both succeed.
4. **Disconnect during capture:** player 1 starts a capture, then **Esc → Leave** during the channel. The server Output shows `… left during a capture …; attempt cancelled`; player 2 can now capture that anomaly.
5. **Watcher:** while one player looks at it, it stays frozen even if the other looks away.
6. Server Output must show no `[CTU]` errors.

## Phase 4 playtest: containment and breaches

Controls: walk up to a chamber device and hold **F** (or tap the prompt on mobile). **C** (or the CONTROL button, or the console prompt in the control room) opens the dashboard.

### Single player

1. Capture an anomaly in the zone (Phase 3), return to your facility and hold **F** at a chamber's **transfer terminal**. With several anomalies a chooser appears. The anomaly appears in the glass cell and `CELLS` goes down by one.
2. Open the dashboard: the chamber shows the anomaly, stability % and status (SECURE…).
3. After a few minutes a need starts (toast, red screen on the device). Service it at the right device: Blob **feeding hatch**, Watcher **surveillance panel**, Void **power stabilizer**. Stability recovers.
4. Ignore a need: WARNING then CRITICAL toasts; after at least 60 s at Critical the chamber breaches (alarm, red strobe, broken cell, objective banner) and the same anomaly escapes inside your plot.
5. Recapture it with the scanner (takes longer than in the wild). It returns to your chamber at 70 %, the alarm stops, no new cell is used.
6. Retrieve: hold **F** at the transfer terminal when the chamber is Stable or better; the anomaly goes back to your cells.

Tuning is in `src/server/Containment/ContainmentConfig.luau`. In Studio, `ServerStorage.CTU_ContainmentDebug` can speed things up (see docs/ARCHITECTURE.md).

### Multiplayer (Server & Clients, 2 players)

1. Player 2 visits player 1's facility: no chamber prompts are shown, and any store attempt is refused on the server.
2. During a breach at facility 01, player 2 nearby sees `BREACH AT FACILITY 01 … HELP`; both players can channel the recapture together and it finishes faster.
3. Escaped Watchers hurt players who look away; Void pulses hurt and disrupt scanners. No damage near spawns, in the HQ or at the zone checkpoint, and for 8 s after spawning.
4. If the owner leaves during a breach, the escaped anomaly is removed and the facility is reset.

## Phase 5 playtest: research economy and upgrades

The HUD at the top right shows your **Research Credits** (CR), income per minute, rank and XP. **SHOP** and **RESEARCH** open the research terminal (also: hold **F** at the Shop terminal in the equipment room or the Research console in the research room of your own facility). Tabs: EQUIPMENT, FACILITY, CONTRACTS, ARCHIVE, RESEARCH.

### Single player

1. You start with 500 CR. Store an anomaly in a chamber: income starts (Blob 60, Watcher 150, Void 350 CR/min, scaled by stability). The dashboard and RESEARCH tab show income per chamber; a breached or empty chamber shows NO INCOME.
2. Aim the scanner at a species you have not met yet: the server confirms the discovery (toast) and the ARCHIVE entry unlocks. Storing a species also unlocks it.
3. Contracts complete on their own (toast and credits): catch 3 Blobs, discover a Watcher, contain a Void, 5 maintenance actions, help recapture someone's escaped anomaly, keep a chamber above 75 % for 5 minutes.
4. Buy upgrades inside your own facility. Without enough credits the button shows `NEED x`. Scanner upgrades shorten captures (Improved 15 %, Advanced 30 %; they do not stack) and recolour the scanner; Inventory Expansion raises CELLS to 8; facility upgrades add braces to the chambers, feeders over the hatches and a backup generator in the equipment room. Chambers C and D are built in the rear expansion bay and work like A and B (dashboard, maintenance, breaches, recapture).
5. Since Phase 6, credits, upgrades and rank are saved (see below).

Balance values are in `src/shared/Economy/EconomyConfig.luau`. In Studio, `ServerStorage.CTU_EconomyDebug` can `Grant` credits and print `State` (see docs/ARCHITECTURE.md).

### Multiplayer (Server & Clients, 2 players)

1. A purchase made while standing in another player's facility is refused (`NotAtFacility`); upgrades and chambers only change the buyer's own facility.
2. Storing into another player's chamber is refused (`NotOwner`).
3. When a player leaves, their balance, upgrades, extra chambers and visuals are removed and the facility is reset for the next owner.

## Phase 6 playtest: saving, tutorial and interface

Progress is saved. In Studio (unpublished place) saves go to an in-memory development store that is cleared when Play stops; a published test place uses the `CTU_Players_DEV_v1` DataStore (enable *Studio Access to API Services*).

1. On join a loading screen appears until your profile is loaded; if loading fails you get **RETRY** and **LEAVE**.
2. The tutorial card at the top left walks through 10 steps; **SKIP** asks for confirmation. Restart it from **SETTINGS**, which also has Reduce motion, Show hints and HUD scale.
3. Keys: **T** terminal (Shop, Contracts, Archive, Research), **B** containment cells, **C** containment control. Purchases of 5,000 CR or more ask for confirmation.
4. Reconstruction test (Studio command bar, Server view): `game.ServerStorage.CTU_DataDebug:Invoke("Reload", "<player>")` saves, clears and reloads your profile on a different plot. Check credits, upgrades, chambers and the tutorial step came back.
5. Leaving during a breach: on return the anomaly is back in its chamber at 35 % with maintenance needed, and no rewards.

## Phase 7A playtest: new anomalies

1. Blackwood now also has **The Shade** (dark places; turn your scanner on it and it backs off), **The Shard** (deep in the forest; needs the Improved Scanner, 1,500 CR) and **The Mimic** (at lit outposts, looks like a worker; keep the scanner on it for 2.5 s to reveal it).
2. Spawn one directly (Studio, Server view): `game.ServerStorage.CTU_AnomalyDebug:Invoke("Spawn", "CTU-006", "BW05")`; list them with `:Invoke("List")`. Stay in the zone or idle anomalies are cleaned up.
3. In a chamber, the Shard grows 3 crystals (hold **E** on each), the Shade's chamber needs its lighting panel, the Mimic needs the identity scanner. Force a need with `CTU_ContainmentDebug:Invoke("SetStability", 1, "A", 70, true)`.
4. The terminal's Archive shows field data and instructions; Research lists the exploration zones and what unlocks them.
5. Before any release, follow `docs/RELEASE_TESTING.md` on a **private** place. Never fill in `DataConfig.ProductionPlaceIds` for testing.

## Phase 7B playtest: The Hollow Mines

1. The lift headframe stands in the hub. Use it (hold **E**) with rank 3, 3 discovered species and the Improved Scanner; otherwise the toast lists what is missing.
2. To unlock it quickly in Studio (Server view): `game.ServerStorage.CTU_ResearchDebug:Invoke("AddXp", "<player>", 600)`, then `:Invoke("Discover", "<player>", "CTU-001")` (repeat for two more species). Grant credits with `CTU_EconomyDebug` and buy the scanner at your facility.
3. **The Echo** (CTU-007) lives only in the mines. Its false signals call out from other places: scan each one for 2 s. The real one collapses its decoys when verified. Capture needs the Advanced Scanner. Spawn it with `CTU_AnomalyDebug:Invoke("Spawn", "CTU-007", "HM07")`.
4. Contained, the Echo needs its sound suppressor recalibrated (hold **F** on the device). During a breach it throws false signals: trying to capture one says "FALSE SIGNAL".
5. **The Colossus** (CTU-008) lives in the cavern: `CTU_AnomalyDebug:Invoke("Spawn", "CTU-008", "HM07")`. Come within 13 studs and it raises its arms over a ring: walk out of the ring before the slam. Capture it from 14–24 studs with the Advanced Scanner equipped.
6. Storing it needs **Reinforced Containment**. When its chamber needs maintenance, hold **F** on the Integrity Panel in front of the cell, then hold **E** on each marked crack.
7. Mine contracts: entering the mines, discovering the Echo, capturing the Colossus, containing an Epic anomaly and 3 Epic maintenance tasks each pay once.

## Phase 7C playtest: Site Zero

1. The service elevator stands in the hub's west corner. It needs rank 5, 6 discovered species, the Advanced Scanner and Reinforced Containment; otherwise the toast lists what is missing.
2. To unlock it quickly in Studio (Server view): `CTU_ResearchDebug:Invoke("AddXp", "<player>", 3600)`, discover six species, grant credits with `CTU_EconomyDebug` and buy the upgrades **at your facility**.
3. **The Eclipse** (CTU-009): `CTU_AnomalyDebug:Invoke("Spawn", "CTU-009", "SZ07")` while you are inside Site Zero. Watch for "BLACKOUT INCOMING", then capture between blackouts from 13–26 studs. Storing it needs **Backup Power**; its chamber needs energy recalibration (hold **F** on the Energy Console).
4. **The Unknown** (CTU-010) is extremely rare naturally; spawn it with `CTU_AnomalyDebug:Invoke("Spawn", "CTU-010", "SZ07")` or give one with `CTU_ContainmentDebug:Invoke("Give", "<player>", "CTU-010")`. Step out of every red circle or lane before it strikes. Storing it needs Reinforced Containment and Backup Power. Maintenance is three stages in order: Integrity Panel (**F**), Energy Console (**F**), then seal three reality tears (**E**).
5. Force a need or a breach with `CTU_ContainmentDebug:Invoke("SetStability", 1, "B", 60, true)` / `(…, 0, true, true)`.

## Phase 7D playtest: world events

1. Events start on their own 10–20 minutes after the server starts, then every 20–35 minutes. To start one now (Server view): `game.ServerStorage.CTU_EventDebug:Invoke("Start", "PowerFailure", 10)`. The last number is the warning in seconds. The other events are `"ContainmentCrisis"`, `"AnomalousSurge"` (optionally followed by a zone, e.g. `"Blackwood"`) and `"RealityCollapse"` (stand inside Site Zero).
2. **Power Failure:** hold the prompt on each red generator around the hub. Chambers lose stability until it ends, unless you are still a beginner.
3. **Containment Crisis:** needs come early; anyone may hold the maintenance prompts in anyone's chambers (the transfer terminal stays owner-only).
4. **Anomalous Surge:** capture anomalies in the named zone.
5. **Reality Collapse:** seal the purple tears and stabilise the pylons; step out of red rings.
6. Inspect or control a run: `Invoke("Status")`, `Invoke("Interact", "<player>", "Generator1")`, `Invoke("Strike")`, `Invoke("Expire")`, `Invoke("End", "Cancelled")`, `Invoke("Next", 60)`.
7. A new Studio player is still in the tutorial and counts as a beginner: skip the tutorial to feel event pressure.

## Phase 7E: balance simulations and private alpha

- Balance report: `docs/BALANCE_REPORT.md` (Part 2 has the applied values and results). Re-run the simulations from the repository root (each takes a few minutes):

  ```powershell
  lune run tests/sim/run rarity
  ```

  ```powershell
  lune run tests/sim/run progression
  ```

  ```powershell
  lune run tests/sim/scaling
  ```

- Part 2 Studio checks (debug hooks, server command bar): `CTU_EconomyDebug:Invoke("Buy", "<player>", "SixthChamber")` buys as the shop would; `CTU_ContainmentDebug:Invoke("Give", "<player>", "CTU-001")` adds a specimen to try **Transfer to Archive** in the cells window; `CTU_AnomalyDebug:Invoke("Cooldowns")` lists eligible explorers and the Legendary/Mythic cooldowns left.
- Private alpha publishing steps: `docs/RELEASE_TESTING.md` section 1. Playtest checklist for testers: `docs/PLAYTEST_CHECKLIST.md`.

## Everyday commands

```powershell
rojo serve                                              # live sync into Studio
rojo build -o build/ContainTheUnknown.rbxlx             # build a place file (git-ignored)
selene src                                              # lint
stylua src tests                                        # format (stylua --check src tests to only check)
lune run tests/run                                      # automated tests (add a name to filter, e.g. "registry")
```

Before committing: `stylua --check src tests`, `selene src`, `rojo build -o build/check.rbxl` and `lune run tests/run` must all pass.

## Project layout

```
default.project.json   Rojo project: maps src/ into the Roblox DataModel
rokit.toml             Pinned tool versions
selene.toml            Linter settings
stylua.toml            Formatter settings
src/
  shared/   -> ReplicatedStorage.Shared              code and data both sides use
  server/   -> ServerScriptService.Server            server-only, authoritative game logic
    Services/                                        WorldService, FacilityService, NetService, ...
    World/                                           layout configs, builders, reusable geometry components
  client/   -> StarterPlayer.StarterPlayerScripts.Client   input, UI, presentation
tests/                 Lune test runner, harness and specs (not part of the game)
docs/
  GAME_DESIGN.md  ARCHITECTURE.md  ROADMAP.md  DEVELOPMENT_LOG.md  KNOWN_ISSUES.md
```

See [docs/ARCHITECTURE.md](docs/ARCHITECTURE.md) for how start-up, services, controllers and networking fit together.

## Team

- **Project owner / creative director:** approves features and direction.
- **ChatGPT:** game design, development planning, technical instructions, code review.
- **Claude Code:** implementation and testing.

Never commit credentials, API keys, `.env` files or personal information.
