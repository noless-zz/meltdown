# 0024 The co-op team votes for the next shaft and leaves the escape screen together

Date: 2026-12-27. From the owner's words of 25 and 26 December (#3128, part E).
Recorded by the Builder run for #3151 (RUN-1, MP-1, MP-2, MP-11, ARC-2). Replaces points 2 and 4 of decision record 0019.

## The owner's words

25 Dec, over the escape screen of a co-op level: "there's no synchronization when we see escape.
Everybody can continue and not everybody is staying on the same screen."

26 Dec: "Im missing choises democracy so all need to approve with 10 seconds time out... For
escape screen and shaft chose also, allow to vote and if equal votes choose random".

## Decision

1. **The shaft is voted for.** Every pilot in the game has one vote and may change it until the
   choice is made. The choice is made when every pilot in the game has voted, or 10 seconds after
   the first vote.
2. **Most votes win; equal votes are drawn by lot**, from the run seed and the level's index. So
   the same votes in the same place always give the same shaft (ARC-2), and nobody's vote counts
   for more than another's.
3. **The host counts and decides** (MP-2). Its own pilot votes like any other. It tells every
   joiner the votes so far and the seconds left, and at the end the shaft and whether it was drawn.
4. **The escape screen** (built by #3152): the team goes on when every pilot has pressed, or 10
   seconds after the first press, all in the same moment. It uses the same rule for the time.
5. **The seconds are data:** `wait_msec` in `data/coop/team_wait.json`.

## The Planner's readings, the owner's to overrule

- The 10 seconds start with the first vote, or the first press, so nobody is rushed while reading.
- A pilot who has not voted by then is left out of the count. One who has not pressed by then goes
  on with the others.

## The Builder's readings, the owner's to overrule

- A pilot who drops or goes home is not waited for and their vote no longer counts. If they come
  back while the vote runs they vote again. If the only one who had voted leaves, the time starts
  anew with the next vote.
- A vote sent while the host's own pilot still reads the escape screen waits, and is counted, and
  the 10 seconds started, when the host's choice opens. Otherwise the host could find the choice
  over on arrival. Once #3152 is in, everyone reaches the choice together.
- On the escape screen (#3152) a pilot who drops is not waited for either. One who comes back while
  the team still waits is waited for again; one who comes back once it has gone presses for
  themselves, as they have yet to read their screen.
- The host goes on 0.2 seconds after telling the others, so that the word reaches them before the
  last level's end closes its game. A pilot alone in the game goes on at once.
- If the host says nothing for 8 seconds, a joiner who has pressed goes on after the 10 seconds, as
  they could before.

## Why

The first pick heard won before, so the quickest hand chose for everyone. A vote gives each pilot
the same say, the time limit keeps one pilot who is away from holding up the rest, and the lot
settles the most common case of two pilots who disagree.

## Not decided here

How the panel shows the votes and the time is #3155. Until then a pilot's own vote reads "Waiting
for the team", and the shaft taken names the pilot who voted for it first.
