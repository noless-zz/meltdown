class_name AcceptanceStep
extends RefCounted

## One step of an acceptance suite (DEV-6): optionally fly a replay under a
## comfort preset, then run the named checks. Built and validated by
## `AcceptanceSuite`; this class only holds the parsed values.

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

## Comfort presets are numbered 1..4 (CMF-3); 0 means the step sets none.
const NO_PRESET: int = 0
const MIN_PRESET: int = 1
const MAX_PRESET: int = 4
const NO_HASH: int = -1
const NO_OUTCOME: int = -1
const NO_SEED: int = -1
const NO_PAUSE: int = -1
const NO_SHAFT: int = -1
const NO_CREW: int = -1

## Unique within its suite; names the step in the report.
var id: String = ""
## Path of a replay file in the format `Replay` reads, or "" for none.
var replay_path: String = ""
## Level name the main scene switches to before the replay flies, as
## `--level=<name>` would (#291), or "" to fly the test tunnel.
var level: String = ""
## Generated level the replay flies (#460, GEN-1, GEN-2), or NO_SEED. The
## level is built from this seed and the shipped data files by `SeedLevel`, as
## `--seed=<n>` builds it, so the replay holds only inputs and a change to the
## generator, robot or debris data shows up as a changed flight.
var level_seed: int = NO_SEED
## Run seed of a run step (#989, `AcceptanceRunStep`), or NO_SEED. A run
## step's `level_seed` is the run's first level.
var run_seed: int = NO_SEED
## Level hash the run's second level must have, for the run_advances or shaft_choice check.
var expected_next_level_hash: int = NO_HASH
## Component counts the run's profile must hold after the escape, for the
## components_bank and abandon_run checks.
var expected_banked: Dictionary[String, int] = {}
## A run step's shaft and second level (#1065, `AcceptanceShaftStep`): the
## index into the offer after level 1, or NO_SHAFT, and the replay flown on
## the chosen shaft's level, or "".
var shaft_index: int = NO_SHAFT
var next_replay_path: String = ""
## A run step's scratch profile and fitting files (#1057, `AcceptanceFittedStart`), or "".
var profile_path: String = ""
var fitting_path: String = ""
## Component counts the sim must have collected, for the collected check.
var expected_collected: Dictionary[String, int] = {}
## Crew the run's profile must hold after the escape, for the crew_joins check, or NO_CREW.
var expected_crew: int = NO_CREW
## Comfort preset to fly under, or NO_PRESET.
var preset: int = NO_PRESET
## Names from KNOWN_CHECKS, in the order the suite lists them.
var checks: Array[String] = []
## State hash the replay must end with, for the final_hash check, or NO_HASH.
var expected_hash: int = NO_HASH
## Level hash the step's level must have, for the level_hash check, or NO_HASH.
var expected_level_hash: int = NO_HASH
## `ExitRule.Outcome` the replay must end on, for the outcome check, or
## NO_OUTCOME. Written in a suite by name: "RUNNING", "ESCAPED" or "LOST".
var expected_outcome: int = NO_OUTCOME
## A check that cannot run on this device (no OpenXR runtime for xr_session)
## is skipped; a required step fails instead, so a headset run cannot pass
## without the check it was started for.
var required: bool = false
## For the frame_budget check (`AcceptanceFrameBudgetCheck`): seconds not
## measured after the step starts, seconds measured, the share of frames
## allowed over budget and the slack added to the frame time.
var settle_seconds: float = 0.0
var measure_seconds: float = 0.0
var max_over_budget_share: float = 0.0
var budget_slack_ms: float = 0.0
## The whole frame is judged by dropped frames alone (PRF-3, #1616): the
## over-budget share and p99 are reported, not judged. For the 25-minute soak.
var judge_by_dropped_frames: bool = false
## The replay starts again from its first tick each time it ends, until the
## frame_budget check's seconds have passed (#788, `AcceptanceLoopReplay`).
var loop_replay: bool = false
## For the view_not_flat check: seconds the eye image is sampled.
var view_seconds: float = 0.0
## Ticks into the replay at which the runner saves a screenshot, and whether
## it saves one at the replay's end (#718; `AcceptanceScreenshots`).
var screenshot_ticks: Array[int] = []
var screenshot_at_end: bool = false
## For the flight_test_result check: one answer per plan segment, in order,
## and the preset the test must end on.
var flight_test_answers: Array[String] = []
var expected_preset: int = NO_PRESET
## Comfort presets switched to while the replay flies (#777, CMF-4): at
## `preset_change_ticks[i]` the runner changes to `preset_change_presets[i]`
## (`AcceptancePresetChanges`). Ticks rise; both lists are empty for none.
var preset_change_ticks: Array[int] = []
var preset_change_presets: Array[int] = []
## The solo pause (#804, `AcceptancePauseCheck`): the tick the headset comes
## off before, or NO_PAUSE, and how long it stays off.
var pause_at_tick: int = NO_PAUSE
var pause_seconds: float = 0.0
## What pauses: the headset's focus, or the dev menu opened over it (#1245,
## `AcceptancePauseCheck.BY_MENU`).
var pause_by: String = "focus"
## A flight scripted as raw controller values (#818, PLT-5), flown through the
## scene's `ThumbstickMapping` in place of the replay's inputs, or "" for none;
## and whether the mapping is left-handed while it flies
## (`AcceptanceControlsScript`).
var controls_path: String = ""
var left_handed: bool = false
## A shipped custom comfort file to fly in the custom mode built from it
## (#836, CMF-1; `AcceptanceCustomComfort`), or "" for none. A step names this
## or `preset`, not both.
var custom_file: String = ""
## The pilot's 120 Hz option is on for this step only (#851, PRF-1;
## `AcceptanceRefresh120`); the refresh_rate check then wants 120 Hz.
var refresh_120: bool = false
## The map's place for the step (#1712, `AcceptanceMapPlace`), or "" for the scene's own.
var map_place: String = ""
## Seconds the step may run before it fails as timed out, or `AcceptanceTimeLimit.UNSET` for the
## suite's default (#1444).
var time_limit_seconds: float = AcceptanceTimeLimit.UNSET


func has_check(check: String) -> bool:
	return checks.has(check)
