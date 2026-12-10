# Release Testing — Contain the Unknown

Saved progress (Phase 6) is fully tested against a mock DataStore in Lune, but has
**never run against a real Roblox DataStore**. Until every test below passes on a
private development place, these stay **release blockers** (KNOWN_ISSUES #32–#34).

Hard rules for every step here:

- **Do not publish the game publicly.** The test place stays Private.
- **Do not enable production DataStore access.** `DataConfig.ProductionPlaceIds`
  stays empty, so every server (Studio, the test place, any other place) uses
  `CTU_Players_DEV_v1`. Only the release itself adds the real place id.
- Nothing here costs Robux or needs a paid service.

## How DEV and PROD stay apart

`DataService.chooseStore` picks the store:

| Where it runs | `ProductionPlaceIds` | Store used |
| --- | --- | --- |
| Studio, place not published or API access off | — | in-memory store (lost on stop) |
| Studio, published place with API access on | ignored (Studio never uses PROD) | `CTU_Players_DEV_v1` |
| Live server of the private test place | empty | `CTU_Players_DEV_v1` |
| Live server of the release place | contains its id | `CTU_Players_PROD_v1` |

The server log line `Using profile store CTU_Players_DEV_v1` (or `… (memory)`) at
start confirms the choice. If any test server ever prints `PROD`, stop and report it.

## 1. Publish a private development place

1. In Studio, open the project place (Place1) with the Rojo plugin connected, so
   the place holds the current code.
2. **File → Publish to Roblox As… → Create new experience.** Name it something like
   `CTU Dev Test`. Leave genre/devices as they are. Publish.
3. **Game Settings → Permissions:** Playability **Private**. (Friends / Public
   would let strangers in: don't.)
4. **Game Settings → Security:** turn on **Enable Studio Access to API Services**
   (Studio can then use the DEV DataStore instead of the memory store).
   Leave HTTP requests off; the game does not use them.
5. **Game Settings → Places → (the place) → Configure:** Max Players **8**
   (KNOWN_ISSUES #4). Optionally turn on `Workspace.StreamingEnabled` if it is off.
6. Do **not** edit `src/server/Data/DataConfig.luau`. `ProductionPlaceIds` stays `{}`.
7. Play in Studio once and check Output for `Using profile store CTU_Players_DEV_v1`
   (no `(memory)`): Studio is now reading and writing the DEV store.

To let a second tester join a private place, add them in
**Game Settings → Permissions → Collaborators** (play access), or test with two
Studio clients (below).

## 2. Live persistence tests (blocker #32)

Run on the published place (Roblox client, or Studio with API access on).

| # | Steps | Pass when |
| --- | --- | --- |
| P1 | New player joins, finishes the tutorial, earns credits, captures and stores a Blob, buys one upgrade. Leave. Rejoin. | Credits, XP/rank, discovered species, archive statistics, stored anomaly, upgrade and tutorial state are back. |
| P2 | Stay 5 minutes (two autosaves). Force-close the Roblox client. Rejoin after 30 s. | Progress up to the last autosave (≤ 2 min old) is back; no data loss beyond that. |
| P3 | With an anomaly contained, leave for 10 minutes, rejoin. | Offline income and stability changes match the offline rules (capped); never a negative or absurd balance. |
| P4 | Leave during a breach. Rejoin. | The anomaly is back in its chamber at the recovery stability with its need active (KNOWN_ISSUES #30). |
| P5 | Shut down the server (Creator Dashboard → Shut down all servers) while playing. Rejoin. | Saved progress is back: BindToClose saved everyone. |
| P6 | Change a setting (Reduce Motion, hints). Rejoin. | Settings kept. |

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

## After the tests

- Remove KNOWN_ISSUES #28, #29, #32–#34 only for the tests that passed; log the
  rest with what failed.
- The release step (later, with approval): add the release place id to
  `DataConfig.ProductionPlaceIds`, re-run P1 on the release place before it is made
  public.
