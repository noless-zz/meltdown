class_name AcceptanceStepChecks
extends RefCounted

## The check names an `AcceptanceStep` may list (#2115), with the lists that
## group them. A base class of its own because each new acceptance check adds
## a constant here, which kept pushing `AcceptanceStep` towards the 300-line
## limit in `CLAUDE.md`; every name is still reached through `AcceptanceStep`.

## Every check a step may name. A suite naming any other check is rejected, so
## a typo cannot turn a check into one that silently never runs.
const CHECK_XR_SESSION: String = "xr_session"
const CHECK_FINAL_HASH: String = "final_hash"
const CHECK_NO_SCRIPT_ERRORS: String = "no_script_errors"
## No live robot is left when the replay ends (gate G2, #334).
const CHECK_ROBOTS_CLEARED: String = "robots_cleared"
## The ship's hull is above zero when the replay ends (#334).
const CHECK_SHIP_ALIVE: String = "ship_alive"
## The run's outcome (`ExitRule.Outcome`) is `expected_outcome` when the
## replay ends (#376): a hash alone would pin a run that crashed or ran out
## of time just as firmly as one that escaped.
const CHECK_OUTCOME: String = "outcome"
## At least one meltdown debris entry is solid, or was held back by
## `DebrisRouteGuard`, when the replay ends (RUN-4, #460): an escape that
## outran every rock says nothing about flying out through falling debris.
const CHECK_DEBRIS_FALLEN: String = "debris_fallen"
## The level the replay flew in, as its session recorded it before the first
## tick (walls, start, reactor, debris, robots, tuning and weapons), hashes to
## `expected_level_hash` (#460). A seed step's level is rebuilt from the data
## files every run; a changed value that the flight happens not to feel (a
## rock's radius it never touched) still changes the level.
const CHECK_LEVEL_HASH: String = "level_hash"
## At least one box entry (a blast door) is solid when the replay ends (RUN-4,
## #516): a held-back door never fell, so unlike `debris_fallen` it does not
## count. Shows the escape still works with a door down.
const CHECK_DOOR_FALLEN: String = "door_fallen"
## No robot fired without a clear line to the ship through open space, and no
## robot shot crossed a wall, on any tick of the replay (#615, CMB-2, CMB-3):
## a pilot is never hit from where he cannot see the robot.
const CHECK_NO_HIDDEN_HITS: String = "no_hidden_hits"
## The ship's hold names a part when the replay ends (#600, SLV-1): flying
## through a destroyed robot's drop took it.
const CHECK_PART_HELD: String = "part_held"
## Both primary slots are filled when the replay ends and shots from each are
## in flight: the right trigger fires both (#1261, CMB-1).
const CHECK_BOTH_PRIMARIES_FIRED: String = "both_primaries_fired"
## Every slot popup choice in the replay replaced or dumped as recorded, at
## least one of each (#1262, decision record 0011, SLV-1).
const CHECK_SLOT_CHOICE_APPLIED: String = "slot_choice_applied"
## The display runs at no less than the active comfort preset's refresh rate
## (#598, CMF-1, PRF-1); skipped without an OpenXR runtime.
const CHECK_REFRESH_RATE: String = "refresh_rate"
## Ship 0 is destroyed during the replay, and from then on it fires nothing and
## stays where it stopped while the replay keeps sending thrust and fire (#601,
## RUN-7; `AcceptanceWreckCheck`).
const CHECK_SHIP_DESTROYED_INERT: String = "ship_destroyed_inert"
## Frame times while the step runs hold the refresh rate in use, at least
## 90 Hz (#643, PRF-1; `AcceptanceFrameBudgetCheck`); skipped off the headset.
const CHECK_FRAME_BUDGET: String = "frame_budget"
## Ship 0 hits a wall during the replay, the hits cost it hull or shield, and
## it is still moving on each contact tick and the two after it (#686, FLT-3:
## a bounce, not a stop; `AcceptanceWallCheck`).
const CHECK_WALL_BOUNCED: String = "wall_bounced"
## The view's rotation, sampled each rendered frame while the replay flies,
## keeps to the active comfort preset's limits (#687, CMF-3;
## `AcceptanceComfortCheck`). Needs a replay to sample.
const CHECK_COMFORT_MOTION: String = "comfort_motion"
## Both hands hold a tracked controller and every control the flight layout
## uses is bound in the runtime's interaction profile (#717, PLT-5;
## `AcceptanceControllersCheck`); skipped without an OpenXR runtime.
const CHECK_CONTROLLERS_BOUND: String = "controllers_bound"
## The escape's end screen shows, not the destroyed one, when the replay ends
## (#751, RUN-7; `AcceptanceEscapeScreenCheck`). Needs a replay that escapes.
const CHECK_ESCAPE_SCREEN: String = "escape_screen"
## The eye image, sampled every couple of seconds while the step runs, never
## collapses to one flat colour (#737, DEV-6, GFX-1; `AcceptanceViewFlatCheck`);
## skipped off the headset.
const CHECK_VIEW_NOT_FLAT: String = "view_not_flat"
## Ship 0's boosted top speed clearly beats normal flight, never passes
## `afterburner_max_speed`, and falls back under `max_speed` within 3 s of
## release, against the ship file's tuning (#775, FLT-2; `AcceptanceBoostCheck`).
const CHECK_AFTERBURNER: String = "afterburner"
## The first-launch flight test, answered from `flight_test_answers`, ends on
## `expected_preset` with the ship held while each answer was due (#762, CMF-4;
## `AcceptanceFlightTestCheck`). Flies no replay.
const CHECK_FLIGHT_TEST_RESULT: String = "flight_test_result"
## Ship 0 ends at the level's start pose within 1 mm and 0.1 degree, at rest,
## not turning and alive (#776, FLT-1, CMF-8; `AcceptanceResetCheck`). Needs a
## replay that sends `reset_to_start`.
const CHECK_AT_START: String = "at_start"
## No simulation tick, state hash change or camera movement while the step's
## solo pause holds, and the replay resumes on the next tick with no input
## skipped (#804, PLT-7, CMF-8; `AcceptancePauseCheck`). Needs `pause_at_tick`.
const CHECK_HELD_WHILE_PAUSED: String = "held_while_paused"
## The view's hit shake and spin, sampled each rendered frame while the replay
## flies, match the active preset's `hit_shake` and `hit_spin` (#849, CMF-1;
## `AcceptanceHitMotionCheck`). Needs a replay to sample.
const CHECK_HIT_VIEW_MOTION: String = "hit_view_motion"
## The held map draws no route before the reactor dies, then the escape route to
## the exit on every tick of the meltdown, with a cross wherever a fallen door
## blocks an explored opening (#884, MAP-2; `AcceptanceMapRouteCheck`). Needs a
## replay to sample.
const CHECK_MAP_ROUTE: String = "map_route"
## On at least one tick of the replay the ship's centre was inside a burning
## entry and its shield or hull went down on that tick (#517, RUN-4, CMB-2;
## `FireBurnCheck`): fire still burns the ship it touches.
const CHECK_FIRE_BURNED: String = "fire_burned"
## The cockpit's meltdown cue shows nothing before the reactor dies, then its
## countdown when due, counting down with the meltdown, and its arrow along the
## known route, and is gone after the escape (#885, RUN-5, MAP-2;
## `AcceptanceEscapeCueCheck`). Needs a replay to sample.
const CHECK_ESCAPE_CUE: String = "escape_cue"
## The held map shows the exit marker on every tick and, from the tick the
## reactor dies, the reactor marker (#913, MAP-1, MAP-2;
## `AcceptanceMapMarkersCheck`). Needs a replay to sample.
const CHECK_MAP_MARKERS: String = "map_markers"
## The vignette the view shows each rendered frame follows the active preset's
## `vignette_trigger` and never exceeds its `vignette_strength`; preset 4 shows
## none (#850, CMF-1, CMF-2; `AcceptanceVignetteCheck`). Needs a replay to sample.
const CHECK_VIGNETTE: String = "vignette"
## The run step's next level is `RunPlan`'s level 2 with the pinned level hash
## once the escape's restart press is made (#989, RUN-1; `AcceptanceRunStep`).
## Must be the step's last check.
const CHECK_RUN_ADVANCES: String = "run_advances"
## The run step's escape screen press opens the shaft panel, scripted input
## picks its second shaft, and the next level is `RunPlan.level_seed_through`
## that shaft with the pinned level hash (#990, RUN-1;
## `AcceptanceShaftChoiceCheck`). Must be the step's last check.
const CHECK_SHAFT_CHOICE: String = "shaft_choice"
## The run step's level flies with component drops on, and the escape's restart
## press banks exactly `expected_banked` (#1028, CRF-1, CRF-2;
## `AcceptanceComponentsBankCheck`). Must be the step's last check.
const CHECK_COMPONENTS_BANK: String = "components_bank"
## The sim's `collected` counts when the step's last replay ends are exactly
## `expected_collected` (#1065, CRF-7; `AcceptanceCollectedCheck`). With
## `next_replay` that is the chosen shaft's level (`AcceptanceShaftStep`).
const CHECK_COLLECTED: String = "collected"
## The run step's level flies with miner rescue on, and the escape's restart
## press leaves the run's profile with `expected_crew` crew (#1084, CRW-1,
## SLV-3; `AcceptanceCrewJoinsCheck`). Must be the step's last check.
const CHECK_CREW_JOINS: String = "crew_joins"
## The hub opens on the run, scripted input builds and mounts a weapon from the
## step's scratch profile and launches, and the run flies it (#1093, CRF-4;
## `AcceptanceCraftAndFitCheck`). Must be the step's last check.
const CHECK_CRAFT_AND_FIT: String = "craft_and_fit"
## The run step's escape is suspended at the shaft panel into a scratch store,
## a second save is killed before its rename, and a fresh store resumes level
## 2 with the pinned level hash (#1107, RUN-8; `AcceptanceSuspendResumeCheck`).
## Must be the step's last check.
const CHECK_SUSPEND_RESUME: String = "suspend_resume"
## On the step's preset with the menu's Auto-level option on, a scripted roll
## to 60 degrees and release comes back to level; with it off the bank stays
## (#1247, CMF-1, CMF-5; `AcceptanceAutoLevelCheck`). Flies no replay.
const CHECK_AUTO_LEVEL_OPTION: String = "auto_level_option"
## The run step's escape banks, then on level 2 the menu's Return to base call
## abandons the run: `expected_banked` stays, the loss is counted, the hub opens
## (#1246, RUN-7; `AcceptanceAbandonRunCheck`). Must be the step's last check.
const CHECK_ABANDON_RUN: String = "abandon_run"
const KNOWN_CHECKS: Array[String] = [CHECK_XR_SESSION, CHECK_FINAL_HASH, CHECK_NO_SCRIPT_ERRORS,
	CHECK_ROBOTS_CLEARED, CHECK_SHIP_ALIVE, CHECK_OUTCOME, CHECK_DEBRIS_FALLEN, CHECK_LEVEL_HASH,
	CHECK_DOOR_FALLEN, CHECK_NO_HIDDEN_HITS, CHECK_REFRESH_RATE, CHECK_SHIP_DESTROYED_INERT, CHECK_PART_HELD,
	CHECK_FRAME_BUDGET, CHECK_WALL_BOUNCED, CHECK_COMFORT_MOTION, CHECK_CONTROLLERS_BOUND, CHECK_ESCAPE_SCREEN,
	CHECK_VIEW_NOT_FLAT, CHECK_AFTERBURNER, CHECK_FLIGHT_TEST_RESULT, CHECK_AT_START,
	CHECK_HELD_WHILE_PAUSED, CHECK_HIT_VIEW_MOTION, CHECK_MAP_ROUTE, CHECK_FIRE_BURNED, CHECK_ESCAPE_CUE,
	CHECK_MAP_MARKERS, CHECK_VIGNETTE, CHECK_RUN_ADVANCES, CHECK_SHAFT_CHOICE, CHECK_COMPONENTS_BANK,
	CHECK_COLLECTED, CHECK_CREW_JOINS, CHECK_CRAFT_AND_FIT, CHECK_SUSPEND_RESUME,
	CHECK_AUTO_LEVEL_OPTION, CHECK_ABANDON_RUN, CHECK_BOTH_PRIMARIES_FIRED, CHECK_SLOT_CHOICE_APPLIED]
## Checks that read the state the replay ended in, so a step listing one must
## fly a replay.
const REPLAY_CHECKS: Array[String] = [CHECK_FINAL_HASH, CHECK_ROBOTS_CLEARED, CHECK_SHIP_ALIVE,
	CHECK_OUTCOME, CHECK_DEBRIS_FALLEN, CHECK_LEVEL_HASH, CHECK_DOOR_FALLEN, CHECK_NO_HIDDEN_HITS,
	CHECK_SHIP_DESTROYED_INERT, CHECK_PART_HELD, CHECK_WALL_BOUNCED, CHECK_AFTERBURNER, CHECK_AT_START,
	CHECK_FIRE_BURNED, CHECK_BOTH_PRIMARIES_FIRED, CHECK_SLOT_CHOICE_APPLIED]
