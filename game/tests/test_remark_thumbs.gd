extends "res://tests/remark_scene_checks.gd"

## While a remark records, the thumbs move nothing (#3154; PLT-5, CMF-8, ARC-3)
## in the real main scene: in the mine, walking at the base on preset 3, in the
## open dev menu, at the shaft choice and on the end screen. Both sticks are
## pushed and A is held for the whole remark and a little longer; what they
## would move must stay. Let go and pushed again they must move it, so no test
## here passes because the sticks led nowhere.

const PUSH: Dictionary = {"left_stick": Vector2(0.0, 1.0), "right_stick": Vector2(0.0, -1.0)}
const PUSH_RIGHT: Dictionary = {"left_stick": Vector2(1.0, 0.0), "right_stick": Vector2(1.0, 0.0)}
const WALK_AND_TURN: Dictionary = {"left_stick": Vector2(0.0, 1.0), "right_stick": Vector2(1.0, 0.0)}
const A: Dictionary = {DestroyedWiring.RESTART_BUTTON: true}
const KEY: Dictionary = {RemarkHold.KEYBOARD_BUTTON: true}


## Leans on the thumbs through a remark made with `control`, then lets go and
## pushes again. `state` says what they could change. What went wrong, or "".
func _leaned(main: Node, control: Dictionary, push: Dictionary, state: Callable) -> String:
	var remarks: RemarkWiring = main.get("remarks")
	var before: String = str(state.call())
	_frames(main, control.merged(A), 72, push)
	if not remarks.recording:
		return "test is wrong: no remark records"
	if str(state.call()) != before:
		return "the thumbs moved something during the remark: %s, before it %s" % [state.call(), before]
	_frames(main, A, 20, push)
	if remarks.recording or remarks.store.records.size() != 1:
		return "test is wrong: %d remarks kept" % remarks.store.records.size()
	if str(state.call()) != before:
		return "thumbs still down after the remark moved something: %s, before it %s" % [state.call(), before]
	_frames(main, {}, 2)
	_frames(main, {}, 20, push)
	return "" if str(state.call()) != before else "the sticks move nothing after they were let go: %s" % before


func _input_of(main: Node) -> String:
	var input: ShipInput = (main.get("input_source") as LatestInputSource).latest_input()
	return "thrust %s, turn %s, afterburner %s" % [input.thrust_q, input.turn_q, input.afterburner]


func test_in_the_mine_the_ship_gets_neutral_sticks_by_chord_and_by_key() -> String:
	for control: Dictionary in [CHORD, KEY]:
		var main: Node = _main()
		_frames(main, {}, 10)
		var problem: String = _leaned(main, control, PUSH, _input_of.bind(main))
		_done(main)
		if problem != "":
			return "%s: %s" % [control.keys(), problem]
	return ""


## The same flight with the sticks let go in place of the remark: every tick is
## the same, so the ship drifts to a stop and the simulation knows of no remark.
func test_a_ship_under_way_flies_as_with_the_sticks_let_go() -> String:
	var hashes: Array[int] = []
	var speeds: Array[float] = []
	for with_remark: bool in [true, false]:
		var main: Node = _main()
		_frames(main, {}, 60, PUSH)
		var sim: Sim = (main.get("session") as LocalSession).sim
		speeds.append(sim.ships[0].velocity.length())
		_frames(main, CHORD if with_remark else {}, 144, PUSH if with_remark else {})
		speeds.append(sim.ships[0].velocity.length())
		hashes.append(sim.state_hash())
		_done(main)
	if speeds[0] < 1.0 or speeds[1] > 0.2 * speeds[0]:
		return "the ship flew %.2f m/s before the remark and %.2f after 2 s of it" % [speeds[0], speeds[1]]
	return "" if hashes[0] == hashes[1] else "hash %d with a remark, %d with the sticks let go" % [hashes[0], hashes[1]]


func test_the_trigger_still_fires_during_a_remark() -> String:
	var main: Node = _main()
	_frames(main, {}, 10)
	_frames(main, CHORD, 40, PUSH.merged({"left_trigger": 1.0, "right_trigger": 1.0}))
	var input: ShipInput = (main.get("input_source") as LatestInputSource).latest_input()
	var problem: String = "" if input.fire_primary and input.fire_secondary else "a trigger held during a remark does not fire"
	_done(main)
	return problem


## The limit ends the remark with the clicks still held: from then on only
## letting go is missing, and the sticks fly again though the clicks stay down.
func test_after_the_time_limit_the_sticks_come_back_once_let_go() -> String:
	var main: Node = _main()
	_frames(main, {}, 10)
	var remarks: RemarkWiring = main.get("remarks")
	remarks.rules.max_seconds = 1.0
	var neutral: String = _input_of(main)
	_frames(main, CHORD, 100, PUSH)
	var problem: String = "test is wrong: the limit did not end the remark" if remarks.recording else ""
	if problem == "" and _input_of(main) != neutral:
		problem = "sticks held past the limit fly: %s" % _input_of(main)
	_frames(main, CHORD, 2)
	_frames(main, CHORD, 5, PUSH)
	if problem == "" and _input_of(main) == neutral:
		problem = "sticks let go after the limit stay dead while the clicks are held"
	_done(main)
	return problem


func test_walking_at_the_base_on_preset_3_the_pilot_stays_where_he_is() -> String:
	var main: Node = _main(3)
	var hub: HubWiring = _to_base(main)
	AcceptanceCraftAndFitCheck.wait_opened(main, hub)
	var stands: Callable = func() -> String:
		return "%s facing %.2f, station %s, in use '%s'" % [hub.hop.walk.position, hub.hop.walk.facing_deg,
			hub.stations.highlighted_id(), hub.stations.in_use]
	var problem: String = "" if hub.is_open() and hub.hop.walking else "test is wrong: the pilot does not walk"
	if problem == "":
		problem = _leaned(main, CHORD, WALK_AND_TURN, stands)
	_done(main)
	return problem


func test_in_the_open_menu_no_row_is_moved_or_pressed() -> String:
	var main: Node = _main()
	_frames(main, {}, 30)
	var menu: DevMenuWiring = main.get("dev_menu")
	_frames(main, {ControllerSampler.MENU_BUTTON: true}, 1)
	_frames(main, {}, 20)
	var problem: String = "" if menu.is_open() else "test is wrong: a tap did not open the menu"
	if problem == "":
		problem = _leaned(main, CHORD, PUSH, func() -> String:
			return "open %s, row %d" % [menu.is_open(), menu.menu.model.selected])
	_done(main)
	return problem


func test_at_the_shaft_choice_the_highlight_stays_and_nothing_is_chosen() -> String:
	var main: Node = _main()
	_frames(main, {}, 10)
	var choice: ShaftChoiceWiring = (main.get("destroyed") as DestroyedWiring).escape.choice
	choice.dig = null  # The panel alone, as test_remark_everywhere.gd opens it.
	var problem: String = "" if choice.open((main.get("level_start") as LevelStart).run, {}) else "test is wrong: no shaft choice"
	_frames(main, {}, 5)  # The panel takes a stick or A only after it saw them at rest.
	if problem == "":
		problem = _leaned(main, CHORD, PUSH_RIGHT, func() -> String:
			return "open %s, shaft %d" % [choice.is_open(), choice.model.highlight if choice.model != null else -1])
	_done(main)
	return problem


func test_on_the_end_screen_a_button_leads_on_only_after_the_remark() -> String:
	var main: Node = _main()
	_lose(main)
	var hub: HubWiring = main.get("hub")
	_frames(main, CHORD.merged(A), 72)
	_frames(main, A, 10)
	var problem: String = "A held during the remark left the end screen" if hub.is_open() else ""
	_frames(main, {}, 2)
	_frames(main, A, 2)
	if problem == "" and not hub.is_open():
		problem = "A pressed after the remark does not lead on"
	_done(main)
	return problem
