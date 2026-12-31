extends RefCounted

## A co-op pilot who has escaped watches the others fly (#3198, MP-1, MP-2, MP-10,
## COOP-4, CMF-8), over 127.0.0.1 with three players (`CoopOutFirstFlight`): the
## room comes after the words, the controls change view and pilot, whoever leaves is
## followed by the next, and the end of the level is one dark.

const MOST_FRAMES: int = 1500
const A: Dictionary = {"buttons": {"right_button_lower": true}}


class Watching extends RefCounted:
	var flight: CoopOutFirstFlight = CoopOutFirstFlight.new()
	var seat: CoopWatchSeat = null
	## Everything the pilot saw, every change once.
	var seen: Array[String] = []

	func start() -> String:
		var problem: String = flight.start()
		if problem == "":
			seat = CoopWatchSeat.new(flight.sessions[0])
			if not until(func() -> bool: return flight.agreed(0).ships[0].escaped):
				problem = "ship 0 never got out"
			seat.recentre.offset = Transform3D(Basis(Vector3.UP, 0.3), Vector3(0.1, -1.2, 0.2))
		return problem

	## The model that draws ship `ship`.
	func model(ship: int) -> ShipModel:
		return seat.ships_view.models()[flight.games[0].others.ships.find(ship)]

	## How far the picture's camera is off from standing where it says, by the drawn ship.
	func camera_off_m(ship: int) -> float:
		var picture: WatchPicture = seat.watch.picture
		return absf(picture.camera.position.distance_to(model(ship).position) - picture.distance())

	func frame(values: Dictionary = {}) -> void:
		flight.frame()
		seat.frame(values)
		if seen.is_empty() or seen[-1] != seat.sees():
			seen.append(seat.sees())

	func until(done: Callable, most: int = MOST_FRAMES) -> bool:
		for waited: int in most:
			if done.call():
				return true
			frame()
		return done.call()

	func in_room() -> bool:
		return until(func() -> bool: return seat.watch.fade.room >= 1.0)

	## `values` for one frame and the controls let go for the next.
	func press(values: Dictionary) -> void:
		frame(values)
		frame()

	func stop() -> void:
		flight.stop()
		if seat != null:
			seat.free_nodes()


func _watch(judge: Callable) -> String:
	var watching: Watching = Watching.new()
	var problem: String = watching.start()
	if problem == "":
		problem = judge.call(watching)
	if problem == "":
		problem = watching.seat.view_problem()  # On every way out of the room (#3256).
	watching.stop()
	return problem


func test_the_room_comes_after_the_words_with_the_teammate_on_its_screen() -> String:
	return _watch(func(watching: Watching) -> String:
		var seat: CoopWatchSeat = watching.seat
		var words: float = 0.0
		while not seat.watch.fade.up() and words < 20.0:
			if seat.watch.room != null:
				return "the room was built while the pilot still read their words"
			watching.frame()
			words += ShipState.TICK_DT
		if absf(words - float(seat.watch.rules["after_seconds"])) > 0.1:
			return "the words stood for %.2f s" % words
		if not watching.in_room() or watching.seen != ["words", "room"]:
			return "the pilot saw %s" % [watching.seen]
		var client: NetClient = watching.flight.games[0].client
		var state: WatchRoomState = seat.watch._state
		if state.pilot_number != 2 or state.ships_left != 2 or state.view != "behind" or state.seconds_left <= 0.0:
			return "the panel has pilot %d, %d ships, view %s, %.1f s" % [state.pilot_number, state.ships_left,
				state.view, state.seconds_left]
		var picture: WatchPicture = seat.watch.picture
		if picture.pictures == 0 or watching.camera_off_m(1) > 0.001 or picture.distance() < 1.0:
			return "%d pictures, the camera %.2f m from the ship and %.3f m off" % [picture.pictures, picture.distance(),
				watching.camera_off_m(1)]
		if picture._room._reactor != client.sim.reactor:
			return "the camera does not know the reactor it must stay out of"
		if seat.watch.room.transform != RigViews.head_point(seat.recentre) or seat.rig.transform != Transform3D.IDENTITY:
			return "the room is not at the head point or the rig moved"
		if not client.desyncs.is_empty() or client.hash_checks == 0:
			return "%d hashes matched, %s" % [client.hash_checks, client.desyncs]
		return "")


func test_hull_and_shield_are_the_agreed_games() -> String:
	var sim: Sim = Sim.new(3198, 3)
	sim.ships[2].hull = sim.ships[2].max_hull * 0.25
	sim.ships[2].shield = sim.ships[2].max_shield * 0.5
	var state: WatchRoomState = CoopWatchWiring.state_of(sim, 2, 1, "seat")
	if state.pilot_number != 3 or not is_equal_approx(state.hull, 0.25) or not is_equal_approx(state.shield, 0.5) \
			or state.ships_left != 1 or state.view != "seat" or state.seconds_left != WatchRoomState.NO_MELTDOWN:
		return "ship 2 reads as pilot %d, hull %.2f, shield %.2f" % [state.pilot_number, state.hull, state.shield]
	return _watch(func(watching: Watching) -> String:
		if not watching.in_room():
			return "the room never came"
		watching.flight.games[0].client.prediction.predicted.ships[1].hull = 1.0
		watching.seat.frame()
		return "" if watching.seat.watch._state.hull >= 1.0 else "a guess of the ship's hull reached the panel")


func test_the_stick_changes_view_and_pilot_and_the_press_goes_back() -> String:
	return _watch(func(watching: Watching) -> String:
		var watch: CoopWatchWiring = watching.seat.watch
		watching.press({"left_stick": Vector2.RIGHT})
		if watch.view != "behind":
			return "the stick chose a view before the room came"
		if not watching.in_room():
			return "the room never came"
		var got: Array[String] = []
		for stick: Vector2 in [Vector2.RIGHT, Vector2.RIGHT, Vector2.RIGHT, Vector2.LEFT, Vector2(0, 1), Vector2(0, 1),
				Vector2(0, -1)]:
			watching.press({"right_stick": stick})
			got.append("%s %d" % [watch._state.view, watch._state.pilot_number])
		if got != ["seat 2", "ahead 2", "behind 2", "ahead 2", "ahead 3", "ahead 2", "ahead 3"]:
			return "the stick led to %s" % [got]
		watching.frame({"right_stick": Vector2(0.4, 0.2), "buttons": {"left_stick_click": true}})
		if watching.seat.passed != ControllerSampler.idle_values():
			return "the controls still fly: %s" % watching.seat.passed
		watching.seen.clear()
		watching.press(A)
		if not watching.until(func() -> bool: return not watch.fade.up(), 120):
			return "a press did not go back to the words"
		watching.press(A)
		if not watching.in_room() or watching.seen != ["room", "dark", "words", "room"]:
			return "between two presses the pilot saw %s" % [watching.seen]
		return "" if watch.view == "ahead" and watch.watched == 2 else "the words forgot the view or the pilot")


func test_whoever_leaves_is_followed_by_the_next_and_the_end_is_one_dark() -> String:
	return _watch(func(watching: Watching) -> String:
		var seat: CoopWatchSeat = watching.seat
		if not watching.in_room():
			return "the room never came"
		watching.press({"right_stick": Vector2.RIGHT})
		if seat.watch.picture._hidden_ship_id != watching.model(1).get_instance_id():
			return "from the seat the watched ship's own hull is in the picture"
		var next: int = -1
		for player: int in [1, 2]:
			if watching.flight.games[player].client.own_ship == 1:
				watching.flight.pilots[player].leaves = true
				next = player
		var off: Array[float] = [0.0]
		if not watching.until(func() -> bool:
				if seat.watch.watched == 1:
					off[0] = maxf(off[0], watching.camera_off_m(1))
				return seat.watch.watched == 2):
			return "with ship 1 out, ship %d is watched" % seat.watch.watched
		if off[0] > 0.001:
			return "in flight the camera was %.3f m off the ship as it is drawn" % off[0]
		var state: WatchRoomState = seat.watch._state
		if state.view != "seat" or state.ships_left != 1 or seat.watch.fade.room < 1.0:
			return "the screen went on with view %s, %d ships, the room at %.2f" % [state.view, state.ships_left,
				seat.watch.fade.room]
		watching.flight.pilots[3 - next].leaves = true
		watching.seen.clear()
		if not watching.until(func() -> bool: return seat.destroyed.escape.sequence.line_shown()):
			return "the level never ended"
		if seat.destroyed.escape.screen.visible:
			return "the escape screen lies over the room"
		if not watching.until(func() -> bool: return not seat.watch.fade.up(), 200):
			return "the room never let the escape screen have the dark"
		if watching.seen != ["room", "dark"] or not seat.destroyed.escape.screen.visible or seat.watch.picture.is_watching():
			return "at the end the pilot saw %s" % [watching.seen]
		if WatchEye.watching() != null:
			return "the mine is still drawn for the picture"
		return "")


func test_a_host_who_goes_quiet_is_told_in_the_cockpit() -> String:
	return _watch(func(watching: Watching) -> String:
		var seat: CoopWatchSeat = watching.seat
		if not watching.in_room():
			return "the room never came"
		seat.flight = CoopFlight.new()
		seat.flight.end_reason = "quiet"
		if not watching.until(func() -> bool: return not seat.watch.fade.up(), 120):
			return "the room hides the host's silence"
		seat.flight = null
		return "" if watching.in_room() else "the room did not come back with the host")


func test_the_menu_opens_over_it_and_the_cockpit_is_put_away() -> String:
	return _watch(func(watching: Watching) -> String:
		var seat: CoopWatchSeat = watching.seat
		var where: DevMenuWhere = DevMenuWhere.new()
		where.destroyed = seat.destroyed
		var panel: Node3D = Node3D.new()
		panel.name = StatusPanel.NODE_NAME
		seat.rig.add_child(panel)
		if where.place() != DevMenuPlaces.MINE or where.blocked():
			return "during the words the menu is not the mine's"
		seat.menu_open = true
		for waited: int in 600:
			watching.frame()
		if seat.watch.fade.up():
			return "the room came under an open menu"
		seat.menu_open = false
		if not watching.in_room():
			return "the room never came"
		if where.place() != DevMenuPlaces.END or where.blocked() or panel.visible or not seat.destroyed.hands.raised():
			return "in the room the menu is at %s, blocked %s, the panel shows %s" % [where.place(), where.blocked(),
				panel.visible]
		watching.press(A)
		watching.until(func() -> bool: return not seat.watch.fade.up(), 120)
		watching.frame()
		return "" if panel.visible and not seat.destroyed.hands.raised() else "the cockpit did not come back")


func test_the_base_or_another_level_takes_it_away_at_once() -> String:
	return _watch(func(watching: Watching) -> String:
		var seat: CoopWatchSeat = watching.seat
		if not watching.in_room():
			return "the room never came"
		seat.watch.view = "seat"
		seat.watch.update(seat.world, seat.session, null, seat.destroyed, seat.ships_view, Transform3D.IDENTITY, true,
			false, ShipState.TICK_DT)
		if seat.watch.room.visible or seat.watch.fade.up() or seat.watch.picture.is_watching():
			return "at the base the room is still there"
		seat.judge_view()
		if not watching.in_room():
			return "the room never came again"
		seat.destroyed.reset()
		if seat.watch.room.visible or seat.destroyed.fade_alpha() > 0.0:
			return "a reset of the end screens left the room"
		seat.judge_view()
		if not watching.in_room():
			return "the room never came a third time"
		seat.session = LocalSession.new(1)
		seat.frame()
		return "" if not seat.watch.room.visible and not seat.watch.fade.up() and seat.watch.view == "behind" \
			else "a new level began in the room")


func test_solo_builds_none_of_it() -> String:
	var seat: CoopWatchSeat = CoopWatchSeat.new(LocalSession.new(1))
	seat.session.sim.ships[0].escaped = true
	var nodes: int = seat.world.find_children("*", "", true, false).size()
	var values: Dictionary = {"right_stick": Vector2.ONE, "buttons": {"right_button_lower": true}}
	for waited: int in 600:
		seat.frame(values if waited % 2 == 0 else {})
		if waited % 2 == 0 and not is_same(seat.passed, values):
			seat.free_nodes()
			return "a solo pilot's controls were changed"
	var built: bool = seat.watch.room != null or seat.watch.picture != null or seat.watch.fade.up() \
		or seat.world.find_children("*", "", true, false).size() != nodes
	seat.free_nodes()
	return "a solo flight built the room" if built else ""
