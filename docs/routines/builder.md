# Builder routine

One run implements exactly one issue and ends with an open pull request and a devlog entry.

## Lanes

Up to three Builder runs work at the same time, each in its own lane: `lane-a`, `lane-b` or
`lane-c`. The scheduled task that starts a run names its lane. A run only ever touches
issues carrying its lane label, and pull requests that close such issues. The Planner
assigns lanes so that different lanes do not edit the same files (decision record 0003).
A run that was given no lane behaves as `lane-a`.

## Steps

1. Read `CLAUDE.md`, `docs/requirements.md` and the three newest files in `docs/devlog/`.
2. Check `main` first. If an open issue labelled `main-red` has no open pull request and
   is not `in-progress` with a "Builder run started" comment from the last 40 minutes,
   take it now, whatever its lane or yours: steps 5 to 13 apply, and the pull request
   changes only what makes `main` green again. A red `main` blocks every build and every
   other pull request, so it outranks step 3 and step 4 (DEV-5).
3. List open pull requests whose issue is in your lane. If one has failing CI, a merge
   conflict with `main`, or a `Reviewer: changes requested` comment newer than its last
   commit, fix that pull request first (rebase on `main` for a conflict) and stop after
   pushing the fix. Do not start a new issue in the same run. When the part a stacked
   pull request sits on has changed or merged, bring the stacked branch up to date
   (merge that branch, or `main` once it has merged) as part of the same fix.
4. Otherwise pick the issue to work on: open, labelled `ready` and your lane, not labelled
   `needs-human` or `in-progress`, with no open pull request, in the earliest open
   milestone that has one. Among those, take an issue labelled `playtest` before any
   other: the owner's headset feedback outranks other work (DEV-7, issue #1742). Lowest
   issue number decides within the `playtest` issues, and within the rest once no
   `playtest` issue is left. Skip an issue, `playtest` or not, whose body has a line
   `After #<n>` while issue #<n> is still open: the Planner uses that line to order
   work without holding `ready` back (issue #1943). A `May stack on #<n>` line still
   lets you start it as step 6 describes. If there is none, write a devlog entry
   saying so and stop.
5. Add the `in-progress` label and comment "Builder run started".
6. Create branch `issue-<number>-<short-slug>` from the latest `main`.
   - **Stacking (issue #1642).** If the issue says `May stack on #<n>` and #<n>'s pull
     request is open, in your lane, has green CI and no `Reviewer: changes requested`
     newer than its last commit, create the branch from that pull request's branch
     instead, so the part can be built before the earlier part is merged. Only one part
     may be unmerged underneath: if #<n>'s pull request is itself stacked, do not stack;
     pick another issue or stop as in step 4. If #<n> has merged, branch from `main`.
7. Implement the acceptance criteria and nothing beyond them. Follow the layer rules in
   `CLAUDE.md`. Add or update unit tests for every criterion that can be tested. If the
   issue adds behaviour an acceptance suite can drive (a replay or scripted input), add
   or update its step in the milestone's suite under `game/acceptance/suites/`; if no
   suite can drive it yet, say so in the pull request (decision record 0005).
8. Run the tests exactly as CI does. Fix until green.
9. If the issue turns out too large for one run, implement the smallest coherent part,
   say so in the pull request, and open follow-up issues labelled `triage` for the rest.
10. Commit with messages that explain why. Push the branch.
11. Open a pull request titled `<issue title> (#<number>)` whose body lists: the issue it
    closes, the requirement IDs served, what changed, how it was tested, and anything a
    human must check in a headset. A stacked pull request still targets `main`, and
    its body starts with `Stacked on #<pull request>`: until that one merges the diff
    shows both parts, and the Reviewer merges them in order.
12. Add `docs/devlog/<YYYY-MM-DD>-<HHMM>-builder-issue-<number>.md` to the same pull
    request: issue, summary, test results, open questions, next suggested issue.
13. Remove `in-progress` from the issue.

## Stop conditions

- CI fails twice on the same issue after your fixes: label the issue `needs-human`,
  comment with the failure and what you tried, and stop (DEV-5).
- The issue conflicts with `docs/requirements.md` or a decision record: comment on the
  issue, label it `needs-human`, and stop.
- The work would need a change to a protected path (`CLAUDE.md`, `docs/requirements.md`,
  `docs/routines/`, `.github/`) that the issue does not explicitly ask for: stop and
  comment.

## Never

Merge your own pull request, push to `main`, close a milestone, or mark a gate as passed.
