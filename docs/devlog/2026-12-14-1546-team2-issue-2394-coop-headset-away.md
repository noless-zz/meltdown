# 2026-12-14 Team-2 (Duet Team B): headset off in a co-op game (#2394)

#2308 shipped `HeadsetAway` and `AwayOverlay`, but nothing used them, so taking the headset off in co-op paused the session. On the host that stopped the shared game for everyone.

- `CoopAwayWiring` (main scene) takes the focus events first. In a hosted or joined game it marks `HostedCoop.away`, the session does not pause, and the safe overlay shows under the camera. Solo still pauses.
- `HostedCoop` puts every own client's input behind a `HeadsetAway`, so an away ship gets neutral input and the network and sim see an ordinary input (MP-2, ARC-3).
- The head message's spare flag bit carries "away" (`NetSessionMessages.HEAD_AWAY`). The layout is unchanged, so the protocol stays 13; an older build just shows no mark. The others mark that pilot "Headset off" (`PilotMark.AWAY`); "Reconnecting" wins when the pilot has also dropped.
- The own head message was never sent from a real headset (only bots and tests set `heads.source`), so neither heads (#2305) nor the dropped mark (#2393) could reach the others. The wiring now sends where the camera looks, in the ship's frame. The held map (#2306) is still not sent from a headset.
- Tests: `test_coop_away.gd` (flag round trip, relay, marks, a joiner away over 127.0.0.1 while the game goes on with hashes agreeing, the scene's focus events co-op and solo). New m5 step `coop_away` hosts four players with ship 1 away and this headset away from tick 400, screenshots at 300 (mark) and 500 (overlay).
- Headset check: the overlay is calm and readable, and the others can tell who is away.
