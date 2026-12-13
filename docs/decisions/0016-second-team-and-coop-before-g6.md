# 0016 A second team for two days, and co-op starts before G6

Date: 2026-12-13. Decided by the owner in his chat session (13 Dec, 22:35 to 22:40 Israel
time), issue #2284. It takes effect when the pull request that adds this file merges.

## The owner's words

"i think we can boost 10x for 2 days here and test this environment for development and
not scheduled one in a project. like two teams working on issues in parallel? maybe do the
co-op and work in tandem with project schedular which is finishing G6 task"

He was shown a plan (four playtest fixes first, then a first slice of co-op) and picked
"Fixes, then start co-op".

## Decision 1: a second team works issues labelled `team-2`

From this record's merge until 2026-12-16 05:00 Israel time, or earlier if the owner says
so, a second team works beside the scheduled tasks. It is made of Claude sessions started
from the owner's chat channel, not by a schedule.

- **Claim.** The team's issues carry the label `team-2`. They never carry `ready`, a lane
  label or `in-progress`, so no Builder takes them and no lane's 40-minute check stalls on
  them. A team run comments "Team-2 run started" on the issue it takes.
- **Planner.** Leaves every open `team-2` issue as it is: it does not shape it, label it
  `ready` or `triage`, give it a lane, rewrite it, or count it when balancing lanes. This
  holds also when the issue carries `triage` or `playtest`. The Status issue lists the
  `team-2` issues and their pull requests under their own heading.
- **Builders.** Unchanged. A `main-red` issue is still taken by the next Builder run
  whatever caused it; the team fixes a red `main` its own merge caused as soon as it sees it.
- **Reviewer.** Unchanged: it reviews, batch-tests and merges the team's pull requests like
  any other. The team never merges its own pull request.
- **Work rules.** The team follows `CLAUDE.md` and steps 6 to 12 of
  `docs/routines/builder.md`: branch `issue-<number>-<short-slug>`, one issue per pull
  request, tests as CI runs them, and a devlog entry named
  `docs/devlog/<YYYY-MM-DD>-<HHMM>-team2-issue-<number>.md`.
- **Files.** The team does not edit the files the Status issue lists as owned by a lane.
  When an issue would need one, it stays open and the owner or the Planner decides.

The four playtest fixes the team takes first: #2279 (the `quest-pc` runner starts by
itself), #2280 (the skin preview imports the project itself), #2277 (`winter_holiday`
shows snow on the mine wall) and #2260 (the aim ray ends on the checklist board's buttons).

## Decision 2: one-time pass, M5 co-op starts while gate G6 is open

Requirements section 9 and decision record 0008 say M5 starts after gate G6 closes. As a
single exception, like record 0012, the team may build a first slice of M5 now:

- It covers only `team-2` issues in milestone M5 opened during these two days. The Planner
  does not plan M5, label M5 issues `ready` or write new ones.
- Work that needs only automated tests comes first: a network soak with injected latency
  and loss and a state-hash desync check (G5's automated half, MP-6), bandwidth per client
  and host (MP-7), robots scaled by player count (COOP-1), and a run won when one ship
  escapes (COOP-4).
- Anything that needs a design choice the requirements leave open (prediction against
  lockstep, room codes and relays, voice) gets a `needs-human` question, not code.
- M4b still opens after G6 closes (#1886). Gate G6 stays the owner's, and nothing here
  ticks or waives any part of it.

## When the two days end

The team stops taking new issues. Open `team-2` issues keep the label until the owner says
whether the Planner takes them over; then the Planner removes `team-2` and shapes them as
usual. M5 issues the team leaves open are not `ready` until G6 closes, unless the owner says
otherwise.

## Why

The owner wants to compare a channel-run team with the scheduled setup, and the scheduled
lanes are finishing M6's last after-gate work while G6 waits on his device run and headset
session. The fixes he filed today help that session; co-op lives mostly in `game/net/`,
which no lane is editing.
