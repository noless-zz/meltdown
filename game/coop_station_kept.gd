class_name CoopStationKept
extends RefCounted

## The team run kept on this headset, as the Co-op station offers it to a host
## (#3211, RUN-8, MP-1, decision record 0027): which level comes next and of how
## many, or why this build cannot fly it on. The lobby holds what the host chose
## (`CoopLobby.set_kept_run`), so every player reads it; this only looks at the
## file, and `put_on` rebuilds the run on the flight at launch. The file stays
## until the run is under way again (`CoopRunKeep.follow`).

## The words for a run that cannot be flown on, keys of the station's data.
const NEWER_BUILD: String = "kept_newer_build"
const DAMAGED: String = "kept_damaged"
const DOES_NOT_FIT: String = "kept_does_not_fit"

## Tests and the acceptance step point it at a file of their own.
var store: CoopRunSaveStore = CoopRunSaveStore.new()
## The level the kept run flies next (1-based) and how many it has; 0 when none can be flown on.
var next_level: int = 0
var levels: int = 0
## Which words say why the kept run cannot be flown on; "" when it can or there is none.
var problem: String = ""


## Reads the file afresh, for a lobby that opens.
func look() -> void:
	next_level = 0
	levels = 0
	problem = ""
	if not store.has_save():
		return
	var run: CoopRun = CoopRunKeep.rebuild(store)
	if run != null:
		next_level = run.state.current_depth()
		levels = run.state.plan.level_count()
		return
	print("%s kept on this headset is not offered: %s" % [CoopRunKeep.LOG_PREFIX, store.message])
	if store.from_newer_build():
		problem = NEWER_BUILD
	else:
		problem = DAMAGED if store.read() == null else DOES_NOT_FIT


## Whether the host can choose it.
func offered() -> bool:
	return next_level > 0


## Has `flight`, just taken from the lobby, fly the kept run on; "" or why not.
func put_on(flight: CoopFlight) -> String:
	return CoopRunRelaunch.start(flight, CoopRunKeep.rebuild(store))
