# Release Testing — Contain the Unknown

Saved progress (Phase 6) is fully tested against a mock DataStore in Lune, but has
**never run against a real Roblox DataStore**. Until every test below passes on the
private alpha place, these stay **release blockers** (KNOWN_ISSUES #32–#34, #63).

Hard rules for every step here:

- **Do not publish the game publicly.** The alpha place stays Private.
- **Do not enable production saves.** `DataConfig.ProductionPlaceIds` stays empty
  (a test in `tests/specs/phase7e.spec.luau` fails if it is not), so no server can
  use `CTU_Players_PROD_v1`. Only the release itself adds the real place id.
- Nothing here costs Robux or needs a paid service. Do not add Developer Products,
  Game Passes or paid access.

## Phase 7F: test order and what each needs

Run in this order; each later test leans on saves working. Never mark a blocker resolved from the Lune tests or simulations alone: these need the live alpha.

| Order | Blocker | Tests | Needs |
| --- | --- | --- | --- |
| 1 | Real DataStore persistence (#32) | P1–P8 | the published alpha, one account |
| 2 | Archive, research and chambers E/F persistence (#32, #66, #70) | P7, P8 | as above; credits come from real play, so P7 is done at the end of the alpha or by a tester who has reached it |
| 3 | Cross-server session locking (#33) | L1–L3 | one account on two devices (PC + phone), or two servers |
| 4 | Multiplayer tutorial and economy (#34) | M1–M5 | two accounts, both with Play access |
| 5 | Live world event scheduling (#63) | "After the tests" | two live servers left running for an hour |
| 6 | Mobile compatibility and performance (#9, #39, #49) | checklist U1–U3, a phone in each zone | a phone; Developer Console (F9 / chat `/console`) → Memory and frame rate |

### Shortest practical path (three sessions, about 2½ hours in all)

The tests above, grouped so that one session covers several blockers. Each session starts on a **fresh server** (everyone leaves, wait a minute, rejoin), so it runs the latest version.

**Session A: one account, PC only (about 40 min). Closes #32 except P7.**

1. **Server size:** F9 → Server log after about 20 s; expect `Server size 8` and `SprintService Ready`.
2. **P1 and P6:** play the tutorial, capture and store a Blob, buy one upgrade, change Reduce Motion. Then transfer one specimen to the archive (**P8**: force-close Roblox about 10 s after the transfer).
3. **P2:** rejoin, play 5 minutes, force-close, rejoin after 30 s.
4. **P3:** with an anomaly contained, leave for 10 minutes, then rejoin.
5. **P4:** wait in the facility for a breach (or neglect a need), leave during it, then rejoin.
6. **P5:** Creator Dashboard → Shut down all servers while playing, then rejoin.

**Session B: the same account on PC and a phone (about 30 min). Closes #33 and the mobile blocker.**

1. **L1:** play on PC; join from the phone without leaving. Only one session may hold the profile.
2. **L2 and L3:** earn credits on one device, leave, and join at once on the other; then the shutdown version.
3. **Mobile (#9, #39, #49):** on the phone, walk through the hub, Blackwood, the mines and Site Zero with F9 → Memory and frame rate open. Note the lowest frame rate in each zone. Also checklist U1–U3 and sprint S4 (touch SPRINT button).

**Session C: two accounts on one server, then two servers (about 75 min). Closes #34 and #63.**

1. **Needs** a second Roblox account with access to the private experience (Creator Dashboard → Collaborators or Playtesters; the owner adds it).
2. **M1–M5:** both start the tutorial together, then capture, buy upgrades, a breach while visiting, and both rejoin.
3. **Events (#63):** keep playing past the first world event (10–20 min) and note its time. Then put each account on its own server for 45 minutes and write down every event's start time on both. Roblox disconnects idle players after 20 minutes, so move now and then.

**Left for later in the alpha:** P7 needs credits for Inventory Expansion II and Applied Research 1, so it is done by whoever reaches them. L4 (a real server crash) stays covered by `tests/specs/data.spec.luau`.

### Session A results (2026-12-11, live server, owner's account, version 9 then 10)

| Test | Result | Evidence (F9 → Server log) |
| --- | --- | --- |
| Server size | **Pass** | `Server size 8 (at start 60)` on four fresh servers; join line `(1/8, designed 8)`. The start-up value is not the live one. |
| Store | **Pass** | `Using profile store CTU_Players_ALPHA_v1` every time; 16 services, SprintService ready. |
| P1 | **Partly** | Rejoin after a day: `profile Loaded … (save #22, 4448 CR, 5 item(s))`, rank and chambers A and B restored. The new-player half (tutorial, first capture, first upgrade) was not repeated. |
| P2 | **Pass** | Force-close after about 2 minutes at 4,530 CR; rejoin 35 s later loaded save #27 with 4,535 CR. Not the full 5 minutes. |
| P3 | **Pass** | Away 9 minutes with A and B contained: loaded save #28 with 4,537 CR, then 4,565 CR after offline income; chambers recovered from an offline breach. |
| P4 | **Pass** | Force-close with A (Blob) and B (Shade) loose: next server logged `restored chambers A,B (recovered from breach: A,B)`; both back in their chambers with a need active. |
| P5 | **Not run** | Needs the Creator Dashboard (Shut down all servers); the in-app browser was signed out. |
| P6 | **Not run** | The SETTINGS button did not react to automated clicks in the live client (KNOWN_ISSUES #76). |
| P8 | **Not run** | The cells panel was empty on version 9 (#74, fixed in 10). On version 10 the confirmation dialog was hidden behind another app's window, so the transfer was not confirmed. |
| P7 | **Not run** | Needs credits for the later upgrades. |

Blocker #32 stays **open** until P5, P6 and P8 pass.

Crashes and disconnects: force-closing the client (P2, P8) is a disconnect; **Shut down all servers** (P5, L3) is a graceful shutdown. A real server crash cannot be caused safely on a live server; the stale-lock tests in `tests/specs/data.spec.luau` cover it (L4).

## How the stores stay apart (Phase 7E)

`Data/StoreChoice.name` picks the store (unit-tested):

| Where it runs | Store used |
| --- | --- |
| Studio, place not published or API access off | in-memory store (lost on stop) |
| Studio, published place with API access on | `CTU_Players_DEV_v1` (Studio never uses PROD or ALPHA) |
| Live server of the private alpha place (`ProductionPlaceIds` empty) | `CTU_Players_ALPHA_v1` |
| Live server of a place listed in `ProductionPlaceIds` (none today) | `CTU_Players_PROD_v1` |

Why a separate ALPHA store: Studio sessions have debug hooks that can grant credits
and spawn anomalies. Testers on the live alpha servers therefore never share profiles
with Studio, and their progress is a clean record of real play. Wiping the alpha later
only means bumping the suffix (`_v2`) and noting it in DEVELOPMENT_LOG.

The server log line `Using profile store …` at start confirms the choice. Live alpha
servers must print `CTU_Players_ALPHA_v1`. **If any server ever prints `PROD`, shut
down all servers and report it.**

## 1. Publish the private alpha place

Do these steps yourself in Roblox Studio; Claude does not publish anything.

1. **Get the current code into Place1.** Open the existing Place1 window, check the
   Rojo plugin says *Connected* (`rojo serve` running in the repository), and wait for
   the sync to finish. Check `ReplicatedStorage.Shared.Config` shows `VERSION` = the
   value in `src/shared/Config.luau`.
2. **File → Publish to Roblox As… → Create new experience.** Name: `CTU Private Alpha`
   (any name works; avoid the final game name). Creator: your own account (not a
   group). Genre and devices: leave as they are. Click **Create**.
3. **Game Settings → Permissions → Playability: Private.** Not *Friends*, not *Public*.
   Save. Only you (the owner) can join.
4. **Game Settings → Security:**
   - **Enable Studio Access to API Services: On** (Studio then uses the DEV store
     instead of memory; it still never touches ALPHA or PROD).
   - **Allow HTTP Requests: Off.** **Allow Third Party Sales / Teleports: Off.**
5. **Game Settings → Places → CTU Private Alpha → ⋯ → Edit / Configure Place:**
   **Max Players 8** (KNOWN_ISSUES #4). Server fill: Roblox optimised. Save.
6. **Workspace properties** (Explorer → Workspace): `StreamingEnabled` **true**
   (WorldService warns in the log if it is off). **Lighting:** current Studio no
   longer shows `Lighting.Technology`; it has `LightingStyle` and
   `PrioritizeLightingQuality` instead. Leave them as they are (checked 2026-12-10:
   Soft, on); the zones were tuned under these defaults. If you change anything,
   **File → Publish to Roblox** again.
7. **Do not edit** `src/server/Data/DataConfig.luau`. `ProductionPlaceIds` stays `{}`.
8. **Monetisation stays off:** Game Settings → Monetization: no passes, no products,
   paid access off. Do not set a price.
9. **Check Studio:** press Play once. Output shows
   `Using profile store CTU_Players_DEV_v1` (no `(memory)`). Stop.
10. **Check the live server:** open the experience page (Creator Dashboard →
    Creations → CTU Private Alpha → *View on Roblox*), press Play. Press **F9** (Developer
    Console) → **Server** log: it must show `Using profile store CTU_Players_ALPHA_v1`.
    No debug-level lines appear there: `Config.DEBUG` is off on live servers, so the
    testing aids (`DebugAccess`) do not exist.

### Letting alpha testers in, safely

A Private experience admits only its owner and people given access by you:

- **Game Settings → Permissions → Collaborators** (or Creator Dashboard →
  Collaborators): add each tester's Roblox account with **Play** permission only.
  Never *Edit* (an editor could change the code, the stores or the settings).
- Remove testers the same way when the alpha ends.
- Do not switch Playability to *Friends* or *Public* to "make it easier": that admits
  people you did not invite.
- Send testers `docs/PLAYTEST_CHECKLIST.md`, and ask them not to share the link.

### Updating the alpha

Sync with Rojo into Place1, then **File → Publish to Roblox** (not *Publish As*). On the
Creator Dashboard, **Shut down all servers** (or *Migrate to latest update*) so
testers get the new version. BindToClose saves everyone first.

### Resetting the alpha's saves (only if needed)

Change `StoreNames.Alpha` to `CTU_Players_ALPHA_v2` in a commit that says why, publish,
and shut down all servers. The old store is simply no longer read.

## 2. Live persistence tests (blocker #32)

Run on the live alpha place (Roblox client; ALPHA store). Repeat P1 once in Studio with
API access on (DEV store) to check both namespaces.

| # | Steps | Pass when |
| --- | --- | --- |
| P1 | New player joins, finishes the tutorial, earns credits, captures and stores a Blob, buys one upgrade. Leave. Rejoin. | Credits, XP/rank, discovered species, archive statistics, stored anomaly, upgrade and tutorial state are back. |
| P2 | Stay 5 minutes (two autosaves). Force-close the Roblox client. Rejoin after 30 s. | Progress up to the last autosave (≤ 2 min old) is back; no data loss beyond that. |
| P3 | With an anomaly contained, leave for 10 minutes, rejoin. | Offline income and stability changes match the offline rules (capped); never a negative or absurd balance. |
| P4 | Leave during a breach. Rejoin. | The anomaly is back in its chamber at the recovery stability with its need active (KNOWN_ISSUES #30). |
| P5 | Shut down the server (Creator Dashboard → Shut down all servers) while playing. Rejoin. | Saved progress is back: BindToClose saved everyone. |
| P6 | Change a setting (Reduce Motion, hints). Rejoin. | Settings kept. |
| P7 | (Phase 7E Part 2) Buy Inventory Expansion II and Applied Research 1; store two of the same species; transfer a third specimen to the archive; wait for one autosave (2 min). Leave. Rejoin. | Both upgrades, both chambers (the second showing ×0.50), the archived specimen gone and its "archived" count kept, discovery record intact. The archived specimen never comes back. |

| P8 | (Phase 7F) Interrupted save after an archive. Hold at least one captured specimen. Open F9 → Server log. Transfer one specimen to the archive, wait until the log shows `early save done` (about 5 s), then force-close the Roblox client. Rejoin. Then repeat, but force-close **within 2 s** of the transfer. | Both times: the archived specimen is gone and its "archived" count is kept. The second case relies on the leave save, not the early save. If the specimen ever comes back, note how many seconds passed (KNOWN_ISSUES #66). |

Record the date, place version and result of each test in DEVELOPMENT_LOG.md.

## 3. Cross-server session locking (blocker #33)

Needs two live servers of the private place (Studio's local servers do not share a
real DataStore with each other).

| # | Steps | Pass when |
| --- | --- | --- |
| L1 | Join server A. Without leaving, join a different server B with the same account (e.g. from a second device, or teleport via the "Join" link of another server). | Server B does not load a copy: it retries for about 20 s (`LockRetries` × `LockRetryDelay`), then shows "Your data is still being saved by another server…". Server A keeps the profile; no credits are duplicated. |
| L2 | Earn credits on A, leave, then immediately join B. | B loads after A's final save; the credits earned on A are present (no rollback). |
| L3 | Crash simulation: join A, earn credits, then use **Shut down all servers** mid-session and join B within a minute. | B loads (lock released by the shutdown save) with progress up to that save. |
| L4 | Stale lock after a real server crash. There is no safe way to fake a crash on a live server, so this is covered by the mock-store tests (`tests/specs/data.spec.luau`: stale lock taken over after `LockTimeout`, old session gets `LockLost`). If a live crash ever happens, note whether the player could rejoin within 10 minutes. | Optional live check; the tests must pass. |

## 4. Multiplayer tutorial and economy tests (blocker #34)

Use **Studio → Test → Clients and Servers → 2 players** (memory or DEV store), then
repeat once on the live private place with two accounts.

| # | Steps | Pass when |
| --- | --- | --- |
| M1 | Two new players do the tutorial at the same time. | Each sees only their own steps and plot; one finishing does not skip the other's steps. |
| M2 | Player A captures a Blob while B watches. | Only A's inventory changes; B's tutorial step for capturing does not advance. |
| M3 | Both buy upgrades by clicking the shop terminal (not the command bar). | Each player is charged once; the upgrade appears only in their own facility (KNOWN_ISSUES #27). |
| M4 | A breach in A's facility while B is visiting. | B can help recapture; credits/contracts go to the right player. |
| M5 | Both leave and rejoin. | Each gets their own progress back (no swap). |

## 5. Phase 7A anomaly checks for the same session

While a two-player server is up, also check: a Mimic can't be captured until it is
scanned for 2.5 s, a Shard needs the Improved Scanner, crystal growths in a chamber
can each be removed only once, and archive statistics survive a rejoin (P1).

## 6. Phase 7B checks for the same session

With two players: one qualified and one not. The unqualified player is refused at the lift and,
if moved into the mine, is returned to the hub within a second. Both see the same
Echo decoys; scanning a decoy dissolves it for both. A breach alarm (sound and red frame)
plays for players near the facility.

Phase 7B completion: with two players near a Colossus, a slam disrupts only the player inside the
ring, and only the capturing player gets "Moving Mountains". Store it without Reinforced
Containment (refused), then with it. Run the integrity check and repair both cracks. Breach the
Echo: its false signals refuse capture and pay nothing. Each mine contract pays once, and is not
paid again after a rejoin (needs the live store, blocker #32).

## 7. Phase 7C checks for the same session

With two players, one qualified for Site Zero and one not: the unqualified player is refused at the
service elevator and returned to the hub within a second if moved inside. Both stand in an Eclipse
blackout: both see the lights go out, and both scanners are disrupted. Two players recapture an escaped
Unknown together, both dodging its telegraphs; only the owner's chamber gets it back. Each Site Zero
contract pays once and not again after a rejoin (needs the live store, blocker #32). Store an Unknown,
rejoin mid-maintenance: the stages restart from stage 1 (KNOWN_ISSUES #48).

## 8. Phase 7D world event checks for the same session

Leave the server running past its first scheduled event (10–20 minutes) without the debug hook: the
warning, the card and the start should appear on both players' screens. With two veterans, run a
Containment Crisis: the second player maintains the first player's chamber (counts for both), but cannot
use the transfer terminal. Run a Power Failure with one beginner (tutorial not finished): the beginner's
chambers keep their stability. Have one player leave during an event and rejoin before it ends: their
contribution is kept; leave until the end and they get nothing. Each event reward is paid once, and not
again after a rejoin (needs the live store, blocker #32).

## 9. Phase 7E Part 2 checks for the same session

With two players: a player away from their own facility gets "Return to your facility" when trying to transfer to the archive. A full inventory (12 cells) can be emptied one specimen at a time and capturing works again. Both players stay in Site Zero for an hour, moving: run `CTU_AnomalyDebug:Invoke("Cooldowns")` (Studio) or watch for natural spawns. Eclipse and Unknown cooldowns go down only while someone eligible is inside, and faster with two. On a fresh server neither is ready at once.

## After the tests

- Remove KNOWN_ISSUES #28, #29, #32–#34 only for the tests that passed; log the
  rest with what failed.
- Live event scheduling (blocker #63): leave two live servers running for an hour and
  note when each one's events started; they are independent today.
- The release step (later, with approval): add the release place id to
  `DataConfig.ProductionPlaceIds`, re-run P1 on the release place before it is made
  public.
