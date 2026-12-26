extends RefCounted

## `LateEvents` alone (#2961, MP-6): which agreed events of the own ship are
## handed to the view, and that each is handed over once.

const HIT: SimEvent.Kind = SimEvent.Kind.SHIP_HIT
const KILL: SimEvent.Kind = SimEvent.Kind.ROBOT_DESTROYED
const OWN: int = 1


static func _event(kind: SimEvent.Kind, ship: int = OWN, vector: Vector3 = Vector3.ZERO) -> SimEvent:
	return SimEvent.new(kind, ship, 0.0, vector)


static func _heap(component: String) -> SimEvent:
	var event: SimEvent = _event(SimEvent.Kind.COMPONENT_COLLECTED)
	event.component = component
	return event


static func _list(events: Array = []) -> Array[SimEvent]:
	var typed: Array[SimEvent] = []
	typed.assign(events)
	return typed


## What is shown of a tick with `guessed` in it; `earlier` is what the guess still
## holds of the ticks before.
static func _show(late: LateEvents, guessed: Array[SimEvent], tick: int, earlier: Array[SimEvent] = []) -> Array[SimEvent]:
	return late.shown_with(guessed, OWN, tick, earlier + guessed)


## How many late events come with a tick in which the guess had none.
static func _late_count(late: LateEvents, tick: int) -> int:
	return _show(late, _list(), tick).size()


func test_the_shipped_file_is_read_and_bad_ones_are_rejected() -> String:
	if LateEvents.parse(FileAccess.get_file_as_string(LateEvents.FILE)) < 0.0:
		return "%s is rejected" % LateEvents.FILE
	for bad: String in ["", "[]", "{}", "{\"match_seconds\":0}", "{\"match_seconds\":2.1}",
			"{\"match_seconds\":true}", "{\"match_seconds\":0.5,\"more\":1}"]:
		if LateEvents.parse(bad) >= 0.0:
			return "accepted %s" % bad
	return ""


func test_an_agreed_event_never_shown_is_handed_over_once() -> String:
	for kind: SimEvent.Kind in LateEvents.KINDS:
		var late: LateEvents = LateEvents.new()
		late.agree(_list([_event(kind)]), OWN, 100)
		var shown: Array[SimEvent] = _show(late, _list([_event(SimEvent.Kind.WALL_IMPACT)]), 120)
		if shown.size() != 2 or shown[0].kind != kind:
			return "%s was handed over as %s" % [SimEvent.Kind.keys()[kind], shown]
		if _late_count(late, 121) != 0:
			return "%s was handed over twice" % SimEvent.Kind.keys()[kind]
	return ""


func test_one_shown_inside_the_window_is_not_shown_again() -> String:
	var window: int = LateEvents.new().window_ticks
	for apart: int in [-window, -3, 0, 3, window]:
		var late: LateEvents = LateEvents.new()
		_show(late, _list([_event(HIT)]), 200)
		late.agree(_list([_event(HIT)]), OWN, 200 + apart)
		if _late_count(late, 300) != 0:
			return "agreed %d ticks from the guess, it was shown again" % apart
	for apart: int in [-window - 1, window + 1]:
		var late: LateEvents = LateEvents.new()
		_show(late, _list([_event(HIT)]), 200)
		late.agree(_list([_event(HIT)]), OWN, 200 + apart)
		if _late_count(late, 300) != 1:
			return "agreed %d ticks from the guess, it was taken for the same" % apart
	return ""


func test_a_shown_event_answers_for_one_agreed_event_of_its_own_kind() -> String:
	var late: LateEvents = LateEvents.new()
	_show(late, _list([_event(HIT)]), 100)
	late.agree(_list([_event(HIT), _event(HIT), _event(KILL)]), OWN, 101)
	if _late_count(late, 120) != 2:
		return "one shown hit answered for two hits or for a kill"
	_show(late, _list([_heap("iron")]), 121)
	late.agree(_list([_heap("iron"), _heap("glass")]), OWN, 121)
	var shown: Array[SimEvent] = _show(late, _list(), 140)
	if shown.size() != 1 or shown[0].component != "glass":
		return "after iron was shown, %d components came late" % shown.size()
	return ""


## The other event is agreed first here: matched by time alone, or by kind alone,
## it would take the shown one's place and the wrong one would come late (#2980, #3006).
func test_the_other_event_agreed_first_does_not_take_the_shown_ones_place() -> String:
	var late: LateEvents = LateEvents.new()
	_show(late, _list([_event(HIT)]), 100)
	late.agree(_list([_event(KILL), _event(HIT)]), OWN, 101)
	var shown: Array[SimEvent] = _show(late, _list(), 120)
	if shown.size() != 1 or shown[0].kind != KILL:
		return "with the hit shown, not only the kill came late: %d events" % shown.size()
	_show(late, _list([_heap("iron")]), 121)
	late.agree(_list([_heap("glass"), _heap("iron")]), OWN, 121)
	shown = _show(late, _list(), 140)
	if shown.size() != 1 or shown[0].component != "glass":
		return "with iron shown, not only glass came late: %d components" % shown.size()
	return ""


func test_a_wrong_guess_is_forgotten_after_the_window() -> String:
	var late: LateEvents = LateEvents.new()
	_show(late, _list([_event(KILL)]), 100)
	late.agree(_list(), OWN, 101 + late.window_ticks)
	if not late._shown.is_empty() or not late._shown_ticks.is_empty():
		return "a guess the host never agreed to is kept for ever"
	return ""


## The guess was put right, and the hit it had shown comes a few ticks later (#3104).
func test_a_guess_that_moved_is_not_shown_twice() -> String:
	var late: LateEvents = LateEvents.new()
	_show(late, _list([_event(HIT)]), 100)
	if not _show(late, _list([_event(HIT)]), 104).is_empty():
		return "the hit was shown at tick 100 and again at tick 104"
	if _show(late, _list([_event(KILL)]), 105).size() != 1:
		return "a kill was taken for the hit"
	late.agree(_list([_event(HIT)]), OWN, 104)
	if _late_count(late, 125) != 0:
		return "the moved hit was shown again once it was agreed"
	late.agree(_list([_event(HIT)]), OWN, 108)
	return "" if _late_count(late, 126) == 1 else "a second agreed hit was never shown"


func test_a_second_hit_is_shown_while_the_guess_holds_the_first() -> String:
	var late: LateEvents = LateEvents.new()
	_show(late, _list([_event(HIT)]), 100)
	if _show(late, _list([_event(HIT), _event(HIT)]), 104, _list([_event(HIT)])).size() != 2:
		return "of three hits not all were shown"
	late = LateEvents.new()
	_show(late, _list([_event(HIT)]), 100)
	return "" if _show(late, _list([_event(HIT)]), 101 + late.window_ticks).size() == 1 \
			else "a hit was taken for one from before the window"


func test_bumps_wall_hits_and_other_ships_are_left_as_they_are() -> String:
	var late: LateEvents = LateEvents.new()
	late.agree(_list([_event(SimEvent.Kind.WALL_IMPACT), _event(SimEvent.Kind.ROBOT_HIT),
			_event(HIT, 0), _event(KILL, 2)]), OWN, 100)
	return "" if _late_count(late, 120) == 0 else "a bump or another ship's event was handed over"


## A kill has no place of its own, and its ROBOT_HIT is not handed over.
func test_a_late_kill_takes_the_direction_of_the_shot() -> String:
	var late: LateEvents = LateEvents.new()
	var kill: SimEvent = _event(KILL)
	late.agree(_list([_event(SimEvent.Kind.ROBOT_HIT, OWN, Vector3.LEFT),
			_event(SimEvent.Kind.ROBOT_HIT, 0, Vector3.UP), kill]), OWN, 100)
	var shown: Array[SimEvent] = _show(late, _list(), 120)
	if shown.size() != 1 or shown[0].vector != Vector3.LEFT:
		return "the kill came as %s" % [shown]
	return "" if kill.vector == Vector3.ZERO else "the agreed sim's own event was written"


func test_whoever_followed_the_agreed_ticks_still_does() -> String:
	var client: NetClient = NetClient.new(Sim.new(1, 2))
	var followed: Array[int] = []
	client.agreed_tick = func(_client: NetClient) -> void: followed.append(1)
	client.own_ship = OWN
	var late: LateEvents = LateEvents.follow(client)
	client.sim.last_events = _list([_event(HIT)])
	client.agreed_tick.call(client)
	if followed.size() != 1:
		return "the other follower was called %d times" % followed.size()
	if _late_count(late, 1) != 1:
		return "the agreed hit was not taken"
	late = null  # The session is let go between two levels; the game goes on.
	client.agreed_tick.call(client)
	return "" if followed.size() == 2 else "without its session the game lost its other follower"


func test_a_solo_session_has_none() -> String:
	return "" if LocalSession.new(7).late_events == null else "a solo session makes up for events"
