extends RefCounted

## The `base_hops` check (#1772, part 5 of #1757; CMF-3, CMF-8, CRW-2,
## decision record 0005), lane-b's file under `acceptance/checks/`. In
## `suites/m6/base.json`, on preset 1:
##
##     {"id": "base_hops", "run": 12345, "preset": 1, "replay": "res://...craft_and_fit_idle.replay",
##      "checks": ["no_script_errors", "base_hops"]}
##
## After the replay the ship is lost and restart pressed, as a lost run opens
## the hub in the home base room (`hub_room_check.gd`), and the arrival fade is
## waited out. Then, with the aiming hand's stick only, the pilot hops right
## through every station once, on to the stand in the tavern (#3004) and back to
## the first: every frame the room's
## view moved, its cover must have been full (no smooth motion or turn,
## CMF-3), each hop must end at the next place in the places file's order with
## that station the one A would use, and a screenshot `<step id>_<station>.png`
## is saved at each. A screenshot that cannot be taken is noted and never fails
## the step. Whether hopping round the base is comfortable stays human-checked.

const CHECK: String = "base_hops"
const PROFILE_FILE: String = "user://meltdown_acceptance_base_hops_profile.json"
const FITTING_FILE: String = "user://meltdown_acceptance_base_hops_fitting.json"
const ROOM_CHECK: GDScript = preload("res://acceptance/checks/hub_room_check.gd")
const LAYOUT_CHECK: GDScript = preload("res://acceptance/checks/base_layout_check.gd")
## Frames one hop may take: both fades and a margin.
const HOP_FRAMES_MAX: int = 400


static func judges() -> Dictionary[String, Callable]:
	return {CHECK: _judge}


static func _judge(step: AcceptanceStep, runner: AcceptanceRunner, measurements: Dictionary) -> Array:
	if not runner.flown():
		return [AcceptanceReport.RESULT_FAIL, "no replay was flown"]
	var main: Node = runner.main
	var level_start: LevelStart = main.get("level_start") as LevelStart
	var hub: HubWiring = main.get("hub") as HubWiring
	if level_start == null or hub == null or level_start.run == null or not level_start.run.active():
		return [AcceptanceReport.RESULT_FAIL, "the scene flies no run"]
	_remove_scratch()
	level_start.run.store = ProfileStore.new(PROFILE_FILE)
	level_start.run.ship.fittings = FittingStore.new(FITTING_FILE)
	var verdict: Array = ROOM_CHECK.judge_open_room(main, hub, measurements)
	if verdict[0] == AcceptanceReport.RESULT_PASS:
		var arrival: String = ROOM_CHECK.wait_for_arrival(main, hub)
		if arrival != "":
			verdict = [AcceptanceReport.RESULT_FAIL, arrival]
	if verdict[0] == AcceptanceReport.RESULT_PASS:
		verdict = judge_hops(main, hub, measurements, func(id: String) -> String:
			return LAYOUT_CHECK._screenshot(runner, "%s_%s" % [step.id, id]))
	if hub.is_open():
		hub.close()
	_remove_scratch()
	return verdict


## Hops right through every place and back to the first, with the stick as
## the pilot pushes it; `shoot` takes station id's picture. [result, message].
static func judge_hops(main: Node, hub: HubWiring, measurements: Dictionary, shoot: Callable) -> Array:
	if hub.hop == null or hub.stations == null:
		return [AcceptanceReport.RESULT_FAIL, "the base has no places to hop between"]
	var order: Array[String] = hub.hop.places.order()
	if hub.stations.ids != order:
		return [AcceptanceReport.RESULT_FAIL, "the stick steps %s, the places are %s" % [hub.stations.ids, order]]
	if hub.hop.places.stand != null:
		order.append(hub.hop.places.stand.id)  # The stop after the last station (#3004).
	var visited: Array[String] = [hub.stations.chosen_id()]
	var shots: Dictionary = {visited[0]: shoot.call(visited[0])}
	for i: int in order.size():
		var problem: String = _hop_right(main, hub)
		var id: String = hub.stations.chosen_id()
		if problem == "" and (hub.hop.at != hub.hop.places.index_of(id) or id != order[(i + 1) % order.size()]):
			problem = "hop %d ended at place %d choosing %s, expected %s" % [i + 1, hub.hop.at, id, order[(i + 1) % order.size()]]
		if problem != "":
			measurements["visited"] = visited
			return [AcceptanceReport.RESULT_FAIL, problem]
		visited.append(id)
		if not shots.has(id):
			shots[id] = shoot.call(id)
	measurements["visited"] = visited
	measurements["screenshots"] = shots
	return [AcceptanceReport.RESULT_PASS, "hopped %s, each under a full cover" % " > ".join(visited)]


## One push of the stick right and its release, then frames until the hop is
## in; "" or what went wrong. The room's view may change only under a full cover.
static func _hop_right(main: Node, hub: HubWiring) -> String:
	var stick: Dictionary = ControllerSampler.idle_values()
	stick[AimHand.stick_name(hub.aiming.hand())] = Vector2(1.0, 0.0)
	main.call("apply_controls", stick)
	main.call("advance_frame", ROOM_CHECK.FRAME)
	var seen: Transform3D = hub.room.transform
	for frame: int in HOP_FRAMES_MAX:
		ROOM_CHECK._frame(main, {})
		if not hub.room.transform.is_equal_approx(seen) and ROOM_CHECK.room_fade(hub.launching) < 1.0:
			return "the view moved under a cover of %.2f" % ROOM_CHECK.room_fade(hub.launching)
		seen = hub.room.transform
		if not hub.hop.hopping() and ROOM_CHECK.room_fade(hub.launching) <= 0.0:
			return ""
	return "a hop took over %d frames" % HOP_FRAMES_MAX


static func _remove_scratch() -> void:
	for path: String in [PROFILE_FILE, FITTING_FILE]:
		for each: String in [path, SafeFileWrite.temp_path(path)]:
			if FileAccess.file_exists(each):
				DirAccess.remove_absolute(each)
