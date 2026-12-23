extends RefCounted

## The `tavern_stride` check (#2836; CRW-2, DEV-6, decision record 0005), lane-b's
## file under `acceptance/checks/`. In `suites/m6/base.json`:
##
##     {"id": "tavern_stride", "run": 12345, "replay": "res://...craft_and_fit_idle.replay",
##      "checks": ["no_script_errors", "tavern_stride"]}
##
## A headless MultiMesh gives none of its instance data back, so no unit test sees
## whether a walker's stride reaches the figure drawn. Here one walker of the
## tavern's crowd is stood on the hall's open floor and drawn from his side at two
## moments of his stride, half a step apart: his feet together, then a step's
## width from each other. Both go the way of a walk (`HubTavernCrowd.advance`), and
## nothing else in the hall moves in between. They are saved as `<step id>_together.png`
## and `<step id>_apart.png`, and the step fails when the part of the picture with
## his legs is the same in both. His hands swing above that part, so arms that
## move alone do not pass.
##
## Where nothing is drawn (headless) or no picture can be read the check is
## skipped, never passed. How the stride looks stays human-checked in the headset.

const CHECK: String = "tavern_stride"
## The smallest of `tavern_crowd`'s crews in which some walk.
const COUNT: int = 60
## `HubTavernGait`'s phases: a stride is two steps, so half a step is a quarter.
const PHASES: Dictionary[String, float] = {"together": 0.0, "apart": 0.25}
## Open floor of the hall in plan, clear of the groups, pillars and barrels.
const SPOT: Vector2 = Vector2(-20.0, -2.0)
## The eye: how far to his side, and above the floor.
const SIDE_M: float = 1.8
const EYE_M: float = 0.6
const FOV_DEG: float = 60.0
## The part of the picture with his legs: metres along his way from under his hip,
## and up from the floor to below his hands.
const LEGS: Rect2 = Rect2(-0.45, 0.0, 0.9, 0.7)
## A point of that part has changed when a colour channel differs by more than this,
## and the legs have moved when at least this share of the points has.
const CHANGED_BY: float = 0.03
const LEAST_CHANGED: float = 0.1
const PROFILE_FILE: String = "user://meltdown_acceptance_tavern_stride_profile.json"
const FITTING_FILE: String = "user://meltdown_acceptance_tavern_stride_fitting.json"
const CROWD_CHECK: GDScript = preload("res://acceptance/checks/tavern_crowd_check.gd")
const LAYOUT_CHECK: GDScript = preload("res://acceptance/checks/base_layout_check.gd")


static func judges() -> Dictionary[String, Callable]:
	return {CHECK: _judge}


static func frame_work() -> Dictionary[String, Callable]:
	return {CHECK: _start}


static func _start(step: AcceptanceStep, runner: AcceptanceRunner, frames: AcceptanceFrameHook) -> void:
	var base: AcceptanceDrawnBase = AcceptanceDrawnBase.open(CHECK, runner, frames, PROFILE_FILE, FITTING_FILE)
	frames.on_end(_give_back.bind(base))
	# The legs' colours in each picture, by its name.
	var seen: Dictionary[String, PackedColorArray] = {}
	var steps: Array[Callable] = [CROWD_CHECK._hold.bind(base), _seat.bind(base)]
	for moment: String in PHASES:
		steps.append(_stride.bind(base, moment))
		steps.append(_shoot.bind(base, step.id, moment, seen))
	steps.append(_compare.bind(base, seen))
	base.run(frames, steps)


static func _judge(step: AcceptanceStep, runner: AcceptanceRunner, measurements: Dictionary) -> Array:
	var verdict: Array = AcceptanceDrawnBase.judge(CHECK, runner, measurements)
	if verdict[0] != AcceptanceReport.RESULT_PASS:
		return verdict
	var unjudged: String = AcceptanceDrawnBase.of(CHECK, runner).unjudged
	return verdict if unjudged == "" else AcceptanceEyeImage.missing_verdict(step, unjudged)


## An empty hall first: a crew of the same size would walk on from where this left it.
static func _give_back(base: AcceptanceDrawnBase) -> void:
	if base.hub != null and base.hub.room != null and base.hub.room.crowd != null:
		base.hub.room.crowd.seat([] as Array[String])
	CROWD_CHECK._give_back(base)


## Seats the crew and stands its first walker on the open floor, facing -z.
static func _seat(base: AcceptanceDrawnBase) -> String:
	var problem: String = CROWD_CHECK._seat(base, COUNT, Vector3(SPOT.x, 0.0, SPOT.y))
	if problem != "":
		return problem
	var crowd: HubTavernCrowd = base.hub.room.crowd
	crowd.advance(HubTavernWalkers.TICK_S, Vector3.ZERO)  # The first tick says who walks.
	if crowd.walkers.list.is_empty():
		return "nobody of a crew of %d walks" % COUNT
	var walker: HubTavernWalker = crowd.walkers.list[0]
	walker.at = SPOT
	walker.was_at = SPOT
	walker.yaw = 0.0
	walker.was_yaw = 0.0
	return ""


## Puts the walker at `moment` of a full stride and has the crowd draw him so, with no time gone by.
static func _stride(base: AcceptanceDrawnBase, moment: String) -> String:
	var crowd: HubTavernCrowd = base.hub.room.crowd
	var walker: HubTavernWalker = crowd.walkers.list[0]
	walker.phase = PHASES[moment]
	walker.was_phase = PHASES[moment]
	walker.pace = 1.0
	walker.was_pace = 1.0
	crowd.advance(0.0, Vector3.ZERO)
	return ""


## Draws the walker from his side, saves the picture and keeps the colours of his legs' part.
static func _shoot(base: AcceptanceDrawnBase, step_id: String, moment: String, seen: Dictionary[String, PackedColorArray]) -> String:
	var crowd: HubTavernCrowd = base.hub.room.crowd
	var camera: Camera3D = crowd.get_viewport().get_camera_3d() if crowd.is_inside_tree() else null
	if not AcceptanceFrameHook.draws_here():
		return _unjudged(base, moment, "headless display: nothing is drawn")
	if camera == null:
		return _unjudged(base, moment, "no camera draws the room")
	var walker: HubTavernWalker = crowd.walkers.list[0]
	var side: Transform3D = crowd.global_transform * crowd.transforms[walker.home] * legs_plane()
	var pose: Transform3D = Transform3D(Basis(), side * Vector3(0.0, EYE_M, SIDE_M)).looking_at(
		side * Vector3(0.0, EYE_M, 0.0))
	var saved_fov: float = camera.fov
	RenderingServer.camera_set_transform(camera.get_camera_rid(), pose)
	AcceptanceEyeImage.pose_mirror(camera, pose)
	camera.fov = FOV_DEG
	RenderingServer.force_draw(true, 0.0)
	var got: Variant = base.runner.screenshots.picture()["got"]
	if got is Image:
		seen[moment] = AcceptanceBoardPicture.colours(got as Image, AcceptanceWallView.drawn_with(camera, pose, got as Image),
			side, LEGS)
		base.measured["screenshot_%s" % moment] = AcceptanceBoardShot._save(base.runner.screenshots.dir.path_join(
			LAYOUT_CHECK.SHOT_FOLDER).path_join("%s_%s.png" % [step_id, moment]), got as Image)
	else:
		_unjudged(base, moment, str(got))
	RenderingServer.camera_set_transform(camera.get_camera_rid(), camera.global_transform)
	AcceptanceEyeImage.pose_mirror(camera, camera.global_transform)
	camera.fov = saved_fov
	return ""


## Notes that the picture of `moment` could not be taken, which is no problem of the walker's.
static func _unjudged(base: AcceptanceDrawnBase, moment: String, reason: String) -> String:
	base.unjudged = reason
	base.measured["screenshot_%s" % moment] = "skipped: %s" % reason
	return ""


static func _compare(base: AcceptanceDrawnBase, seen: Dictionary[String, PackedColorArray]) -> String:
	if base.unjudged != "":
		return ""
	var problem: String = legs_problem(seen["together"], seen["apart"], base.measured)
	base.summary = "half a step on, %d%% of the walker's legs' part of the picture has changed" % roundi(
		float(base.measured.get("legs_changed", 0.0)) * 100.0)
	return problem


## The upright plane along a walker's way, in his own space: x the way he goes (-z),
## y up, and z to his right, where the eye is.
static func legs_plane() -> Transform3D:
	return Transform3D(Basis(Vector3.FORWARD, Vector3.UP, Vector3.RIGHT), Vector3.ZERO)


## Why the legs' colours in two pictures do not show a stride, or "".
static func legs_problem(together: PackedColorArray, apart: PackedColorArray, measured: Dictionary) -> String:
	var points: int = AcceptanceBoardPicture.GRID * AcceptanceBoardPicture.GRID
	if together.size() != points or apart.size() != points:
		return "the walker's legs are not wholly in the pictures: %d and %d of %d points" % [together.size(), apart.size(), points]
	var changed: int = 0
	for i: int in points:
		var gap: Color = together[i] - apart[i]
		changed += 1 if maxf(absf(gap.r), maxf(absf(gap.g), absf(gap.b))) > CHANGED_BY else 0
	var share: float = float(changed) / float(points)
	measured["legs_changed"] = snappedf(share, 0.001)
	if share >= LEAST_CHANGED:
		return ""
	return "the walker's legs are drawn the same half a step apart: %.1f%% of their part of the picture changed, %.0f%% is the least" % [
		share * 100.0, LEAST_CHANGED * 100.0]
