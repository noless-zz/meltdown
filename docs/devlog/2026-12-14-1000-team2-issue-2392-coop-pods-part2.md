# 2026-12-14 10:00, Team B (Duet team-2): #2392 part 2, pods drawn, heard and in m5

Builds on PR #2399 (part 1: pods and the repair point in every co-op header).

## What changed
- `view/coop_pod_view.gd` (`CoopPodView`) draws each pod as a blinking blue capsule, a line
  from the towing ship to its pod, and the repair point as a ring the size of `repair_reach`
  that turns to face the player, with REPAIR above it. Read-only (MP-2). Prediction hands the
  view a new sim copy each tick, so pods are matched by owner index, not object, and eased
  toward their simulated place. Look in `view/coop_pod_look.json` (`CoopPodLook`, ARC-4).
  Blue, so a pod is neither a trapped miner (green) nor the reactor (orange, #1208).
- `combat_wiring.gd` adds and updates the view.
- Sounds: POD_EJECTED, POD_TOWED and SHIP_RESTORED leave `silent` in `data/audio/cues.json`
  and reuse existing sounds (launch.wav pitched up, part_slotted.wav pitched down,
  hub_crafted.wav); they sound where they happened (`SoundCueEvents.AT_VECTOR`).
- m5 acceptance step `coop_pods`: hosts `acceptance/replays/m5_pods.replay` with a bot in
  ship 1, which is lost on a wall; the player tows the pod home and ship 1 is restored.
  Check `acceptance/checks/coop_pods_check.gd`; screenshots at ticks 130 (pod ahead) and 340
  (REPAIR ring ahead). The replay was flown once from `test_coop_pods_tow.gd`'s header with a
  pilot that turns to face its target before thrusting.
- G5 checklist: new `escape_pod` step under Flying together; the #2300 and #2301 checks move
  from dropped to it; device_run_m5 looks for the coop_pods screenshots. Docs copy regenerated.

## Tests
- `test_coop_pod_view.gd` (5), `test_m5_coop_pods_step.gd` (3, including the step passing in
  the main scene). Local runs of test_coop, test_checklist, test_sound, test_m5, test_g5,
  test_replay, test_acceptance_*, test_main_scene, test_hosted, test_layer all pass.

## Next
- Headset check (G5 `escape_pod`): the pod and the ring are easy to find, towing feels clear.
