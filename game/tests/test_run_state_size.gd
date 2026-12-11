extends RefCounted

## Keeps `core/run_state.gd` under 260 lines (#2124), since kept rolls (LOT-5)
## and co-op run state (COOP-4) land there, and checks that the fields and
## queries moved to `RunStateLevel` are still reached through `RunState`. A file
## of its own so `test_run_state.gd` keeps its tests as they were.

const MAX_LINES: int = 260
const PATH: String = "res://core/run_state.gd"
const RUN: String = "res://data/run/run.json"
const SHAFTS: String = "res://data/run/shafts.json"


func test_run_state_stays_under_260_lines() -> String:
	var text: String = FileAccess.get_file_as_string(PATH)
	if text == "":
		return "could not read %s" % PATH
	var lines: int = text.split("\n").size()
	if text.ends_with("\n"):
		lines -= 1
	if lines > MAX_LINES:
		return "%s is %d lines, over %d" % [PATH, lines, MAX_LINES]
	return ""


func test_run_state_still_answers_for_its_level() -> String:
	var plan: RunPlan = RunPlan.build(7, FileAccess.get_file_as_string(RUN))
	var shafts: ShaftOffer = ShaftOffer.build(FileAccess.get_file_as_string(SHAFTS))
	var state: RunState = RunState.new(plan, shafts)
	if not (state is RunStateLevel):
		return "RunState no longer extends RunStateLevel"
	if RunState.NO_FIRST_SHAFT != "-":
		return "RunState.NO_FIRST_SHAFT is not reached through RunState"
	if state.first_shaft() == "" or not state.first_offer().has(state.first_shaft()):
		return "the first shaft %s is not in the first offer %s" % [state.first_shaft(), state.first_offer()]
	if state.current_shaft() != state.first_shaft():
		return "the first level's shaft is not the current shaft"
	if state.current_level_seed() != plan.level_seed_through(0, shafts, state.first_shaft()):
		return "the first level's seed does not go through its shaft"
	if state.needs_choice() or not state.offer().is_empty():
		return "a fresh run asks for a shaft choice"
	state.advance()
	if not state.needs_choice() or state.offer().is_empty():
		return "an escape did not ask for a shaft choice"
	if not state.choose(state.offer()[0]) or state.chosen_so_far().size() != 1:
		return "choosing a shaft after an escape was not recorded"
	return ""
