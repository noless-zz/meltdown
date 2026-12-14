# 2026-12-14 07:43, team-2, issue #2297 part 4: flying the co-op level from the base

Duet track (decision record 0016), Team A. Stacked on part 3 (#2382).

## What changed
- `coop_flight.gd` (new, `CoopFlight`): a co-op level the station launched. The host's flight opens its game on the network, then launches the lobby with the game's port; a joiner's flight joins the game at the host's address and that port. Both build the level from the launch's seed and fly through `LocalSession.fly_hosted`, and lobby mutes go to the voice inbox by ship (a lobby's order is its ship order).
- `net/hosted_coop.gd`: `open` hosts for remote players without waiting for them; `join` connects without blocking and takes the other ships once welcomed. The game holds the host's lobby and polls it, so the launch reaches each joiner only after the one before is in: `NetHostDoor` welcomes in connection order, so each joiner flies the ship of its place in the lobby with its own fitting. The lobby closes once everyone is in.
- `net/coop_lobby_host.gd`, `coop_lobby_messages.gd`, `coop_launch.gd`: the launch carries the game's port (lobby version 2) and goes out in lobby order from `poll`. A JOIN from another build now gets a REFUSED with the version error and is let go at once (the reviewer's note on #2382), so that joiner no longer waits on "Joining" for a timeout.
- `coop_station.gd`: the host's Launch, and a joiner's launch from the host, leave a flight; `take_flight` hands it on and returns the station to its first screen. The "comes in the next build" label is gone.
- `hub_wiring_base.gd`, `hub_wiring.gd`, `level_start.gd`: the hub takes the flight, draws the host's seeds from the run it opened on (a fresh pair without one) and plays the launch fade. `launch` then closes the hub without touching the run, and the next `fresh_session` builds the co-op level and flies it as the game. Any later level leaves the game, and the end of a co-op level opens the base again with the run as it was. If the game cannot be opened or joined, the level is flown alone and the reason logged.
- `net/local_session_frames.gd`, `local_session.gd`: the session's own-ship snapshots follow `own_ship`, the welcomed ship, so a joiner's view flies ship 1, 2 or 3 instead of the host's.

## Tests
- `test_coop_launch_network.gd`: a lobby of three launches, each joiner is welcomed to its lobby place's ship with its own fitting, and the lobby closes.
- `test_coop_flight_network.gd`: two stations host, join, mute, ready and launch; both flights fly one game, the joiner on ship 1 with its fitting and the host muted. A lone host's flight through `LevelStart` flies the game and the next level leaves it.
- `test_coop_lobby_network.gd`: a JOIN from another build is refused with the version error and disconnected.
- `test_hub_coop_station.gd`: the co-op launch leaves a flight and still never fires the solo launch.

## Not in this part
Joining by room code through the room-code server, banking each pilot's share at the end of a co-op level, and the host-loss screen in the scene (`CoopHostLoss`) come next. The two-headset check on the G5 gate is the real test of this part.
