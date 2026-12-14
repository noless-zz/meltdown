# 2026-12-14 09:20, team-2, issue #2392 part 1: escape pods and the repair point reach the co-op game

Duet track (decision record 0016), Team B. The pods (#2300) and the repair point (#2301) passed their unit tests but no game built a sim with them. This part puts them in every co-op game; part 2 draws them and adds the m5 acceptance step.

## What changed
- `core/replay_pods_line.gd` (new): the `pods` header line, format version 30: the pod rules and the repair point in whole millimetres. `ReplayRulesLine` writes and applies it, `ReplayHeader` reads it, and `Replay.run` installs the pods before the first tick. A replay without it is written as before, so no other replay's text or hash changes.
- `net/coop_pod_file.gd` (new): reads `data/coop/pod.json`, places the repair point at the level start (`RepairPoint`) and writes both into a replay. A rejected file logs one line and leaves pods off.
- `server_main.gd`: `header_for` adds them to every co-op header, so the host, each joiner (`CoopFlight.fly`) and the dedicated server all fly them.
- `xr/destroyed_sequence.gd`, `xr/destroyed_screen.gd`, `destroyed_wiring.gd`, `pod_wait.gd` (new): a lost co-op pilot whose pod a teammate can still tow sees "Your escape pod is waiting for a tow" in place of the restart prompt and cannot restart; once the tow brings the ship back, the view fades in with no restart. With no teammate left to tow, the restart comes back. Solo play is unchanged.

## Tests
- `test_coop_pods_header.gd`: a co-op sim built as the game builds it has the shipped pod rules and the repair point at the level start; a solo level has none; every peer builds the same header text; the line round-trips; bad lines are refused with the reason; a missing file leaves pods off.
- `test_coop_pods_tow.gd`: ship 1 is lost on the start room's wall, ship 0 tows the pod back to the start and ship 1 is restored, with one hash on host and client every tick, and again over real sockets.
- `test_pod_wait_screen.gd`: the wait holds the restart back and shows the wait line, the restore fades back in without a restart, solo is unchanged.
