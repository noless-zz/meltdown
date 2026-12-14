# 2026-12-14 09:10, team-2, issue #2396: co-op shots look and sound as in solo

Duet track (decision record 0016), Team B. From the owner's first co-op headset run: hosting a co-op game alone, his own shots filled the view with flashes and the shot and hit sounds differed from solo. Put ahead of #2392 (escape pods), which is paused on its branch.

## Cause
A co-op client sees its own ship in a predicted sim. On every tick the host moves the agreed sim on, and the prediction is made a fresh deep copy of it with the own inputs replayed on top (`ClientPrediction.on_agreed`). Every projectile in it is then a new object each tick. The session keyed each bolt's view copy by that object, so the view and the sound took every bolt for a new shot and every older one for a bolt that had just hit something: a muzzle flash, a shot sound, an impact flash, sparks, a scorch and an impact sound per bolt per tick.

## What changed
- `net/projectile_match.gd` (new): finds the copy a replayed bolt continues: same owner and slot, up to three ticks older, and within 0.5 m of where its own flight would have taken it.
- `net/session_snapshots.gd`: `projectiles` takes `rematch`; with it, a new object that continues a removed one keeps that bolt's copy.
- `net/local_session_frames.gd`, `net/local_session.gd`: `rolls_back` turns rematching on for a session flying a hosted co-op game. Solo sessions keep matching by object only, so solo play is unchanged.

## Tests
- `test_coop_bolt_copies.gd`: a replayed bolt keeps its copy and a second shot from the same slot does not take it; and over real sockets, a co-op client firing every tick sees one copy per shot the host recorded (by object alone it made hundreds).

## Headset check
In co-op, your own shots look and sound the same as in solo.
