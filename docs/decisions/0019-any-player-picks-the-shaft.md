# 0019 Any co-op player can pick the next shaft

Date: 2026-12-22. From the owner's playtest notes of 18 Dec, relayed from his chat channel,
and his go-ahead on issue #2700 on 22 Dec ("Start #2700"), which proposed this rule.
Recorded by a Duet (team-2) run for #2700 (RUN-1, MP-1, MP-2). Replaces choice 5 of
decision record 0016 ("The host chooses the shaft").

Points 2 and 4 are replaced by decision record 0024: the team votes (#3151).

## The owner's words

18 Dec, after a two-headset session: "co-op, cant have input on next level select".

## Decision

1. **Every player's shaft panel takes a pick.** The offer is the same on every headset, as
   before (every peer builds the same `RunState`).
2. **The host takes the first valid pick it hears**, its own included. A joiner's pick
   travels to the host as a shaft-pick message; the host checks it names a shaft on offer
   for the level it was made for, and takes it as if its own panel had chosen it. Later
   picks for the same choice are dropped.
3. **The host still tells everyone**, as before: its next game's next-level message names
   the shaft, and every joiner takes the choice from it. So the whole team flies one level,
   and the agreed simulation never forks (MP-2).
4. **A pick made before the host has pressed on from its escape screen waits** and is taken
   when the host's choice opens; the host's panel then closes as on its own confirm.
5. The protocol version goes up, since the message is new (MP-11).

## Why

The owner found the joiner had no say in where the run goes. Routing the pick through the
host keeps one authority for the choice, so no tie-breaking or voting is needed, and the
existing next-level message already carries the result to everyone.

## Not decided here

Showing on every panel who picked is left for the shaft panel's owner (`xr/shaft_panel*`
is lane-c's); the owner can ask for it.
