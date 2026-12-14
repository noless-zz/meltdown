# 2026-12-14 Team-2 (Duet Team B): rejoin a co-op game after a drop (#2393)

`NetClient.rejoin_as` (#2303) had no caller. Now a joiner whose co-op level ends early (its connection or the host went quiet) is offered Rejoin at the base's Co-op station for the five minutes the host keeps its ship.

- `CoopRejoin` holds the launch, the host's address, the ship, the welcome token and the run and level the player was on. `HubWiring` reads it before the game closes and hands it to the station, which puts Rejoin first with a countdown. Pressing it flies the same game on the same ship through `rejoin_as`, on the host path and the join path of `HostedCoop`.
- The host and the other players see a dropped pilot marked "Reconnecting" over its ship once its head stops coming (`NetHeads.silent`), and the mark goes when it is back.
- A room-code game is not offered Rejoin: the relay seat closed with the drop.
- Tests: `test_coop_rejoin.gd` (station offer and countdown, the flight back, who is offered, a real drop and rejoin with matching hashes, the dropped mark, a drop past level 1 coming back into the same run). New m5 step `coop_rejoin` drops a bot, shows Rejoin on the station (screenshot) and takes the bot back on ship 1.
- Headset check: Rejoin is easy to find after taking the headset off or losing Wi-Fi.
