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
## is saved at each, in the step after the hop so that it has its words
## (`AcceptanceDrawnBase`, #3248). A screenshot that cannot be taken is noted and never fails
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


static func frame_work() -> Dictionary[String, Callable]:
	return {CHECK: _start}


static func _start(step: AcceptanceStep, runner: AcceptanceRunner, frames: AcceptanceFrameHook) -> void:
	var base: AcceptanceDrawnBase = AcceptanceDrawnBase.begin_lost(CHECK, runner, frames, PROFILE_FILE, FITTING_FILE)
	# From the file: the base has no places before it opens, and they say how many steps there are.
	var stops: Array[String] = stops_of(HubPlaces.load_for(HubRoomSpec.load_shipped()))
	var steps: Array[Callable] = [base.lose_run]
	steps.append_array(_shown_and_taken(base, step.id, stops[0], _arrive.bind(base, stops)))
	for i: int in range(1, stops.size()):
		steps.append_array(_shown_and_taken(base, step.id, stops[i], _hop.bind(base, i, stops[i])))
	steps.append(_hop.bind(base, stops.size(), stops[0]))
	base.run(frames, steps)


static func _judge(_step: AcceptanceStep, runner: AcceptanceRunner, measurements: Dictionary) -> Array:
	return AcceptanceDrawnBase.judge(CHECK, runner, measurements)


## Where the stick stops, in order: every station, then the stand (#3004). Never empty.
static func stops_of(places: HubPlaces) -> Array[String]:
	var stops: Array[String] = places.order()
	if places.stand != null:
		stops.append(places.stand.id)
	return stops if not stops.is_empty() else ["nowhere"] as Array[String]


static func _shown_and_taken(base: AcceptanceDrawnBase, step_id: String, stop: String, show: Callable) -> Array[Callable]:
	return AcceptancePicture.show_and_take(base, LAYOUT_CHECK.SHOT_FOLDER, "%s_%s.png" % [step_id, stop],
		"screenshot_%s" % stop, show)


## Waits out the arrival fade; the stick must step the places the file has.
static func _arrive(base: AcceptanceDrawnBase, stops: Array[String]) -> String:
	var hub: HubWiring = base.hub
	var problem: String = base.arrive()
	if problem != "":
		return problem
	if hub.hop == null or hub.stations == null:
		return "the base has no places to hop between"
	if hub.stations.ids != hub.hop.places.order() or stops_of(hub.hop.places) != stops:
		return "the stick steps %s, the places are %s" % [hub.stations.ids, stops]
	base.measured["visited"] = [hub.stations.chosen_id()] as Array[String]
	return ""


## Hop number `count`, with the stick as the pilot pushes it, which must end at `expected`.
static func _hop(base: AcceptanceDrawnBase, count: int, expected: String) -> String:
	var hub: HubWiring = base.hub
	var problem: String = _hop_right(base.runner.main, hub)
	if problem != "":
		return problem
	var id: String = hub.stations.chosen_id()
	if hub.hop.at != hub.hop.places.index_of(id) or id != expected:
		return "hop %d ended at place %d choosing %s, expected %s" % [count, hub.hop.at, id, expected]
	var visited: Array[String] = base.measured["visited"]
	visited.append(id)
	base.summary = "hopped %s, each under a full cover" % " > ".join(visited)
	return ""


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
