class_name CoopRun
extends RunWiring

## The run a co-op team flies together (#2391, RUN-1, MP-1, MP-2). Every peer
## builds it from the launch's run seed with a profile kept in memory, so the
## plan has the same levels on every headset, and after each escape every peer
## computes the same shaft offer. Only the host chooses (`CoopShaftChoice`,
## decision record 0016 choice 5): the host's panel takes a shaft as a solo
## run's does, a client's panel is refused, and a client takes the host's
## choice from the next-level message instead (`take_host_choice`), which
## closes its panel (`chosen_elsewhere`).
##
## What a pilot keeps from an escape is banked into their own profile by
## `CoopFlight.bank`; this run's own profile is thrown away with it. It sits
## beside `main.gd` with `RunWiring`.

var is_host: bool = false
## The shaft chosen into the current level since the last escape; "" before.
var chose: String = ""
## The host-only choice over `state`; null when the run file was rejected.
var shaft: CoopShaftChoice = null


func _init(run_seed: int, p_is_host: bool) -> void:
	super(run_seed)
	is_host = p_is_host
	if state != null:
		shaft = CoopShaftChoice.new(state, is_host)


## Whether a launch for `level_seed` flies this run's first level: a joiner
## follows the host's run only then, so a launch from a tool or test that
## names its own level stays one level, as before #2391.
func starts_at(level_seed: int) -> bool:
	return active() and state.level_index == 0 and state.current_level_seed() == level_seed


func escape_for_choice(collected: Dictionary, rescued: int = 0) -> Array[String]:
	chose = ""
	return super(collected, rescued)


## The host takes `kind` as a solo run would; a client's own pick changes
## nothing, since the host chooses (MP-2).
func choose(kind: String) -> bool:
	if not is_host or shaft == null or shaft.pick(kind).is_empty():
		return false
	chose = kind
	print("%s %d: co-op shaft %s chosen into level %d (seed %d)" % [LOG_PREFIX, state.plan.run_seed, kind,
		state.current_depth(), state.current_level_seed()])
	return true


## True once this client's escape has moved the run on and the choice it
## waits for can be taken.
func awaits_choice() -> bool:
	return active() and escape_taken and chose == "" and state.needs_choice()


## Client: takes the host's shaft `kind` into level `level_index`. Returns ""
## or why not, changing nothing then (`CoopShaftChoice.apply`).
func take_host_choice(level_index: int, kind: String) -> String:
	if shaft == null:
		return "the co-op run has no shaft choice"
	var problem: String = shaft.apply(CoopLobbyMessages.encode_shaft(level_index, kind))
	if problem == "":
		chose = kind
		print("%s %d: the host chose shaft %s into level %d (seed %d)" % [LOG_PREFIX, state.plan.run_seed,
			kind, state.current_depth(), state.current_level_seed()])
	return problem


func chosen_elsewhere() -> bool:
	return not is_host and chose != ""


## Starts this run's level that a co-op game now flies (#2413): the escape and
## the shaft of the level before are spent. A solo run clears them when the
## ended session moves it on (`after_session`), which a co-op level never
## calls, so without this the next level's escape offered no shafts and its
## end flew the same level again instead of going home or deeper.
func begin_level() -> void:
	escape_taken = false
	chose = ""
