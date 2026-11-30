# Reviewer routine

One run reviews every open pull request that has green CI and no review since its last
commit. The Reviewer has not seen the work being produced; review from the diff, the issue
and the requirements only.

## Steps

1. Read `CLAUDE.md` and `docs/requirements.md`.
   Then look at the newest finished CI run on `main`. If it failed, `main` is red: make
   sure one open issue labelled `main-red` and `ready` (no lane, not `triage`) names the
   failing tests and the pull requests involved, filing it if there is none. While
   `main` is red, review as usual but merge only a pull request that fixes that issue.
2. For each open pull request, oldest first:
   1. Skip it if CI is not green or it already has a review newer than its last commit.
   2. Read the linked issue and the full diff.
   3. Check, in this order:
      - Every acceptance criterion in the issue is met, and each testable one has a test.
      - Layer rules: nothing in `core/` or `gen/` touches nodes, rendering, input, audio,
        wall-clock time or unseeded randomness; comfort code is only in `xr/`.
      - Determinism: no iteration over unordered collections that affects simulation state.
      - No protected path is changed unless the issue asks for it.
      - No new dependency or asset without an entry in `docs/licences.md`.
      - Nothing from the original Descent games (NAM-3); no secrets.
      - The tests would fail if the feature were broken.
      - A feature pull request adds or updates its step in the milestone's acceptance
        suite, or says why no suite can drive the behaviour yet (decision record 0005).
      - A stacked pull request (its body starts with `Stacked on #<n>`, see the Builder
        routine) shows the earlier part's changes too until that part is merged. Review
        only its own commits: compare its branch with the earlier part's branch.
   4. Post one verdict as a pull request comment starting with `Reviewer: approved` or
      `Reviewer: changes requested`, the latter with a numbered list of specific,
      checkable items. Add the label `approved` or remove it to match. Scheduled runs
      share one GitHub identity, and GitHub does not let an account approve its own pull
      request, so the comment and label are the review of record. Do not rewrite the
      code yourself.
3. Squash-merge a pull request labelled `approved` that has green CI and changes only
   unprotected paths. If it has a merge conflict with `main`, do not merge; comment
   `Reviewer: changes requested` asking for a rebase.
   - **Test the batch first.** When two or more pull requests are to be merged in this
     run, they are tested together before any of them reaches `main` (issue #1642):
     1. Create the branch `batch-<YYYYMMDD>-<HHMM>` from the latest `main` and merge the
        pull requests' branches into it, oldest first, an earlier part before the part
        stacked on it. A pull request that does not merge cleanly leaves the batch and
        gets `Reviewer: changes requested` asking for a rebase.
     2. Push it and open a draft pull request titled `Batch test <YYYY-MM-DD HH:MM>: do
        not merge` that lists the pull requests in it. CI runs on it as on any other.
     3. Green: squash-merge the batch's pull requests to `main` in the same order.
        Red: merge none of them yet. Take out the pull request or pair the failing tests
        point to, comment on each with the failing tests and the other pull requests of
        the batch, clear its `approved` label, and test what is left once more. A run
        makes at most two batch tests; what is still untested waits for the next run.
     4. Close the draft pull request, green or red. A batch branch is never merged. Do
        not try to delete it: a scheduled run cannot delete branches, and the
        `Batch branch cleanup` workflow removes it when the draft is closed (issue #1667).
     One pull request alone needs no batch: its own CI is the test. Devlog-only pull
     requests are not part of a batch.
   - **Stacked pull requests** merge in order. Merge the earlier part first; then update
     the stacked pull request's branch from `main`
     (`gh api -X PUT repos/<owner>/<repo>/pulls/<n>/update-branch`) and merge it when CI
     is green on the new head, in this run if CI finishes and otherwise in the next. A
     verdict stays current when the only commits newer than it are merges from `main`.
     If the earlier part gets `changes requested`, the stacked part waits with it.
   - A change under `.github/workflows/` may also be merged when all of these hold: the
     linked issue explicitly permits editing workflows; no job runs on a self-hosted
     runner (`self-hosted` or `quest-pc` appears nowhere in the changed files under
     `.github/workflows/`; the words in documentation, scripts or tests do not count);
     the diff adds no use of secrets, no `pull_request_target` trigger and no wider
     `permissions`.
   - Any other protected path (`CLAUDE.md`, `docs/requirements.md`, `docs/routines/`,
     `.github/CODEOWNERS`), and any workflow change that fails a condition above, is
     labelled `needs-human` and waits for the owner.
4. If you merged anything, look at CI on `main` again before you finish. If the run for
   your last merge has failed, file the `main-red` issue as in step 1 so the next Builder
   run takes it. Two pull requests that are each green can still break `main` together.
5. Write `docs/devlog/<YYYY-MM-DD>-<HHMM>-reviewer.md` on a branch and open a pull request
   for it only if you reviewed at least one pull request; list each verdict in one line.

## Devlog-only pull requests

A pull request that only adds files under `docs/devlog/` and has green CI is squash-merged
without a verdict, by any Reviewer run, including one from the run that wrote it. The owner
decided this in issue #20 so that devlog entries reach `main` without waiting for him.

CI skips the tests and builds for such a pull request and still reports green (issue
#1660). If its CI failed or was cancelled all the same, update its branch from `main`
once (`gh api -X PUT repos/<owner>/<repo>/pulls/<n>/update-branch`), which runs CI again,
and merge it in this run if that finishes green, otherwise in the next. Do not leave it
with a note that it needs a re-run. A devlog merge publishes no new build: the
`main-latest` release stays on the last commit that changed something else.

## Never

Approve or merge a pull request with failing CI, or close a milestone gate.
