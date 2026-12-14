# 2026-12-14 09:29, team-2, #2391: a co-op run goes on to the shaft choice

Duet track (decision record 0016). Team A. Requirements RUN-1, MP-1, MP-2.

## What changed

- A co-op launch now starts a team run (`CoopRun`, a `RunWiring` with an in-memory
  profile). The host's flight takes the run seed from its own run plan, or a random one; the
  joiner builds the same run from the launch's run seed and keeps it only when the first
  level's seed matches. Both peers therefore get the same shaft offer after each level.
- After an escape the escape screen and shaft panel use the co-op run while a co-op level
  is flown (`EscapeEndWiring.in_coop` / `coop_run`). Before this, a co-op escape used the
  solo run and could open the solo shaft panel.
- Only the host's pick counts (`CoopRun.choose`). A joiner's panel closes once the host has
  chosen (`RunWiring.chosen_elsewhere`).
- Moving on: the host opens a new game for the next level and keeps the old one ticking,
  with its own old ship flying neutral, so joiners keep hearing it. `CoopHandoff` sends
  each joiner, in ship order, a NEXT message (level index, chosen shaft, level seed, game
  port). The joiner applies the host's choice to its run, checks the seed and joins the new
  game; with the room server it keeps its relay seat and moves to a higher phase.
  Protocol 13.
- `CoopNextLevel` builds the next flight. `LevelStart.fresh_session` and `HubWiring.open_after`
  fly it in place of going home. When the run is won or lost, pilots go home as before.
- m5 acceptance step `coop_run`: a host and a bot joiner fly level 1 in-process, both
  escape, the scene's shaft panel opens on the host's run and must list the bot's offer
  (screenshot `coop_offer`), the bot's pick is refused, A takes the host's shaft, and both
  fly level 2 at the run's seed with the bot on ship 1.

## Known limits

- Co-op levels fly the level seed only, with no depth or shaft robot scaling, as co-op
  levels did before this change.
- The host's first co-op level is now the team run's first level, no longer the solo run's
  current level.

## Tests

`test_coop_run` 8/8 (offer, client pick ignored, panel closes, escape screen, NEXT message
round trip, and two over 127.0.0.1 including the two-level flight), `test_coop` 81/81,
`test_m5` 11/11, `test_m3_suite` 7/7, `test_acceptance_check` 12/12. Full suite in 7 shards:
only the timing tests that overrun when seven shards share the machine, and the audio tests
that read LFS pointer files, failed.
