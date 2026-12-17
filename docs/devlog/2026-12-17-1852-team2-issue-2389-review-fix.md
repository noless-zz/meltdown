# #2389 / #2465: the board's switch in the acceptance step

Taken over at the owner's request in his chat session on 17 Dec. The Duet run that opened #2465 had stopped after the review on 15 Dec.

The review's one item (decision record 0005): `m6/checklist_board` did not drive the new "Switch to G5" button.

- `checklist_board_check.gd`: after placing and pinning the board, the step presses the switch. On the next drawn frame it records which checklist shows, its rows and buttons, and a screenshot `board_switched`. It then presses the switch again. When the step ends it puts the owner's session, notes and placement back. The judge fails unless the switch showed another checklist on that checklist's own rows, with a "Switch to G6" button, and a second press came back to G6.
- `test_m6_checklist_board_step.gd` now also expects the switch to G5 measured with its screenshot listed, and the board left on G6.
- `main` merged into the branch (no conflicts).

Checked headless with Godot 4.7.2: `test_m6_checklist` 4/4, `test_checklist` 105/105, `test_g5` 8/8, `test_g6` 7/7, `test_acceptance` 224/224. With `switch_checklist` broken by hand, the step test fails.
