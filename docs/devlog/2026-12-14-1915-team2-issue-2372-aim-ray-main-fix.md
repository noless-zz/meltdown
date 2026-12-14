# 2026-12-14 Team-2 (Duet Team B): main red after #2425 and #2419 met (#2372)

Main went red at 57b07092: `test_m6_aim_ray_targets_step::test_the_runner_passes_the_step_in_both_hand_modes` failed on "pointing at slot primary[0] the ray ends at (0.0495, 1.0916, 3.888), not across from it".

Cause: each pull request passed on its own, and their combination failed. #2425 (ship silhouette) set the cradle ship's primary mounts at z -0.55 to keep them out of the aim at the Fitting Bay screen's `primary[0]` row. Its CI ran before #2419 (station distance) merged, and #2419 changes where the Fitting Bay screen stands. Together, the mount at -0.55 is again inside its pick radius of that aim, so the ray's dot goes to the mount. The batch test (#2426) held #2419 to #2423 but not #2425.

Fix, data only (ARC-4): the primary mounts move to z -0.45 in `view/ship_look.json`. The barrels (0.2 m long) still stand 0.15 m out of the pods' fronts at z -0.4. Locally, -0.4, -0.45 and -0.5 pass and -0.55 and -0.65 fail, so -0.45 leaves a margin on both sides.

Tests: `test_m6_aim` 4/0, plus the ship, fitting, skin and station tests listed in the pull request.
