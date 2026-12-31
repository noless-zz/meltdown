# 0016 Two independent tracks: the Duet team builds M5 while the scheduler finishes M6

*The division of work (decisions 1 and 2) no longer holds: since 29 December the scheduled Builders do all of M5
(decision record 0030, #3300). That M5 goes ahead beside M6, what gate G5 asks for, and the choices about the game
below stand, as later records changed them.*

Date: 2026-12-13. Decided by the owner in his chat session (13 Dec, 22:35 to 22:43 Israel
time), issue #2284. It takes effect when the pull request that adds this file merges.

## The owner's words

22:35: "i think we can boost 10x for 2 days here and test this environment for development
and not scheduled one in a project. like two teams working on issues in parallel? maybe do
the co-op and work in tandem with project schedular which is finishing G6 task"

22:40, shown a plan of four playtest fixes and then co-op: "Fixes, then start co-op".

22:42: "i want to approve parallel of duet and project schedular each must close its own
gate to continue, but is independent work from one another so not blocked. i want to test
how fast duet can close m5 with best and all requested feature as you suggested plus other
i've brought up in tickets"

## Decision 1: two tracks, each with its own gate

- **The scheduled track** (Builders in lanes a, b and c, Reviewer, Planner) keeps M6 and
  gate G6, then M4b, as planned. Nothing in it waits for M5.
- **The Duet track** is a team of Claude sessions started from the owner's chat channel in
  Claude Duet, not by a schedule. It owns all of M5 and gate G5. Nothing in it waits for G6.
- Each track stops at its own gate: only the owner closes G5 and G6, after a headset session
  (DEV-6). A gate open on one track never holds the other.
- Like record 0012, this is an exception to the order in requirements section 9 and to
  record 0008's "M6 before M5", which say M5 starts after G6. The wording of section 9 is
  the owner's to change; until he does, this record is what holds for M5. M4b still opens
  after G6.

## Decision 2: how the tracks stay apart

- **Claim.** Every Duet issue carries the label `team-2`. It never carries `ready`, a lane
  label or `in-progress`, so no Builder takes it and no lane's 40-minute check stalls on it.
  A Duet run comments "Team-2 run started" on the issue it takes.
- **Planner.** Leaves every open `team-2` issue and milestone M5 alone: it does not shape,
  label, lane, rewrite or write issues there, and does not count them when balancing lanes,
  also when an issue carries `triage` or `playtest`. The Status issue lists the Duet track
  (open `team-2` issues, their pull requests and gate G5) under its own heading. A
  `playtest` issue the owner files about co-op belongs to the Duet track: the Planner adds
  `team-2` and milestone M5 to it and nothing else.
- **Builders.** Unchanged. A `main-red` issue is still taken by the next Builder run
  whatever caused it; the Duet team fixes a red `main` its own merge caused as soon as it
  sees it.
- **Reviewer.** Unchanged: it reviews, batch-tests and merges Duet pull requests like any
  other. A Duet run never merges its own pull request.
- **Work rules.** The Duet team follows `CLAUDE.md` and steps 6 to 12 of
  `docs/routines/builder.md`: branch `issue-<number>-<short-slug>`, one issue per pull
  request, tests as CI runs them, and a devlog entry
  `docs/devlog/<YYYY-MM-DD>-<HHMM>-team2-issue-<number>.md`.
- **Files.** The Duet team does not edit files the Status issue lists as owned by a lane.
  Co-op code lives mostly in `game/net/`; changes in `core/`, `gen/`, `meta/`, `view/` and
  `xr/` stay as small as the issue needs. When a Duet issue needs a lane-owned file, it
  waits and says so on the issue.
- **Its own planning.** A Duet planner session writes M5's issues and keeps gate G5's
  checklist, as the Planner does for the scheduled track.

Also on the Duet track: the playtest fixes #2279, #2280, #2277 and #2260.

## Gate G5

As requirements section 8 says:

- Automated: a 30-minute soak at 150 ms and 2% loss with zero desyncs; a hosting headset
  meets PRF-9; unit tests, the Monado smoke test and the `m5` device suite green on `main`.
- Human: two headsets at home plus one remote finish a run with voice.

## Choices the draft made (the owner may change any of them)

1. **Room codes (MP-4) through the server he already runs.** The dedicated server of
   `docs/server-hosting.md` also answers room codes: a host registers and gets a short code,
   joiners give the code, and the server relays traffic when a direct path fails. No new
   paid service. On one network, headsets find each other without it (MP-5).
2. **Prediction (MP-2, MP-6).** The host stays the only authority. Each client predicts
   its own ship ahead with its own inputs and, when the host's inputs for a tick arrive,
   rolls back to the last agreed state and replays. Other ships are shown from agreed state.
   *The last sentence is replaced by decision record 0021 (#2964): other ships are drawn where the
   prediction guesses them, smoothed.*
3. **Voice (MP-9).** First a spike picks a codec library that builds for Quest and Linux
   and has a free licence, recorded in `docs/licences.md` before it is added. If none works,
   the spike says so and asks the owner.
4. **Each player flies their own fitted ship** from their own profile (record 0008 left this
   open). Crew and unlocks earned are saved to every participant's profile (COOP-5).
5. **The host chooses the shaft;** the others see the same offer and the choice.
   *Replaced by decision record 0019 (#2700): any player may pick, and the host takes the first valid pick.*
6. **Versus and deathmatch (#2275) are not M5.** They need new MP requirements after G5.

## Why

The owner wants to compare a team run from his chat channel with the scheduled setup on
real work, and co-op lives mostly in `game/net/`, which no lane is editing. G6 waits on his
device run and headset session, not on more building, so M5 can go ahead beside it.
