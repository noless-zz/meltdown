# 0018 The full device run is weekly and before a gate, not nightly

Date: 2026-12-21. Decided by the owner in his chat session of 19 December 2026, relayed in
issue #2754 (DEV-4, DEV-6, DEV-8). Recorded by a Builder run; the policy is the owner's, this
record only writes it down. It amends point 5 of decision record 0005.

It takes effect when the owner merges the pull request that carries it. The workflow runs on
his PC, so only he merges it (decision record 0003).

## The owner's words

"Do not I need to run nightly so often, it's a long test... Maybe change to weekly or testing
in milestones".

## What changes

Point 5 of record 0005 said: "A nightly device run executes `all` on `main`." It now reads:

5. **Regression.** The full device run executes on `main` **once a week**, in the night
   before Saturday (03:23 in Israel in winter, cron `23 1 * * 6`), and **before a gate is
   closed**. A failure opens one issue labelled `playtest` naming the failing suite and
   step, or updates that issue if it is already open. Like every `playtest` issue it
   outranks new features (DEV-7).

Between those runs:

- A single fix that needs the headset names its own steps, for example
  `tools\device_acceptance.ps1 -Steps wall_centres` (#1937), and otherwise waits for the
  next weekly or gate run.
- Nobody asks the owner for a full run because something merged.

## What does not change

- The suite the scheduled run uses keeps its name `nightly`, so scripts, reports and old
  results still match. Running the workflow by hand stays possible, with any suite.
- Everything else in record 0005: every milestone has a suite, the release candidate, the
  automated and human halves of a gate, and what stays human.
- Everything else in `.github/workflows/device-acceptance.yml`: only the schedule line and
  its comment change.

## Consequences

- A regression on the headset can now go up to a week before the scheduled run finds it.
  The unit tests, the Monado smoke test (record 0002) and the CI checks still run on every
  pull request, so only what needs the headset waits.
- `tools/check_device_workflow.sh` fails if the schedule is anything but `23 1 * * 6`, and
  `tools/test_check_device_workflow.sh` checks that it does.
- `docs/device-acceptance.md` says the same.
