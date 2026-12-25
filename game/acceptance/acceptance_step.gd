class_name AcceptanceStep
extends AcceptanceStepChecks

## One step of an acceptance suite (DEV-6): optionally fly a replay under a
## comfort preset, then run the named checks. Built and validated by
## `AcceptanceSuite`; this class only holds the parsed values.
##
## The check names live in the base `AcceptanceStepChecks` (#2115).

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
## The rock soften test is on for this step only (#2274, `AcceptanceRockSoften`).
var rock_soften: bool = false
## The skin pack the step flies with, or "" for the one in use (#2788, `AcceptanceStepSkin`).
var skin: String = ""
## Seconds the step may run before it fails as timed out, or `AcceptanceTimeLimit.UNSET` for the
## suite's default (#1444).
var time_limit_seconds: float = AcceptanceTimeLimit.UNSET
## The headset hosts the replay's ships as a co-op game with bots (#2311, `AcceptanceCoopHost`).
var coop_host: bool = false
## Its link's `{"latency_msec", "loss"}`, or empty for a clean one (`AcceptanceCoopHost.KEY_LINK`).
var coop_link: Dictionary = {}
## The scene joins a co-op game of the replay's ships and flies ship 1 (#3024, `AcceptanceCoopJoiner`).
var coop_join: bool = false


func has_check(check: String) -> bool:
	return checks.has(check)
