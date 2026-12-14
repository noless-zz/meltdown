# Team-2, issue #2310 (voice chat, part 3: in the scene)

Branch `issue-2310-in-scene-voice`, stacked on Team A's `issue-2310-voice-net` (#2353, which sits on #2346 and #2340) with main merged in. Until those land, this PR also shows their changes.

## Done
- `game/voice_wiring.gd` (VoiceWiring): while the headset hosts a co-op game (`LocalSession.hosted`), the microphone (`VoiceCapture`) goes out with `NetClient.speak`, and every other player's frames go from `voice.inbox` to `VoiceSpeakers`, placed each frame where `OtherShipsView` draws that ship (AC4). `mute(ship, muted)` mutes one player for this listener and drops their voice node. Wired in `main.gd` beside `combat`; it reads session copies only (MP-2).
- `game/xr/voice_talk_hold.gd` (VoiceTalkHold): push-to-talk. Every face button, trigger and stick click already flies something, so talking is a squeeze of both grips: the grips roll in opposite directions, so both together fly nothing new (a test checks this). V talks in the flat build. The gripped scheme (#739) holds its stick and throttle with the grips, so there the microphone is open. `open_mic` is there for a setting later.
- `HostedCoop.tick` hands each tick's milliseconds to `NetHost.poll`, so the host's per-speaker voice budget refills while the headset hosts. `start` passes the time it waits too.
- `NetBot` opens the voice channel and only counts voice frames sent to it. Before, a hosted game's bots would read a frame as a bad packet.
- Tests: `test_hosted_voice.gd` talks 150 frames at a real talker's rate through `HostedCoop.tick` with three bots: all 150 passed on, none dropped, bots heard 450. With the milliseconds taken out, the host drops 140 of 150 and the test fails. `test_voice_talk_hold.gd` covers the hold, the flat key, the gripped scheme, open mic and where voices sit.

## Waiting
- Headset check: squeeze both grips to talk; voices are clear and come from the right ship.
- A mute control in the cockpit or hub: `VoiceWiring.mute` is ready for it.
- Joining as a client (not hosting) gets the same wiring once a joined game is a session in the scene (#2297).
