extends RefCounted

## The exit's pressure iris in the main scene (#1887, RUN-3, CMF-3, MP-2,
## ARC-3): G2 has it in its exit ring and the test tunnel none; it opens over
## the first seconds, is shut in the meltdown while the ship is far (#1958),
## opens as the ship comes near and closes after the escape, before the fade
## is dark; on preset 1 it stays open until the fade
## is dark and is shut then; and a level flown with and without it ends on the
## same state hash.

const TICK: float = 1.0 / 60.0
## G2's reactor room, as in `test_main_escape_cue.gd`.
const REACTOR_BOX: int = 4


func _main(level_name: String = "") -> Node:
	var main: Node = (load("res://main.tscn") as PackedScene).instantiate()
	main.get_node("XRRig").call("build")
	if level_name != "":
		main.call("use_level", LevelSwitch.path_for(level_name))
	main.call("_ready")
	return main


func _ticks(main: Node, ticks: int) -> void:
	for i: int in ticks:
		main.call("advance_frame", TICK)


func _session(main: Node) -> LocalSession:
	return main.get("session") as LocalSession


func _escape(main: Node) -> EscapeCueWiring:
	return (main.get("meltdown") as MeltdownWiring).escape


func _centre(box: BoxBounds) -> Vector3:
	return (box.min_corner + box.max_corner) / 2.0


## Flies G2 `open_ticks` ticks, kills the reactor with the ship in its room,
## flies a little of the meltdown, puts the ship 5 m from the iris for its
## opening time, then at the exit so the next tick escapes. Returns [openness
## at the start, after opening, in the meltdown, near the iris].
func _to_the_exit(main: Node, open_ticks: int) -> Array[float]:
	var session: LocalSession = _session(main)
	var iris: ExitIris = _escape(main).exit_iris
	main.call("advance_frame", 0.0)
	var seen: Array[float] = [iris.openness if iris != null else -1.0]
	_ticks(main, open_ticks)
	seen.append(iris.openness if iris != null else -1.0)
	session.sim.ships[0].position = _centre(session.replay.walls().boxes[REACTOR_BOX])
	session.sim.ships[0].velocity = Vector3.ZERO
	session.sim.reactor.apply_damage(session.sim.reactor.hull)
	# Past the launch's closing, so the iris stands shut for the level (#1958).
	_ticks(main, ceili(ExitIris.launch_seconds(ExitIrisLook.shared()) * 60.0))
	seen.append(iris.openness if iris != null and iris.phase == ExitIris.Phase.ESCAPING else -1.0)
	var out: Vector3 = (ReplayStartLine.position(session.replay, 0) - session.sim.exit_point(0)).normalized()
	session.sim.ships[0].position = session.sim.exit_point(0) + out * 5.0
	session.sim.ships[0].velocity = Vector3.ZERO
	_ticks(main, ceili(float(ExitIrisLook.shared()["open_seconds"]) * 60.0) + 1)
	seen.append(iris.openness if iris != null else -1.0)
	# In front of the iris in the wall behind the start (#1957), inside the exit.
	session.sim.ships[0].position = session.sim.exit_point(0) + Vector3(0.0, 0.0, -1.5)
	session.sim.ships[0].velocity = Vector3.ZERO
	return seen


func test_g2_has_the_iris_in_its_exit_ring_and_the_tunnel_none() -> String:
	var main: Node = _main("g2")
	var wiring: EscapeCueWiring = _escape(main)
	var problem: String = ""
	if wiring.exit_iris == null or wiring.exit_iris.get_parent() != main:
		problem = "G2 has no iris in the world"
	elif not wiring.exit_iris.transform.is_equal_approx(wiring.exit_marker.transform):
		problem = "the iris stands at %s, the exit ring at %s" % [wiring.exit_iris.transform, wiring.exit_marker.transform]
	elif wiring.exit_marker.ring == null or wiring.exit_marker.get_node_or_null(ExitMarker.RING_NAME) == null:
		problem = "the exit ring, the iris's rim, is gone"
	elif not is_equal_approx(wiring.exit_iris.radius, float(EscapeCueLook.shared()["exit_ring_radius_m"])):
		problem = "the iris's opening is %.2f m, not the ring's" % wiring.exit_iris.radius
	main.free()
	if problem != "":
		return problem
	var tunnel: Node = _main()
	var none: bool = _escape(tunnel).exit_iris == null
	tunnel.free()
	return "" if none else "the test tunnel, which has no reactor, has an iris"


func test_it_opens_stands_open_and_closes_before_the_fade_is_dark() -> String:
	var main: Node = _main("g2")
	var iris: ExitIris = _escape(main).exit_iris
	var look: Dictionary = iris.look
	var seen: Array[float] = _to_the_exit(main, ceili(float(look["open_seconds"]) * 60.0))
	var problem: String = ""
	if not is_equal_approx(seen[0], float(look["launch_openness"])) or seen[1] != 1.0 or seen[2] != 0.0 \
			or seen[3] != 1.0:
		problem = "the iris stood %s open at the start, after opening, in the meltdown far off and near" % [seen]
	var last: float = 1.0
	var shut_dark: Array[bool] = [false, false]
	for i: int in 90:
		if problem != "":
			break
		_ticks(main, 1)
		var dark: bool = EscapeCueWiring.view_dark(main)
		if iris.openness > last:
			problem = "the iris opened again after the escape"
		elif dark and iris.openness > 0.0:
			problem = "the view went dark with the iris %.2f open" % iris.openness
		last = iris.openness
		shut_dark = [iris.openness == 0.0, dark]
	if problem == "" and (iris.phase != ExitIris.Phase.ESCAPED or shut_dark != [true, true]):
		problem = "after the escape the iris is %s in phase %d" % [shut_dark, iris.phase]
	main.free()
	return problem


func test_on_preset_one_it_closes_only_once_the_fade_is_dark() -> String:
	var main: Node = _main("g2")
	main.call("set_comfort_preset", 1)
	var iris: ExitIris = _escape(main).exit_iris
	_to_the_exit(main, 10)
	var problem: String = ""
	var opened: float = iris.openness
	var dark_seen: bool = false
	for i: int in 90:
		_ticks(main, 1)
		dark_seen = dark_seen or EscapeCueWiring.view_dark(main)
		if not iris.close_in_fade:
			problem = "preset 1 does not close the iris through the fade"
		elif not dark_seen and iris.openness < opened - 0.0001:
			problem = "on preset 1 the iris moved before the view was dark"
		if problem != "":
			break
	if problem == "" and (not dark_seen or iris.openness != 0.0):
		problem = "on preset 1 the iris stands %.2f open behind the dark fade" % iris.openness
	main.call("set_comfort_preset", 2)
	_ticks(main, 1)
	if problem == "" and _escape(main).exit_iris.close_in_fade:
		problem = "preset 2 still closes the iris through the fade"
	main.free()
	return problem


func test_the_state_hash_is_the_same_with_and_without_the_iris() -> String:
	var hashes: Array[int] = []
	var had: Array[bool] = []
	for with_iris: bool in [true, false]:
		var main: Node = _main("g2")
		var wiring: EscapeCueWiring = _escape(main)
		if not with_iris:
			wiring.iris_shown = false
			wiring.attach(main, _session(main))
		had.append(wiring.exit_iris != null)
		_to_the_exit(main, 200)
		_ticks(main, 120)
		hashes.append(_session(main).sim.state_hash())
		if _session(main).sim.outcome() != ExitRule.Outcome.ESCAPED:
			hashes[-1] = -1
		main.free()
	if had != [true, false]:
		return "the iris was built %s with and without it" % [had]
	if hashes[0] == -1 or hashes[0] != hashes[1]:
		return "the escaped level hashes %d with the iris and %d without" % [hashes[0], hashes[1]]
	return ""
