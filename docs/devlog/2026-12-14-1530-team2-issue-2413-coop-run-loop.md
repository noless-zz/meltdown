# 2026-12-14 Team-2 (Duet Team B): co-op run no longer loops level 2 (#2413)

From Noam's headset run: a hosted co-op mine kept flying the same level, with no way home or deeper.

- Cause: a solo run clears `escape_taken` and the spent shaft in `after_session`, which a co-op level never calls. After level 1's shaft pick, level 2 still held both. So level 2's escape offered no shafts, and its end (escape or loss) made `CoopNextLevel.of` build a "next" flight from the stale pick, with the same seed and index. Level 2 flew again and the base never opened.
- Fix: `CoopRun.begin_level()` clears both once a level's game is flying (after the handoff has read the shaft), and `CoopNextLevel.of` leads on only when the run has moved past the flight's own level.
- Tests: `test_coop_run_level_two.gd` hosts alone through `CoopStation` and `LevelStart`. Level 2's escape leads to level 3 with a new seed, and a loss on level 2 opens the base. Both fail on the old code with the reported loop.
