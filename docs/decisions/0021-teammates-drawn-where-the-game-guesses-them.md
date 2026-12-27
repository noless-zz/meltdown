# 0021 A teammate is drawn where the game guesses they are now

Date: 2026-12-24. Decided by the owner on issue #2964 in his Planner session (24 Dec, 20:30 Israel
time). Recorded by the lane-a Builder run for #2964 (MP-10, MP-6, MP-2). Replaces the sentence "Other
ships are shown from agreed state" in choice 2 of decision record 0016. The rest of that choice holds:
the host stays the only authority.

## The owner's words

"2964 go with suggested guessing method"

That was option B of the issue: draw a teammate where the game guesses they are now, smoothed. The other
choice was to go on drawing them where the host last said they were.

## Decision

1. **Where a teammate is, how they are turned and how fast they go** come from the predicted game, the one
   the own ship is flown ahead in.
2. **When the host's answer corrects the guess, the drawn ship glides** to its new place instead of jumping
   there. Far off by more than a set size (a repair, a rejoin), it is put right at once. The numbers are in
   `game/data/coop/other_ship_glide.json`.
3. **Whether a teammate is destroyed, escaped or dropped out, and their hull,** still come from the agreed
   game, so nobody is shown lost on a guess. So do the sounds of what happened to their ship (#2742).
4. Only what is drawn and heard changes. The simulation, its hashes and the inputs do not (MP-2, ARC-3).

## Why

The own ship flies ahead of the agreed game and bumps into teammates where it guesses them. Drawn from the
agreed game they were a round trip behind that: at 150 ms one way, a bump over 2 m/s was felt with the
teammate drawn 4.3 m away in the middle case and 18.8 m at most, though ships that touch are 2 m apart.

The price is that a guess can be wrong: when a teammate turns or stops, the ship drawn goes on for up to a
round trip and then glides back.

## Choices the Builder made (the owner may change any of them)

- **A teammate within 8 m glides faster** (0.1 s, at most 1 m a tick) than one further off (0.3 s, at most
  0.3 m a tick). A slower glide near the own ship left one bump in six drawn over 3 m away at 150 ms.
- **More than 8 m is taken at once,** the size used for the own ship (#2959). At 5 m the bumps came out as
  well, but teammates jumped three times as often.
  *Now 10 m, and a ship that touches yours is drawn near its place: decision record 0025 (#3131).*
- **A wall comes first.** A gliding ship slides along a wall. Where rock lies between the drawn place and
  the true one, it crosses in one step and is never drawn inside it.
