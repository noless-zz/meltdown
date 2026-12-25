extends RefCounted

## The `tavern_place` check (#3004; CRW-5, CMF-3, CMF-8, decision record 0005).
## In `suites/m6/base.json`, on preset 1:
##
##     {"id": "tavern_place", "run": 12345, "preset": 1, "replay": "res://...craft_and_fit_idle.replay",
##      "profile": "res://acceptance/fittings/hub_boards_profile.json",
##      "checks": ["no_script_errors", "tavern_place"]}
##
## With the aiming hand's stick the pilot hops round the stations to the place in
## the tavern (`HubStand`), each hop's view moving only under a full cover
## (`base_hops`). From there he points at a miner in front of him, whose own
## story must show and read (`tavern_story_check.gd`); it is saved as
## `<step id>_sign.png`. The hand is lowered, the story goes, and one more push of
## the stick must bring him back to a station's place. How the hall looks from
## there stays a headset check.

const CHECK: String = "tavern_place"
const PROFILE_FILE: String = "user://meltdown_acceptance_tavern_place_profile.json"
const FITTING_FILE: String = "user://meltdown_acceptance_tavern_place_fitting.json"
const HOPS: GDScript = preload("res://acceptance/checks/base_hops_check.gd")
const STORY: GDScript = preload("res://acceptance/checks/tavern_story_check.gd")
## How far off straight ahead the miner may be, so he is in the picture.
const AHEAD_DEG: float = 30.0


static func judges() -> Dictionary[String, Callable]:
	return {CHECK: _judge}


static func frame_work() -> Dictionary[String, Callable]:
	return {CHECK: _start}


static func _start(step: AcceptanceStep, runner: AcceptanceRunner, frames: AcceptanceFrameHook) -> void:
	var base: AcceptanceDrawnBase = AcceptanceDrawnBase.open(CHECK, runner, frames, PROFILE_FILE, FITTING_FILE)
	frames.on_end(func() -> void:
		if base.hub != null:
			AimHand.clear_scripted(base.hub.aiming.rig))
	base.run(frames, [_hop_in.bind(base), _point.bind(base), STORY._shoot.bind(base, step.id), STORY._lower.bind(base), _hop_out.bind(base)])


static func _judge(_step: AcceptanceStep, runner: AcceptanceRunner, measurements: Dictionary) -> Array:
	return AcceptanceDrawnBase.judge(CHECK, runner, measurements)


static func _hop_in(base: AcceptanceDrawnBase) -> String:
	var hub: HubWiring = base.hub
	if hub.stories == null or hub.hop == null or hub.hop.places.stand == null:
		return "the base has no place in the tavern"
	STORY._aim_up(hub)
	var hops: int = 0
	while not hub.stations.at_stand:
		if hops > hub.stations.ids.size():
			return "%d pushes of the stick did not reach the tavern" % hops
		var problem: String = HOPS._hop_right(base.runner.main, hub)
		if problem != "":
			return problem
		hops += 1
	base.measured["hops"] = hops
	var eye: Transform3D = hub.hop.places.stand.eye()
	return "" if hub.room.pilot_eye.is_equal_approx(eye) else "the pilot stands at %s, not at %s" % [hub.room.pilot_eye, eye]


static func _point(base: AcceptanceDrawnBase) -> String:
	var hub: HubWiring = base.hub
	var eye: Transform3D = hub.room.pilot_eye
	var hand: Vector3 = eye * Vector3(0.2, -0.4, -0.3)
	var reach: float = HubStoryLook.load_file().point_reach_m
	for i: int in hub.room.crowd.shown():
		var chest: Vector3 = hub.stories.finder.chest(i)
		var aside: float = (-eye.basis.z).angle_to((chest - eye.origin) * Vector3(1.0, 0.0, 1.0))
		if aside <= deg_to_rad(AHEAD_DEG) and hub.stories.finder.pointed(hand, chest - hand, eye.origin, reach) == i:
			AimHand.script_pose(hub.aiming.rig, hub.aiming.hand(), hub.room.transform * AcceptanceAimProbe.aim(hand, chest), true)
			return STORY._rest(base, i)
	return "no miner ahead can be pointed at from the place in the tavern"


static func _hop_out(base: AcceptanceDrawnBase) -> String:
	var problem: String = HOPS._hop_right(base.runner.main, base.hub)
	if problem != "":
		return problem
	return "" if not base.hub.stations.at_stand and base.hub.hop.at == 0 else "the stick did not lead back to the first station"
