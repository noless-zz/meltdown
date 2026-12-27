# 0025 A teammate who touches your ship is drawn near their place at once

Date: 2026-12-28. Chosen by the lane-c Builder run for #3131 (MP-6, MP-10, MP-2) within that issue's
acceptance criteria. Replaces the size of 8 m in the Builder's second choice in decision record 0021. The
owner may change either number. All else in record 0021 holds.

## Decision

1. **While a teammate's ship touches the own ship** (centres within 2.1 m; ships that touch are 2 m apart),
   it is drawn at most 2.5 m from where the game has it, however far that takes it in one tick. The rest
   glides as before.
2. **A ship drawn more than 10 m off is put right at once.** Before, that was 8 m.

The numbers are `touch_m`, `touch_off_m` and `at_once_m` in `game/data/coop/other_ship_glide.json`.

## Why

The 14 bumps drawn further than 5 m had one thing in common. The host's answer moved the teammate 4 to 8 m,
right up to the own ship, and the bump was felt on that tick or one of the next two. A glide of at most 1 m a
tick cannot get there in time.

The first rule alone makes ships jump more often. The second takes more jumps away than the first adds. Over
the same 102 flights, 150 ms one way and 2% loss, two pilots starting together:

| | Before | First rule only | Both |
| --- | --- | --- | --- |
| Bumps drawn within 3 m, of 1,349 | 93.6% | 95.1% | 95.0% |
| Bumps drawn further than 5 m | 14 | 0 | 0 |
| Furthest | 8.1 m | 4.8 m | 4.8 m |
| Ticks that moved a ship over 1 m beyond its own motion | 2,170 | 2,637 | 1,581 |
| Those within 8 m of the own ship | 1,002 | 1,469 | 957 |

## Price

- The jump at a touch is one the pilot can see, but it comes with the bump.
- A ship far off that was guessed 8 to 10 m wrong now glides for about half a second where it used to jump.
  Over a whole flight a ship is drawn 0.47 m from the guess on average, where it was 0.40 m.
