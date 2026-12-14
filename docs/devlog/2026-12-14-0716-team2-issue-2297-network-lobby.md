# 2026-12-14 07:16, team-2, issue #2297 part 3: the co-op lobby on the network

Duet track (decision record 0016), Team A. Stacked on part 2 (#2381).

## What changed
- `net/coop_lobby_host.gd` (new): the host's lobby open on an ENet port on every interface and announced on this network with `LanBeacon`. JOIN adds a joiner (a taken name gets " 2", " 3"), READY marks them, a disconnect removes them, and after each change every joiner gets the players as they should see them. `launch` sends the launch to every joiner and stops the announcement. One connection more than the lobby's places, so a fifth joiner is told the lobby is full instead of waiting.
- `net/coop_lobby_guest.gd` (new): a joiner's end. Connects, sends JOIN, follows STATE, REFUSED and LAUNCH, sends READY, and says why it is out: refused, the host closed the game, or the game could not be reached.
- `coop_station.gd`: Host opens a `CoopLobbyHost`; a game from the network list is joined with a `CoopLobbyGuest`, and the station moves to the lobby once the host lets this player in, or shows why on the joining screen. The ready row goes through the host or the joiner. Every player is called "Pilot" for now (the profile has no name yet), so the host numbers repeats.
- Rows: this player's own row reads "(you)"; joining by code with no room-code server says so and stays on the pad.

## Tests
- `test_coop_lobby_network.gd`: let in with the same players on both ends and a numbered name; ready marks and the launch both ways; a joiner leaving and the host closing; a full lobby tells the fifth; the announcement carries the lobby port and player count; stray packets are ignored.
- `test_coop_station_network.gd`: one station lists, joins and sees another's lobby, ready reaches the host, the host leaving is shown; a code with no server says so.
- Hub station tests now announce to the discard port only, and stop their stations.

## Not in this part
Launch still answers that flying from the base comes next: the host's game on the network (the game port in the launch), each joiner flying its own ship with a `NetClient`, and lobby mutes carried to the voices. Joining by room code through the server comes with that.
