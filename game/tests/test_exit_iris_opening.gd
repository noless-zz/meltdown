extends RefCounted

## When the exit's iris opens (#1958, RUN-3, ARC-3, MP-2, CMF-8), on G2 in
## the main scene: shut while the level is played, even with the ship beside
## it; still shut once the reactor is dead while the ship is far; open as the
## ship comes within `open_distance_m`; shut after the escape; and with a
## distance of 0 open as soon as the reactor dies, wherever the ship is.

const TICK: float = 1.0 / 60.0
## G2's reactor room, as in `test_main_escape_cue.gd`.
const REACTOR_BOX: int = 4


func _main() -> Node:
	var main: Node = (load("res://main.tscn") as PackedScene).instantiate()
	main.get_node("XRRig").call("build")
	main.call("use_level", LevelSwitch.path_for("g2"))
	main.call("_ready")
	main.call("advance_frame", 0.0)
	return main


func _ticks(main: Node, ticks: int) -> void:
	for i: int in ticks:
		main.call("advance_frame", TICK)


func _session(main: Node) -> LocalSession:
	return main.get("session") as LocalSession


func _escape(main: Node) -> EscapeCueWiring:
	return (main.get("meltdown") as MeltdownWiring).escape


## Puts ship 0 at rest `metres` out from the iris, along the way to the start.
func _near(main: Node, metres: float) -> void:
	var session: LocalSession = _session(main)
	var out: Vector3 = (ReplayStartLine.position(session.replay, 0) - session.sim.exit_point(0)).normalized()
	session.sim.ships[0].position = session.sim.exit_point(0) + out * metres
	session.sim.ships[0].velocity = Vector3.ZERO


## Puts ship 0 at rest in the reactor room and kills the reactor.
func _kill_reactor(main: Node) -> void:
	var session: LocalSession = _session(main)
	var box: BoxBounds = session.replay.walls().boxes[REACTOR_BOX]
	session.sim.ships[0].position = (box.min_corner + box.max_corner) / 2.0
	session.sim.ships[0].velocity = Vector3.ZERO
	session.sim.reactor.apply_damage(session.sim.reactor.hull)


func _open_ticks() -> int:
	return ceili(float(ExitIrisLook.shared()["open_seconds"]) * 60.0)


func test_shut_through_the_level_even_with_the_ship_beside_it() -> String:
	var main: Node = _main()
	var wiring: EscapeCueWiring = _escape(main)
	_ticks(main, ceili(ExitIris.launch_seconds(wiring.exit_iris.look) * 60.0) + 1)
	var after_launch: float = wiring.exit_iris.openness
	_near(main, 5.0)
	_ticks(main, _open_ticks())
	var beside: float = wiring.exit_iris.openness
	var problem: String = ""
	if after_launch != 0.0 or beside != 0.0 or wiring.exit_iris.phase != ExitIris.Phase.STARTED:
		problem = "with the reactor alive the iris stood %.2f open after the launch and %.2f beside the ship" % [
			after_launch, beside]
	elif wiring.level_peak_openness != 0.0 or wiring.opening_tick != -1:
		problem = "the record says %.2f open in the level, opening at tick %d" % [
			wiring.level_peak_openness, wiring.opening_tick]
	main.free()
	return problem


func test_after_the_reactor_it_waits_for_the_ship_then_opens_and_shuts_after_the_escape() -> String:
	var main: Node = _main()
	var session: LocalSession = _session(main)
	var wiring: EscapeCueWiring = _escape(main)
	var reach: float = float(wiring.exit_iris.look["open_distance_m"])
	_ticks(main, 300)
	_kill_reactor(main)
	_ticks(main, _open_ticks())
	var far: float = EscapeCueWiring.nearest_ship_m(session, EscapeCueWiring.iris_point(session.replay))
	var problem: String = ""
	if far <= reach:
		problem = "the reactor room is %.1f m from the iris, not beyond %.1f m" % [far, reach]
	elif wiring.exit_iris.phase != ExitIris.Phase.ESCAPING or wiring.exit_iris.openness != 0.0:
		problem = "with the reactor dead and the ship %.1f m away the iris stands %.2f open" % [far, wiring.exit_iris.openness]
	if problem == "":
		_near(main, minf(reach - 1.0, 5.0))
		_ticks(main, _open_ticks() + 1)
		if wiring.exit_iris.openness != 1.0 or wiring.opening_tick < wiring.objective_tick \
				or wiring.opening_distance_m > reach:
			problem = "near, the iris stands %.2f open, opened at tick %d %.1f m away" % [
				wiring.exit_iris.openness, wiring.opening_tick, wiring.opening_distance_m]
	if problem == "":
		_near(main, 1.0)
		_ticks(main, ceili(float(wiring.exit_iris.look["close_seconds"]) * 60.0) + 2)
		if session.sim.outcome() != ExitRule.Outcome.ESCAPED or wiring.exit_iris.openness != 0.0 \
				or wiring.escape_openness != 1.0:
			problem = "after the escape (outcome %d) the iris stands %.2f open, %.2f at the escape" % [
				session.sim.outcome(), wiring.exit_iris.openness, wiring.escape_openness]
	main.free()
	return problem


func test_a_distance_of_zero_opens_it_when_the_reactor_dies() -> String:
	var main: Node = _main()
	var wiring: EscapeCueWiring = _escape(main)
	var look: Dictionary = wiring.exit_iris.look.duplicate()
	look["open_distance_m"] = 0.0
	wiring.exit_iris.look = look
	_ticks(main, 300)
	var before: float = wiring.exit_iris.openness
	_kill_reactor(main)
	_ticks(main, 1)
	var objective: int = wiring.objective_tick
	_ticks(main, _open_ticks() + 1)
	var problem: String = ""
	if before != 0.0 or wiring.opening_tick != objective or wiring.exit_iris.openness != 1.0:
		problem = "with a distance of 0 the iris stood %.2f before, began at tick %d (reactor %d), and is %.2f open" % [
			before, wiring.opening_tick, objective, wiring.exit_iris.openness]
	main.free()
	return problem
