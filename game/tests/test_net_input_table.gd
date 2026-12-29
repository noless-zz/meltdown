extends RefCounted

## `NetInputTable` (#2305): the per-tick input slots shared by the host and the
## client, and the ships lost before a tick.


func _input(thrust: float) -> ShipInput:
	return ShipInput.from_floats(Vector3(0.0, 0.0, -thrust), Vector3.ZERO)


func test_a_tick_is_complete_once_every_ship_has_input_and_the_first_wins() -> String:
	var table: NetInputTable = NetInputTable.new(2)
	if table.is_complete(5):
		return "an empty tick was complete"
	table.put(5, 0, _input(1.0))
	if table.is_complete(5):
		return "a tick with one of two inputs was complete"
	table.put(5, 1, _input(0.5))
	table.put(5, 1, _input(0.25))
	if not table.is_complete(5):
		return "a full tick was not complete"
	var inputs: Array[ShipInput] = table.take(5)
	if inputs.size() != 2 or inputs[1].thrust_q != _input(0.5).thrust_q:
		return "the first input for a slot was not kept"
	if table.is_complete(5) or not table.take(5).is_empty():
		return "a taken tick was still there"
	return ""


func test_missing_ships_are_named_fly_idle_and_a_cleared_ship_loses_its_inputs() -> String:
	var table: NetInputTable = NetInputTable.new(3)
	table.put(1, 0, _input(1.0))
	table.put(2, 0, _input(1.0))
	table.put(2, 1, _input(1.0))
	table.put(2, 2, _input(1.0))
	if table.missing(1) != [1, 2] or table.missing(7) != [0, 1, 2] or not table.missing(2).is_empty():
		return "missing: %s at 1, %s at 7, %s at 2" % [table.missing(1), table.missing(7), table.missing(2)]
	var inputs: Array[ShipInput] = table.take(1)
	if inputs[1] == null or inputs[1].thrust_q != Vector3i.ZERO:
		return "an empty slot was not an idle input"
	table.clear_ship(2)
	if table.is_complete(2) or table.missing(2) != [2]:
		return "a cleared ship's input was kept"
	return ""


func test_a_wait_is_how_far_the_newest_input_is_ahead() -> String:
	var table: NetInputTable = NetInputTable.new(3)
	for tick: int in range(4, 10):
		table.put(tick, 0, _input(1.0))
	table.put(4, 1, _input(1.0))
	if table.waits(4) != [5, 0, 0]:
		return "with inputs up to 9, up to 4 and none the waits at 4 were %s" % [table.waits(4)]
	table.take(4)
	if table.waits(7) != [2, 0, 0]:
		return "at 7 they were %s" % [table.waits(7)]
	table.clear_ship(0)
	return "" if table.waits(7) == [0, 0, 0] else "a cleared ship's inputs still wait: %s" % [table.waits(7)]


func test_losses_come_back_once_for_their_tick() -> String:
	var table: NetInputTable = NetInputTable.new(4)
	table.lose(9, 3)
	table.lose(9, 1)
	if not table.take_losses(8).is_empty():
		return "a loss came back for the wrong tick"
	var lost: Array[int] = table.take_losses(9)
	if lost != [3, 1]:
		return "losses for tick 9 were %s" % [lost]
	if not table.take_losses(9).is_empty():
		return "a loss came back twice"
	return ""


func test_a_state_forgets_the_inputs_before_it_and_the_losses_it_holds() -> String:
	var table: NetInputTable = NetInputTable.new(1)
	for tick: int in [4, 5, 6]:
		table.put(tick, 0, _input(1.0))
		table.lose(tick, 0)
	table.forget_before(5)
	if table.is_complete(4) or not table.is_complete(5) or not table.is_complete(6):
		return "the state at tick 5 left the wrong inputs"
	if not table.take_losses(4).is_empty() or not table.take_losses(5).is_empty() or table.take_losses(6) != [0]:
		return "the state at tick 5 left the wrong losses"
	return ""
