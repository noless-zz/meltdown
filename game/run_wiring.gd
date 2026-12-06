class_name RunWiring
extends RefCounted

## Flies a run in the game (#989, RUN-1, RUN-3, RUN-7, CRF-2): owns the
## `RunState` built from `data/run/run.json` for `--run=<n>` and says which
## level the main scene flies next, as the source `seed:<level seed>` that
## `LevelStart.source` flies, plus `:robots=<scale>` when its shaft scales the
## robots (#1011).
##
## On an end screen's restart press `after_level` reads the ended session: an
## escape banks the level (`RunEscapeBank`, #1136) and flies the next, or wins
## the run after the last; a lost ship drops the level's unbanked components,
## earlier escapes stay banked (RUN-7); a win or loss starts a new run with a
## new seed. Neither (the dev menu's Restart) flies the same level again.
##
## Between levels the pilot picks a shaft (#990, CRF-7) from the `ShaftOffer` in
## `data/run/shafts.json`: `escape_for_choice` advances and banks at once and
## hands back the offer, the panel's confirm calls `choose`, and the restart
## after it flies the chosen level. A restart with no choice made takes the
## first offered shaft. A rejected shaft file, or `with_shafts` false, runs
## without a choice.
##
## The end-of-level bookkeeping (banking, settling a choice, a won or lost
## run and the next seed) lives in `RunOutcome` (#1284).
##
## It sits beside `main.gd` because it reads the `net/` session's outcome and
## `collected` counts; it only hands back a level source for `main.gd` (MP-2).

const RUN_FILE: String = "res://data/run/run.json"
const SHAFTS_FILE: String = "res://data/run/shafts.json"
const LOG_PREFIX: String = "Meltdown: run"

## The run being flown; null once `stop` has left the run.
var state: RunState = null
## Where escapes bank; held for the whole launch.
var profile: Profile = null
## Saves `profile` after each bank; null keeps the profile in memory only (tests).
var store: ProfileStore = null
## Picks a new run's seed (`LevelSwitch.random_seed` when not set); tests inject one.
var pick_seed: Callable = Callable()
## The run data file's text; tests may hand in their own.
var run_text: String = ""
## The run that ended last, won or lost, kept so its banked counts can be read.
var ended: RunState = null
## Why the last start, advance or bank went wrong; empty when all went well.
var error: String = ""
## The shafts offered between levels; null for a run without a choice.
var shafts: ShaftOffer = null
## True from `escape_for_choice` until the restart it leads to: the level
## flown was escaped and the run has already moved on.
var escape_taken: bool = false
## Whether the run's levels drop components and let miners be rescued
## (`RunLevelRules`, #1028). The game keeps it on; an acceptance run step
## turns it off unless it checks them, so its pinned hashes stand.
var level_rules: bool = true
## The roles rescued miners are given (#1032); one with `error` set adds no crew.
var roles: CrewRoles = null
## Why the last escape added no crew although miners were rescued; empty otherwise.
var crew_error: String = ""
## The fitted ship each of the run's levels flies, from `profile` and `roles` (#1057).
var ship: RunShip = RunShip.new()
## Records the run's events in the profile's statistics (#1092).
var stats: RunStatsRecorder = RunStatsRecorder.new()
## Where a suspended run is saved (#1107); null offers no suspend row.
var saves: RunSaveStore = null
## True from `suspend` until the hub opens on the suspended run.
var suspended: bool = false


## A run for `run_seed`. `p_store` is read for the profile and written after
## each bank; without one the profile starts empty and stays in memory.
## `with_shafts` false runs without a shaft choice; `p_shafts_text` replaces
## the shaft file's text (tests).
func _init(run_seed: int, p_store: ProfileStore = null, p_pick_seed: Callable = Callable(),
		p_run_text: String = "", with_shafts: bool = true, p_shafts_text: String = "") -> void:
	store = p_store
	pick_seed = p_pick_seed
	run_text = p_run_text if p_run_text != "" else _read(RUN_FILE)
	if with_shafts:
		shafts = ShaftOffer.build(p_shafts_text if p_shafts_text != "" else _read(SHAFTS_FILE))
		if shafts.error != "":
			print("%s: %s rejected, flying without a shaft choice: %s" % [LOG_PREFIX, SHAFTS_FILE, shafts.error])
			shafts = null
	use_roles(_read(CrewRoles.ROLES_FILE))
	profile = store.load_profile() if store != null else Profile.new()
	if store != null and store.message != "":
		print("%s: %s" % [LOG_PREFIX, store.message])
	start(run_seed)


## Starts the run with seed `run_seed` from its first level, as long as the
## profile's finished runs make it (#1889, RUN-1), through the shaft `first`
## from `RunState.first_offer` (#1837): "" lets the run seed pick one, and a
## kind not offered is logged and the seeded pick flown. False, with `error`
## set and no run, when the run data file is rejected. `counted` false: #1920's restart.
func start(run_seed: int, first: String = "", counted: bool = true) -> bool:
	var plan: RunPlan = RunPlan.build(run_seed, run_text, profile.stats.runs_won if profile != null else 0)
	if plan.error != "":
		error = "%s rejected: %s" % [RUN_FILE, plan.error]
		print("%s: %s" % [LOG_PREFIX, error])
		state = null
		return false
	if plan.warning != "":
		print("%s: %s: %s" % [LOG_PREFIX, RUN_FILE, plan.warning])
	state = RunState.new(plan, shafts, null, first)
	if state.error != "":
		print("%s %d: %s" % [LOG_PREFIX, run_seed, state.error])
		state.error = ""
	error = ""
	escape_taken = false
	print("%s %d: %d levels, flying level 1 through %s (seed %d)" % [LOG_PREFIX, run_seed, plan.level_count(),
		state.first_shaft() if state.first_shaft() != "" else "no shaft", state.current_level_seed()])
	if counted:
		stats.run_started(profile, store)
	return true


## Reads the crew roles from `text`, the roles file's text (tests hand in
## their own). A rejected file logs one line; escapes then add no crew.
func use_roles(text: String) -> void:
	roles = RunEscapeBank.read_roles(text)


## How many miners `sim` has rescued so far; 0 when it flies without rescue.
static func rescued_in(sim: Sim) -> int:
	return sim.rescue.rescued if sim.rescue != null else 0


## Whether a run is being flown.
func active() -> bool:
	return state != null and not state.is_over()


## The tier weights the current level's drops roll with (#1000, CRF-7): the
## chosen shaft's `reward.tier_weights` (the first level's too since #1837), or
## empty for a run without shafts, or no run.
func level_reward() -> Array[float]:
	return state.current_reward() if active() else ([] as Array[float])


## The robot count scale the current level is built with (#1011, RUN-1, GEN-2):
## the chosen shaft's `risk.robot_count` (the first level's too since #1837),
## or 1.0 for a run without shafts, or no run.
func level_robot_scale() -> float:
	return float(state.current_risk()["robot_count"]) if active() else 1.0


## The alarm multiplier the current level's alarm rises by (#1342, RUN-6): the
## chosen shaft's `risk.alarm` (the first level's too since #1837), or 1.0
## for a run without shafts, or no run.
func level_alarm_scale() -> float:
	return float(state.current_risk()["alarm"]) if active() else 1.0


## The sim `run_seed` the current level's session is built with (#1697,
## CRF-1, ARC-2): the level's own drop stream (`RunPlan.drop_seed`), so the
## same spawn number rolls different drops on different levels. Without a run,
## `LevelStart.SINGLE_LEVEL_SEED`.
func level_drop_seed() -> int:
	return state.current_drop_seed() if active() else LevelStart.SINGLE_LEVEL_SEED


## The crew's salvage slots and seconds before meltdown for the run's levels
## (#1386, CRW-1, CRW-3): `profile`'s crew summed and capped by `roles`. A crew
## that cannot be read adds nothing; `RunShip` already notes why.
func crew_bonus() -> CrewBonus:
	return CrewBenefits.bonus(CrewBenefits.totals(profile, roles))


## The level source of the run's current level, or "" without a run:
## `seed:<n>`, with `:depth=<d>` below the first level (#1540) and
## `:robots=<scale>` when its shaft scales the robots (#1011).
func level_source() -> String:
	return LevelSwitch.seed_source(state.current_level_seed(), level_robot_scale(),
		state.current_depth()) if active() else ""


## True when the level flown now is the run's last: escaping it wins the run.
func on_last_level() -> bool:
	return active() and state.level_index == state.plan.level_count() - 1


## True when escaping the level flown now leads to a shaft choice: the run
## has shafts and this is not its last level (#990).
func choice_due_after_escape() -> bool:
	return active() and shafts != null and not escape_taken and not on_last_level()


## The escape screen's press after a level that leads to a choice: moves the
## run on, banks `collected` and adds the `rescued` miners to the crew now, and
## returns the shafts offered, in `RunState.offer()` order. Empty, changing
## nothing, when no choice is due.
func escape_for_choice(collected: Dictionary, rescued: int = 0) -> Array[String]:
	if not choice_due_after_escape():
		return []
	RunOutcome.bank(self, collected, rescued)
	escape_taken = true
	return state.offer()


## Takes shaft `kind` into the next level; false when it is not on offer.
func choose(kind: String) -> bool:
	if not active() or not state.choose(kind):
		return false
	print("%s %d: shaft %s chosen into level %d (seed %d)" % [LOG_PREFIX, state.plan.run_seed, kind,
		state.current_depth(), state.current_level_seed()])
	return true


## True when a session with `outcome` and ship `hull` has ended its level:
## escaped, or the ship is lost.
static func ends_level(outcome: int, hull: float) -> bool:
	return outcome == ExitRule.Outcome.ESCAPED or hull <= 0.0


## Called on the restart press with the ended session's outcome, ship hull,
## `collected` counts and `rescued` miners. Moves the run on as the class
## comment says and returns the level source to fly next.
func after_level(outcome: int, hull: float, collected: Dictionary, rescued: int = 0) -> String:
	if not active():
		return ""
	if outcome == ExitRule.Outcome.ESCAPED and escape_taken:
		escape_taken = false
		RunOutcome.settle_choice(self)
	elif outcome == ExitRule.Outcome.ESCAPED:
		RunOutcome.bank(self, collected, rescued)
		RunOutcome.settle_choice(self)
		if state.won:
			RunOutcome.win(self)
		else:
			print("%s %d: level %d escaped, flying level %d (seed %d)" % [LOG_PREFIX, state.plan.run_seed,
				state.level_index, state.current_depth(), state.current_level_seed()])
	elif hull <= 0.0:
		RunOutcome.lose(self, "lost")
	return level_source()


## The menu's "Return to base" (#1246, RUN-7, CRF-2): ends the run as a
## destroyed ship does (`RunOutcome.lose`), and deletes a suspended-run save
## so it cannot come back. False, changing nothing, without a run in flight.
func abandon() -> bool:
	if not active():
		return false
	escape_taken = false
	RunOutcome.lose(self, "abandoned")
	if saves != null and saves.has_save() and not saves.discard():
		print("%s: %s" % [LOG_PREFIX, saves.message])
	return true


## The source after a session ended with `session`: the run's next level when
## it ended its level, otherwise the current one again.
func after_session(session: LocalSession) -> String:
	return after_level(session.sim.outcome(), session.current_ship().hull, session.sim.collected.duplicate(),
		rescued_in(session.sim))


## The shaft panel's suspend row (#1107, RUN-8): saves the run at its choice
## through `RunSuspend` and leaves it, so the hub opens. False, changing
## nothing, when the save is refused.
func suspend() -> bool:
	if not RunSuspend.save(self):
		return false
	suspended = true
	escape_taken = false
	state = null
	return true


## Flies `saved`, a run `saves` handed out, from the level it was suspended
## before (#1107); its choice still due takes the first offered shaft. False,
## with `error` set, when the save does not fit the run file or shafts.
func resume(saved: RunSave) -> bool:
	var resumed: RunState = RunSuspend.rebuild(self, saved)
	if resumed == null:
		return false
	state = resumed
	error = ""
	escape_taken = false
	suspended = false
	RunOutcome.settle_choice(self)
	print("%s %d resumed on level %d (seed %d)" % [LOG_PREFIX, state.plan.run_seed, state.current_depth(),
		state.current_level_seed()])
	return true


## Starts a new run with a newly picked seed: the hub's launch after a suspend.
func start_new() -> bool:
	return start(RunOutcome.new_seed(self))


## Leaves the run: the dev menu chose another level.
func stop() -> void:
	if state != null:
		print("%s %d left on level %d" % [LOG_PREFIX, state.plan.run_seed, state.current_depth()])
	state = null


static func _read(path: String) -> String:
	return FileAccess.get_file_as_string(path) if FileAccess.file_exists(path) else ""
