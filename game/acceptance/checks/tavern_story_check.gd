extends RefCounted

## The `tavern_story_point` and `tavern_story_walk` checks (#2939; CRW-5, CMF-3,
## CMF-8, decision record 0005), lane-b's file under `acceptance/checks/`. In
## `suites/m6/base.json`:
##
##     {"id": "tavern_story_point", "run": 12345, "preset": 1, "replay": "res://...craft_and_fit_idle.replay",
##      "profile": "res://acceptance/fittings/hub_boards_profile.json",
##      "checks": ["no_script_errors", "tavern_story_point"]}
##
## and the same with `tavern_story_walk` on preset 3. The first stands at the
## Crew station's place, the one preset 1 hops to inside the tavern, and
## points the aiming hand at a miner; the second walks in with the sticks and
## stops by one, the hand pointing at nothing. Each must show that miner's story
## and no other words, at #1359's least letters, and the view must stay where
## the pilot has it. The sign is saved as `<step id>_sign.png` from his eye and
## must not be one flat colour (`AcceptanceBoardShot`); then the hand is lowered,
## or the pilot walks off, and the sign must go. How well it reads and whether it
## is ever in the way stays a headset check.

const POINT_CHECK: String = "tavern_story_point"
const WALK_CHECK: String = "tavern_story_walk"
const PROFILE_FILE: String = "user://meltdown_acceptance_tavern_story_profile.json"
const FITTING_FILE: String = "user://meltdown_acceptance_tavern_story_fitting.json"
const WALK: GDScript = preload("res://acceptance/checks/base_walk_check.gd")
const LAYOUT_CHECK: GDScript = preload("res://acceptance/checks/base_layout_check.gd")
const HOPS: GDScript = preload("res://acceptance/checks/base_hops_check.gd")
const PLACE: String = "crew"
## The way in (plan), ending an arm's length from a miner at a table, and the way off.
const DOORWAY: Vector2 = Vector2(-3.55, 0.65)
const BY_A_MINER: Vector2 = Vector2(-4.1, 0.25)
## Longer than a miner must be pointed at or stood by.
const REST_FRAMES: int = 72
const FOV_DEG: float = 50.0


static func judges() -> Dictionary[String, Callable]:
	return {POINT_CHECK: _judge.bind(POINT_CHECK), WALK_CHECK: _judge.bind(WALK_CHECK)}


static func frame_work() -> Dictionary[String, Callable]:
	return {POINT_CHECK: _start.bind(POINT_CHECK), WALK_CHECK: _start.bind(WALK_CHECK)}


static func _start(step: AcceptanceStep, runner: AcceptanceRunner, frames: AcceptanceFrameHook, check: String) -> void:
	var base: AcceptanceDrawnBase = AcceptanceDrawnBase.open(check, runner, frames, PROFILE_FILE, FITTING_FILE)
	frames.on_end(func() -> void:
		if base.hub != null:
			AimHand.clear_scripted(base.hub.aiming.rig))
	var pointing: bool = check == POINT_CHECK
	base.run(frames, [(_point if pointing else _walk_up).bind(base), _shoot.bind(base, step.id), (_lower if pointing else _walk_off).bind(base)])


static func _judge(_step: AcceptanceStep, runner: AcceptanceRunner, measurements: Dictionary, check: String) -> Array:
	return AcceptanceDrawnBase.judge(check, runner, measurements)


## Hops to the place in the tavern and points from there at the first miner who can be pointed at from there.
static func _point(base: AcceptanceDrawnBase) -> String:
	var hub: HubWiring = base.hub
	if hub.stories == null or hub.hop == null:
		return "the base tells no stories"
	for i: int in hub.stations.ids.size():
		var hopped: String = "" if hub.stations.highlighted_id() == PLACE else HOPS._hop_right(base.runner.main, hub)
		if hopped != "":
			return hopped
	if hub.hop.walking or hub.stations.highlighted_id() != PLACE:
		return "the pilot stands at %s, walking %s, not at the fixed place %s" % [hub.stations.highlighted_id(), hub.hop.walking, PLACE]
	var eye: Vector3 = hub.room.pilot_eye.origin
	var hand: Vector3 = hub.room.pilot_eye * Vector3(0.2, -0.4, -0.3)
	for i: int in hub.room.crowd.shown():
		var at: Vector2 = hub.room.crowd.spots[i]
		var aim: Transform3D = AcceptanceAimProbe.aim(hand, Vector3(at.x, 0.0, at.y))
		if hub.stories.finder.pointed(hand, -aim.basis.z, eye, HubStoryLook.load_file().point_reach_m) == i:
			AimHand.script_pose(hub.aiming.rig, hub.aiming.hand(), hub.room.transform * aim, true)
			return _rest(base, i)
	return "no miner can be pointed at from the place in the tavern"


static func _walk_up(base: AcceptanceDrawnBase) -> String:
	var hub: HubWiring = base.hub
	if hub.stories == null or hub.hop == null or hub.hop.walk == null:
		return "the base tells no stories or has no walk"
	_aim_up(hub)
	for point: Vector2 in [DOORWAY, BY_A_MINER]:
		var problem: String = WALK._walk_to(base.runner.main, hub, point)
		if problem != "":
			return "walking to %s: %s" % [point, problem]
	var nearest: int = 0
	for i: int in hub.room.crowd.shown():
		if hub.room.crowd.spots[i].distance_to(BY_A_MINER) < hub.room.crowd.spots[nearest].distance_to(BY_A_MINER):
			nearest = i
	return _rest(base, nearest)


## Rests until miner `i`'s story must show; what is wrong with it, or "".
static func _rest(base: AcceptanceDrawnBase, i: int) -> String:
	var hub: HubWiring = base.hub
	var before: Transform3D = hub.hop.eye()
	_frames(base, REST_FRAMES)
	var profile: Profile = hub.run.profile
	var expected: String = CrewStories.shipped(hub.run.roles).of_crew(profile)[i]
	var sign: HubStorySign = hub.stories.sign
	base.measured["miner"] = i
	base.measured["words"] = sign.words()
	if expected == "" or hub.stories.shown != i or sign.words() != expected:
		return "miner %d's story is \"%s\"; the sign shows \"%s\" of miner %d" % [i, expected, sign.words(), hub.stories.shown]
	if hub.hop.eye() != before:
		return "the view moved from %s to %s as the story showed" % [before, hub.hop.eye()]
	var screen: Dictionary = HubScreenLook.load_file()
	var sizes: Array[Dictionary] = HubScreenMeasure.label_sizes(sign, hub.room, screen["cap_height_ratio"],
		screen["vertical_fov_deg"], screen["eye_height_px"])
	if sizes.size() != 1:
		return "the sign shows %d labels" % sizes.size()
	base.measured["text_deg"] = snappedf(sizes[0]["deg"], 0.01)
	base.measured["distance_m"] = snappedf(sizes[0]["distance_m"], 0.01)
	if float(sizes[0]["deg"]) < float(screen["min_text_deg"]) or float(sizes[0]["px"]) < float(screen["min_text_px"]):
		return "the story reads %.2f° and %.1f px" % [sizes[0]["deg"], sizes[0]["px"]]
	base.summary = "miner %d tells \"%s\", letters %.2f° at %.1f m" % [i, sign.words(), sizes[0]["deg"], sizes[0]["distance_m"]]
	return ""


static func _shoot(base: AcceptanceDrawnBase, step_id: String) -> String:
	var sign: HubStorySign = base.hub.stories.sign
	if not sign.visible:
		return "the story went while the hand and the pilot kept still"
	return base.note_shot("sign", AcceptanceBoardShot.take(base.runner, base.hub.room,
		base.runner.screenshots.dir.path_join(LAYOUT_CHECK.SHOT_FOLDER).path_join("%s_sign.png" % step_id),
		base.hub.room.pilot_eye.origin, sign, sign.size_m, sign.label(), FOV_DEG))


static func _lower(base: AcceptanceDrawnBase) -> String:
	_aim_up(base.hub)
	_frames(base, 1)
	return "" if not base.hub.stories.sign.visible else "the story stays with the hand turned away"


static func _walk_off(base: AcceptanceDrawnBase) -> String:
	var problem: String = WALK._walk_to(base.runner.main, base.hub, DOORWAY)
	if problem != "":
		return "walking off: %s" % problem
	return "" if not base.hub.stories.sign.visible else "the story stays after the pilot walked off"


## The aiming hand points straight up, at nobody; in a headset session too.
static func _aim_up(hub: HubWiring) -> void:
	AimHand.script_pose(hub.aiming.rig, hub.aiming.hand(), AcceptanceAimProbe.aim(
		hub.room.transform * hub.room.pilot_eye.origin, hub.room.transform * (hub.room.pilot_eye.origin + Vector3.UP)), true)


static func _frames(base: AcceptanceDrawnBase, count: int) -> void:
	for i: int in count:
		base.runner.main.call("apply_controls", ControllerSampler.idle_values())
		base.runner.main.call("advance_frame", AcceptanceBaseWalk.FRAME)
