# 2026-12-14 08:00, team-2, issue #2297 part 5: the end of a co-op level flown from the base

Duet track (decision record 0016), Team A. Stacked on part 4 (#2385). Joining by room code went to Team B.

## What changed
- `server_main.gd`: `header_for` takes the run level's rules (drops, miner rescue, alarm) and writes them into the header, so every peer flies them. The dedicated server still calls it without, as before.
- `coop_flight.gd`: the co-op level is built with the shipped rule files and no crew bonus (each pilot's crew is their own, the sim is shared). `bank` banks an escape by any ship into a pilot's profile once: the components the crew carried out and the miners the escaped ships carry (COOP-4, COOP-5), from the agreed sim, never the prediction. Every pilot banks the same, and the crew comes from the shared run seed, so all gain the same crew. A lost level banks nothing. `host_lost` watches a joiner's host with `CoopHostWatch` once the game has started (MP-8).
- `hub_wiring.gd`: the co-op level's end banks, saves the profile and opens the base on the run as it was. A lost host takes the same way home, and the Co-op station's first screen says why until the pilot presses something there.
- `level_change.gd`: a lost host brings the pilot home on the frame it is noticed, ahead of the end screens.
- `coop_station.gd`, `coop_station_rows.gd`, `data/coop/station.json`: the "Host lost" line at the top of the first screen.

## Tests
- `test_coop_flight_banking.gd`: an escape banks the carried components once; a lost or undecided level banks nothing; the co-op header carries drops, rescue and the alarm but no crew bonus, and the server's own header is unchanged.
- `test_coop_flight_network.gd`: a joiner whose host quits sees it within the watch's time and banks nothing.
- `test_hub_coop_level_end.gd`: the level's end banks, saves to disk and opens the base on the run; a lost host opens the base with the reason on the station, which clears on the next press.

## Not in this part
Banking per player for a level some pilots left early (`CoopResults` from the host) is not needed while a co-op flight from the base is one level: everyone still in the game sees the same end. It comes back if co-op from the base grows into a run of several levels.
