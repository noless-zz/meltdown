# 0026 Your own ship glides after a correction of up to 14 m

Date: 2026-12-28. Chosen by the lane-c Builder run for #3160 (MP-6, MP-8, CMF-8) within that issue's
acceptance criteria. It replaces the size of 8 m chosen in #2959 for the own ship. The owner may change the
number. **Since #3381 the size is 22 m; see the end.**

## Decision

When the host's answer puts the player's own ship somewhere else, the drawn ship glides there by at most
0.15 m a tick beyond its flight, up to a distance of **14 m**. Before, that was 8 m. Further than that it is put
right in one step, as before. The number is `at_once_m` in `game/data/coop/own_ship_shift.json`.

A teammate's ship keeps its own size, 10 m (record 0025).

## Why

In a cut the headset flies on for at most 60 ticks and then waits. The host lets the ship drift meanwhile. So how
far apart the two can be is known from the ship's numbers:

| Flown flat out into a cut | Furthest apart |
| --- | --- |
| The ship as it is | 11.2 m |
| With `torsion_drive`, the engine part that makes it cruise fastest | 13.5 m |
| With the afterburner on all the time | 20.3 m |

With 8 m, nearly every cut in full flight made the view jump. With 14 m none does without the afterburner.

## Price

- After the longest glide without the afterburner the ship is drawn in its place again after 1.5 s; for 8 m it
  was 0.9 s. Until then the pilot flies a ship that is really some metres away. A wall, debris or the
  reactor between the two places still ends the glide at once (#2959, #3009).
- A pilot who holds the afterburner into the cut can still see one jump. Covering that takes a glide of over two
  seconds with the ship drawn up to 20 m from its place.

## Added on 2026-12-28 (#3202)

The Coldfire Nozzle has the thrust for its top speed now and cruises fastest, at 25.1 m/s. Worked out as in the
table, a ship with it can be 14.6 m off after a cut, 0.6 m more than the glide covers, and 23.5 m with the
afterburner on. So in the worst cut its pilot can see one jump without the afterburner. The size stays 14 m here;
covering it takes 15 m.

## Added on 2026-12-31 (#3255): 15 m

The size is **15 m** now, so that the worst cut worked out above, 14.6 m with the Coldfire Nozzle, glides too.
The longest glide without the afterburner takes 1.6 s instead of 1.5 s, and one of the full 15 m takes 1.7 s.

- `test_own_ship_shift_engines.gd` works the distance out for every engine part in `data/ship_parts/` and fails
  when the glide does not cover one. A faster part then needs a larger size here, or less speed.
- **A rare jump is left at high latency.** The table holds for one correction. When the host's missed ticks come in
  two bursts, the second correction is added to a glide that has only begun. Of 128 flights with the Coldfire
  Nozzle at 75 and 150 ms one way and cuts of 1 to 1.12 s, 3 jumped, by 15 to 20 m, all at 150 ms. In 352 flights
  at 5 and 150 ms with cuts of 0.9 to 5 s none did; the furthest was 14.9 m. A larger size would hide it, but the
  cause is the second correction.
- With the afterburner held into the cut, one jump is still possible, as before.

## Added on 2027-01-02 (#3381): 22 m

The size is **22 m** now, and the largest the file may say is 22 instead of 20. The rare jump named above is gone.

**What happens.** The first burst puts the ship back and the glide begins. Until the second one comes the headset
flies on from there, for up to 60 ticks more, while the host's ship drifts to a stop. The second correction holds
all of that. Worked out without a network, for every length of the two bursts and the gap:

| Flown flat out, no afterburner | One answer | Two bursts |
| --- | --- | --- |
| The ship as it is | 11.2 m | 15.3 m |
| With `torsion_drive` | 13.5 m | 19.4 m |
| With `coldfire_nozzle` | 14.6 m | 21.6 m |

21.6 m is the end of it: with longer bursts or a longer gap the headset waits and the host's ship stands. 20 m was
not enough. One real flight on a busy machine had its bursts 43 ticks apart and jumped by 21 m.

**Flown over a real connection:** the Coldfire Nozzle, 75 and 150 ms one way, cuts of 1 to 1.12 s, 128 flights each time.

| | 15 m | 22 m |
| --- | --- | --- |
| Quiet machine | 12 jumped, by 15.1 to 15.2 m | 0 jumped |
| Busy machine | 2 jumped, by 14.9 and 21.2 m | 0 and 0 jumped (flown twice) |

**Why not wait with the correction until the backlog is in.** The 12 on the quiet machine came at 75 ms, most of them in
a single step: the headset flew a few ticks more while it worked the answer out. Waiting does not help those, it has the
pilot fly the wrong place for longer, and it costs them time before the ship listens again.

**Price.** A glide of the full 22 m takes 2.5 s, where 15 m took 1.7 s. In that time the pilot flies a ship that is
really some metres away. It happens only where the view used to jump. When the ship listens again has not changed.

**A repair is put right at once, however near.** Until now only its distance told it from a correction, so one within 15 m
of the wreck glided, and 22 m would have taken in more of them. `ClientPrediction` now says when the agreed game brought
a destroyed ship back. A tow moves the pod and not the ship, and a rejoin starts in its place, as before.

**What is left.**

- With the afterburner held into the cut the ship can be 21 m off after one answer, 24 m with the Coldfire Nozzle, and
  31 and 35 m after two bursts. Over 22 m it jumps.
- Three bursts, each about half a second or more from the next, can leave the Coldfire Nozzle 28 m off. No flight did.
