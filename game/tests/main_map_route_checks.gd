extends RefCounted

## Shared constants and helpers for `test_main_map_route.gd`: the main scene
## built on G2, ticked, and set up for its meltdown. They live in a base script
## so the test file stays under the 300-line limit (issue #2194) without
## splitting its cases; the test file extends this one, so every name still
## answers through it.

const TICK: float = 1.0 / 60.0
## G2's reactor room: far from the exit, so the ship does not escape at once.
const REACTOR_BOX: int = 4
## G2's start room, where the ship is on its first tick.
const START_BOX: int = 0
## The shaft from the start room down, explored by hand in one test.
const SHAFT_BOX: int = 1
## Debris for the main scene's G2 run, which has none of its own: one entry in
## the side room (box 3), off the route, falling half a second into the meltdown.
const SIDE_DEBRIS: Array = [{"position": [20.0, -32.0, -72.0], "radius": 1.0, "after_seconds": 0.5}]


## The wiring with its frame work switched off, for the run without it.
class NoWiring:
	extends MapWiring

	func update(_session: LocalSession, _delta_seconds: float, _shared: ClickHold = null,
			_comfort_preset: int = 0) -> void:
		pass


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


func _wiring(main: Node) -> MapRouteWiring:
	return (main.get("map") as MapWiring).route_wiring


func _map(main: Node) -> MapWiring:
	return main.get("map") as MapWiring


func _centre(box: BoxBounds) -> Vector3:
	return (box.min_corner + box.max_corner) / 2.0


## G2 with `SIDE_DEBRIS`, one tick flown from the start, then the ship moved
## into the reactor room (after the first tick, which fixes where the exit is),
## every box explored when `explore_all`, and the reactor destroyed when
## `destroy`. The next tick is the first of the meltdown.
func _g2_meltdown(explore_all: bool, destroy: bool = true) -> Node:
	var main: Node = _main("g2")
	var session: LocalSession = _session(main)
	session.sim.set_debris(MeltdownDebris.parse(SIDE_DEBRIS))
	main.call("advance_frame", 0.0)
	_ticks(main, 1)
	var walls: BoxUnion = session.replay.walls()
	session.sim.ships[0].position = _centre(walls.boxes[REACTOR_BOX])
	session.sim.ships[0].velocity = Vector3.ZERO
	if explore_all:
		for box: BoxBounds in walls.boxes:
			_map(main).explored.visit(_centre(box))
	if destroy:
		session.sim.reactor.apply_damage(session.sim.reactor.hull)
	return main
