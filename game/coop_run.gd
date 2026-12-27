class_name CoopRun
extends RunWiring

## The run a co-op team flies together (#2391, RUN-1, MP-1, MP-2). Every peer
## builds it from the launch's run seed with a profile kept in memory, so the
## plan has the same levels on every headset, and as many as the launch names:
## the host's next solo run's (#2996, `levels_after`). After each escape every peer
## computes the same shaft offer. Any player picks (decision record 0019,
## #2700): the host's panel takes a shaft as a solo run's does; a client's pick
## is held in `requested` and sent to the host (`CoopNextLevel.follow`), which
## takes the first valid pick it hears (`take_pick`). Every client takes the
## choice from the next-level message (`take_host_choice`), which closes its
## panel (`chosen_elsewhere`); a joiner's pick taken on the host closes the
## host's panel the same way.
##
## What a pilot keeps from an escape is banked into their own profile by
## `CoopFlight.bank`; this run's own profile is thrown away with it. It sits
## beside `main.gd` with `RunWiring`.

var is_host: bool = false
## How many levels the run has, as launched; 0 for a first run's (#2996).
var levels: int = 0
## The shaft chosen into the current level since the last escape; "" before.
var chose: String = ""
## The host-only choice over `state`; null when the run file was rejected.
var shaft: CoopShaftChoice = null
## Client: the shaft this player picked, waiting for the host; "" for none.
var requested: String = ""
## Client: the pick last sent to the host, so it goes once.
var requested_sent: String = ""
## The ship whose pick was taken, 0 for the host's own; -1 before. A client
## reads it from the next-level message (#2921).
var chosen_by: int = -1
## The ship this pilot flies: 0 on the host, -1 on a client until its game says.
var own_ship: int = -1
## Whether this pilot's statistics count the run as started, and the last level
## whose end they count, -1 before (`CoopRunStats`, #2997).
var start_counted: bool = false
var ended_level: int = -1


func _init(run_seed: int, p_is_host: bool, p_levels: int = 0) -> void:
	levels = p_levels  # Before `super`, which starts the run.
	super(run_seed)
	is_host = p_is_host
	own_ship = 0 if is_host else -1
	if state != null:
		shaft = CoopShaftChoice.new(state, is_host)


## Plans the run with the launch's `levels`: this run's own profile is empty,
## so it cannot say how many runs the host has finished.
func start(run_seed: int, first: String = "", counted: bool = true) -> bool:
	return RunStart.start(self, run_seed, first, counted, levels)


## The levels of a host's co-op run after `finished_runs` finished runs of
## their own, as their next solo run would have (RUN-1); 0 when the run file is rejected.
static func levels_after(finished_runs: int) -> int:
	return RunPlan.build(0, _read(RUN_FILE), finished_runs).level_count()


## Why a joiner cannot fly a launched run of `p_levels` levels, or "": the run
## file never gives that many, so the host's build plans other runs. 0 is a
## launch of one level outside a run.
static func refusal(p_levels: int) -> String:
	var plan: RunPlan = RunPlan.build(0, _read(RUN_FILE))
	if p_levels == 0 or (plan.error == "" and p_levels >= plan.first_levels and p_levels <= plan.cap):
		return ""
	if plan.error != "":
		return "this headset cannot plan the host's run: %s" % plan.error
	return "the host's run has %d levels, this game allows %d to %d" % [p_levels, plan.first_levels, plan.cap]


## Whether a launch for `level_seed` flies this run's first level: a joiner
## follows the host's run only then, so a launch from a tool or test that
## names its own level stays one level, as before #2391.
func starts_at(level_seed: int) -> bool:
	return active() and state.level_index == 0 and state.current_level_seed() == level_seed


func escape_for_choice(collected: Dictionary, rescued: int = 0) -> Array[String]:
	_clear_choice()
	return super(collected, rescued)


## The host takes `kind` as a solo run would. A client's pick is held for the
## host and changes nothing here yet, so this returns false and the panel stays
## open until the host's choice arrives (MP-2).
func choose(kind: String) -> bool:
	if not is_host:
		if awaits_choice() and state.offer().has(kind):
			requested = kind
		return false
	if shaft == null or shaft.pick(kind).is_empty():
		return false
	chose = kind
	chosen_by = 0
	print("%s %d: co-op shaft %s chosen into level %d (seed %d)" % [LOG_PREFIX, state.plan.run_seed, kind,
		state.current_depth(), state.current_level_seed()])
	return true


## True once this client's escape has moved the run on and the choice it
## waits for can be taken.
func awaits_choice() -> bool:
	return active() and escape_taken and chose == "" and state.needs_choice()


## Client: takes the shaft `kind`, `picker`'s pick, into level `level_index` as
## the host did. Returns "" or why not, changing nothing then (`CoopShaftChoice.apply`).
func take_host_choice(level_index: int, kind: String, picker: int) -> String:
	if shaft == null:
		return "the co-op run has no shaft choice"
	var problem: String = shaft.apply(CoopLobbyMessages.encode_shaft(level_index, kind))
	if problem == "":
		chose = kind
		chosen_by = picker
		print("%s %d: the host took ship %d's shaft %s into level %d (seed %d)" % [LOG_PREFIX, state.plan.run_seed,
			picker, kind, state.current_depth(), state.current_level_seed()])
	return problem


## Not while the choice into the last level is still due: a pilot who left at the
## shaft choice and came back (#3110) sees the level before it end again, and that
## escape leads to the shafts, not to a won run.
func on_last_level() -> bool:
	return super() and not state.needs_choice()


## Host: takes a joiner's pick of `kind`, sent from `ship` for the choice after
## level `level_index`, if this choice is open, not yet made and offers it.
func take_pick(ship: int, level_index: int, kind: String) -> bool:
	if not is_host or shaft == null or not awaits_choice() or level_index != state.level_index:
		return false
	if shaft.pick(kind).is_empty():
		return false
	chose = kind
	chosen_by = ship
	print("%s %d: ship %d's shaft %s taken into level %d (seed %d)" % [LOG_PREFIX, state.plan.run_seed,
		ship, kind, state.current_depth(), state.current_level_seed()])
	return true


## The choice was made elsewhere, so this panel closes as on a confirm: on a
## client by the host, on the host by a joiner's pick.
func chosen_elsewhere() -> bool:
	return chose != "" and (not is_host or chosen_by > 0)


## Client: true while `kind` is this player's pick waiting for the host.
func holds(kind: String) -> bool:
	return not is_host and kind != "" and requested == kind


func _clear_choice() -> void:
	chose = ""
	chosen_by = -1
	requested = ""
	requested_sent = ""


## Starts this run's level that a co-op game now flies (#2413): the escape and
## the shaft of the level before are spent. A solo run clears them when the
## ended session moves it on (`after_session`), which a co-op level never
## calls, so without this the next level's escape offered no shafts and its
## end flew the same level again instead of going home or deeper.
func begin_level() -> void:
	escape_taken = false
	_clear_choice()
