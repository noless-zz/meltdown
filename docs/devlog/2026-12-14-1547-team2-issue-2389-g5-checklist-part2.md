# 2026-12-14 Team-2 (Duet Team B): G5 checklist, part 2 (#2389)

Part 1 (#2390) left three M5 checks marked "not in the game yet". They are reachable now, so the checklist covers them:

- `level_end` now walks the co-op run: the host picks the shaft, everyone flies the next level, deeper, and goes home after the last level or a loss (#2298, #2391, #2413).
- New part "Dropping out": `headset_off` (#2308, #2394) and `rejoin` (#2303, #2393).
- `test_g5_checklist_coverage.gd` maps those sources to the steps; `docs/checklists/g5.md` regenerated.

Still waiting: offering G5 beside G6 on the in-headset board needs `game/checklist_wiring.gd`, which lane-a is splitting in #2365. That part starts once #2365 merges.
