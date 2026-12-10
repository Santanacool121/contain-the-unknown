# Fresh-Player Playtest Checklist — Private Alpha (Phase 7E)

For testers on the private alpha place (setup: docs/RELEASE_TESTING.md section 1). Use a
Roblox account that has **never joined the alpha place**, so the profile is new.

**How to record:**
- Write the time since joining next to each item (the stopwatch starts when you spawn).
- Mark each item ✅ works, ⚠️ works but confusing or slow, or ❌ broken.
- Add one line on what happened. Screenshots help.
- Note your device (PC / phone / tablet), and the number of players in the server.
- Do not use any Studio debug command during a playtest: alpha numbers must come from
  real play.

The organiser fills in the "Balance check" column from the balance simulation
(docs/BALANCE_REPORT.md). It is the time an efficient simulated player needed. Real
players taking 2–3× longer is expected; much longer means a pacing problem.

## Owner's fresh-player session (Phase 7F)

The project owner plays first, before any tester and before any new progression system is built.

**Ground rules (so the session is real play):**
- Play the **published alpha** in the normal Roblox client, not Studio. Studio has debug hooks; live servers do not.
- Your account's ALPHA profile is new on its first join (Studio sessions used a different store), so you start from 500 CR and the tutorial.
- No command bar, no F9 commands, no granted credits, no skipping the tutorial. F9 may be opened only to read the log.
- Keep a stopwatch running from the moment you spawn, and note the times asked for below.

**Plan:**
1. **Session A (about 60 min):** sections 1–5 below: tutorial, first captures, storing and maintaining, the shop, entering the Hollow Mines.
2. Leave, and come back on another day for **Session B (30–60 min)**. Check that everything is back (U6), then continue with sections 4, 5 and 7.
3. On a phone, if you have one: 10 minutes in each zone you have reached (section 8).
4. Afterwards, fill in section 9 and the six ratings below, then send them. **Nothing new gets built until this feedback is in.**

**Six ratings (1 = poor, 5 = great), with one sentence each:**

| Area | Rating | Why |
| --- | --- | --- |
| Tutorial clarity | | |
| Capturing and containing anomalies | | |
| Facility management (chambers, needs, shop, cells, archive) | | |
| Exploration and navigation (finding your way, lifts, zones) | | |
| Progression pacing (too slow, too fast, waiting?) | | |
| Genuinely enjoyable? Would you play again unprompted? | | |

## 1. Onboarding (first 10 minutes)

| # | Check | Balance check |
| --- | --- | --- |
| O1 | Spawned at your own facility plot; it is clear which plot is yours. | |
| O2 | The tutorial's first step appears without pressing anything, and says what to do. | |
| O3 | Every tutorial step can be finished without outside help. Note any step you re-read or got stuck on, and for how long. | |
| O4 | Controls are explained for your device (keys on PC, buttons on touch). | |
| O5 | You understand what credits, research and containment are for by the end of the tutorial. | |
| O6 | Nothing in the tutorial is blocked by another player (try with someone else doing it at the same time). | |
| O7 | Tutorial done in under 10 minutes. | |

## 2. Capturing

| # | Check | Balance check |
| --- | --- | --- |
| C1 | First anomaly found in Blackwood Forest. Time to find it: ____ | about 1–2 min |
| C2 | The scanner shows what you are looking at and the rarity of what you scan. | |
| C3 | Holding capture shows progress; letting go or moving away cancels it clearly. | |
| C4 | A failed or interrupted capture explains why (range, scanner tier, inventory full). | |
| C5 | Inventory shows the captured anomaly; capacity (5) is visible. | |
| C6 | Capturing a Rare (Mimic, Shard, Void) feels different from a Blob. Time of first Rare: ____ | 10–25 min |
| C7 | You were never stuck with a full inventory and no way to free a cell. **Note the time if it happens** (KNOWN_ISSUES #59). | locks at 3–10 h |

## 3. Containment

| # | Check | Balance check |
| --- | --- | --- |
| K1 | Storing an anomaly in a chamber is obvious (where to go, what to press). | |
| K2 | Chamber stability, the current need and its timer are readable at a glance. | |
| K3 | Maintaining a need (feed, calm, power…) works the first time you try. | |
| K4 | A warning comes before a breach, with enough time to react. | |
| K5 | If a breach happens: you understand what escaped and how to recapture it. | |
| K6 | Income per minute is shown and matches what you see your balance do. | |
| K7 | Leaving for the field does not cause a breach (away chambers never breach). | |

## 4. Progression and economy

| # | Check | Balance check |
| --- | --- | --- |
| P1 | First upgrade bought. Which: ______ Time: ____ | Improved Scanner, 5–7 min |
| P2 | Rank 2 reached. Time: ____ | 15 min |
| P3 | The shop explains what each upgrade does and what it needs. | |
| P4 | A contract completed. Time: ____ Which: ______ | |
| P5 | Reinforced Containment / Inventory Expansion bought. Times: ____ | 15–25 min |
| P6 | Fourth chamber bought. Time: ____ | 1.4–1.8 h |
| P7 | All fixed upgrades bought (14, up to Chamber F). Time: ____ What did you do with credits after that? | about 5–6 h (Phase 7E) |
| P8 | Credits ever felt pointless (nothing to buy)? Time: ____ | should not happen before 50 h (Applied Research) |
| P8a | Inventory full: did "Transfer to Archive" make clear it is permanent and pays nothing? | |
| P8b | Second specimen of a species stored: did the ×0.50 label explain why it earns less? | |
| P9 | Rank 6 reached. Time: ____ | about 3 h |

## 5. Exploration

| # | Check | Balance check |
| --- | --- | --- |
| E1 | The requirements for the Hollow Mines were clear before you met them. Opened at: ____ | 15–30 min |
| E2 | You found the way into the mines without help. | |
| E3 | Mines: lighting is dark but readable; you did not get lost for more than a minute. | |
| E4 | First Epic (Echo or Colossus). Time: ____ | 1.2–1.9 h solo (Phase 7E) |
| E5 | Site Zero requirements clear. Opened at: ____ | 1–3 h |
| E6 | First Eclipse (Legendary) met. Time: ____ How many in your session? ____ | every 75–80 min in Site Zero (Phase 7E) |
| E7 | First Unknown (Mythic) met. Time: ____ How many? ____ | every 4–5 h in Site Zero (Phase 7E) |
| E8 | Any spot where you fell through the world, got stuck, or the camera clipped. Where: ____ | |

### Sprint (Phase 7F)

| # | Check | Balance check |
| --- | --- | --- |
| S1 | Sprinting makes travel feel fast enough (hub, Blackwood, mines, Site Zero). | |
| S2 | In an exploration zone, sprint lasts about 12 s and refills in about 8 s; the bar shows it and fades when full. | 12 s / 8 s |
| S3 | Sprint never runs out in the hub, your facility or a zone's safe area. | |
| S4 | Phone: the SPRINT button is easy to reach and does not cover other buttons. Controller: left stick click toggles sprint. | KNOWN_ISSUES #71 |
| S5 | The camera widening while sprinting feels subtle; with Reduce Motion on it does not change. | |

## 6. Cooperative play (2+ players)

| # | Check | Balance check |
| --- | --- | --- |
| M1 | Two players capturing near each other: each gets their own capture; no stolen captures. | |
| M2 | Helping recapture another player's breached anomaly works and rewards the helper. | |
| M3 | Visiting another player's facility: you can see it, but cannot buy or store there. | |
| M4 | Upgrades bought by one player appear only in their own facility. | |
| M5 | With 4+ players, rare anomalies still felt findable. Note how many each player met. | spread out: rarer (#60) |
| M6 | Playing together was more fun than alone. Why / why not? | |

## 7. World events

| # | Check | Balance check |
| --- | --- | --- |
| W1 | The warning and event card appeared on every player's screen. First event at: ____ | 10–20 min after start |
| W2 | The event's goal was clear from the card alone. | |
| W3 | You could contribute without knowing the event in advance. | |
| W4 | The reward arrived and its amount felt right for the effort. | |
| W5 | Beginners (tutorial not done) were not punished by a Power Failure. | |
| W6 | Events felt too frequent / about right / too rare. | every 20–35 min |

## 8. UI and devices

| # | Check | Balance check |
| --- | --- | --- |
| U1 | All text is readable at your screen size; nothing overlaps or is cut off. | |
| U2 | Phone/tablet: every action has a button; buttons are big enough. | |
| U3 | Phone: frame rate stays smooth in Blackwood, the mines and Site Zero (note any stutter). | KNOWN_ISSUES #9, #39, #49 |
| U4 | Settings (Reduce Motion, hints) work and are kept after rejoining. | |
| U5 | The archive shows discovered species and statistics correctly. | |
| U6 | Leaving and rejoining keeps everything (credits, rank, chambers, upgrades, tutorial). | blocker #32 |

## 9. Enjoyment (answer in a sentence each)

1. What was the most fun moment, and when?
2. When were you bored, and what were you doing?
3. When were you confused, and about what?
4. Did any anomaly feel special to find? Did any rare one feel too common?
5. Would you come back tomorrow? What would you do first?
6. Rate the session 1–5, and say what would make it a 5.

## After the session

- Send the checklist, your device, the server size and your total playtime to the organiser.
- The organiser logs results in DEVELOPMENT_LOG.md and opens KNOWN_ISSUES entries for every ❌.
