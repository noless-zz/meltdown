extends RefCounted

## The `hazards_look` check (#2605, the pictures of #2564; RUN-4, GFX-2, DEV-6,
## DEV-7, decision record 0005). In `suites/m6/hazards.json`:
##
##     {"id": "hazards_look", "seed": 29,
##      "replay": "res://acceptance/replays/hazards_look.replay",
##      "checks": ["final_hash", "level_hash", "no_script_errors", "hazards_look"]}
##
## The replay ends with a cave-in, a blast door, a fire and a cave-in slab down
## in the mine, on seed 29, the first suite seed with a slab (#2714).
## Every fallen or burning hazard must be drawn in its built shape (a heap of
## rocks that fills its sphere, #2713; a door's panel, frame, ribs and stripes; a
## fire's cards and bed; a slab's rocks filling its box with no hole the ship
## could take, #2714), and there must be one of each. Then the renderer's camera and the headlight are
## posed in front of the first of each kind (`AcceptanceHazardPose`), and
## `<step id>_cave_in.png`, `_blast_door.png`, `_fire.png` and `_cave_in_slab.png`
## are saved. No
## node moves; what is shown for the draw is put back, and the step's pinned
## hash holds the simulation (ARC-1). The shapes are judged headless too, where
## the pictures are listed as skipped. Whether a hazard reads at a glance stays
## the headset's `fire_debris` check.

const CHECK: String = "hazards_look"
## As the ship's lamp sits below the pilot's eye, so shadows show.
const LAMP_DROP_M: float = 0.25
## Particles asked to move on do so one draw later, and the eye mirror copies
## the draw before it, so the picture is of the last of these.
const DRAWS: int = 3
const FIRE_SECONDS: float = 1.5


static func judges() -> Dictionary[String, Callable]:
	return {CHECK: _judge}


static func _judge(_step: AcceptanceStep, runner: AcceptanceRunner, measurements: Dictionary) -> Array:
	var wiring: MeltdownWiring = runner.main.get("meltdown") if runner.main != null else null
	if wiring == null or wiring.debris_view == null:
		return [AcceptanceReport.RESULT_FAIL, "the main scene shows no meltdown debris"]
	var level: LevelView = runner.main.get_node_or_null(LevelView.NODE_NAME) as LevelView
	if level == null or level.guide_lights.union == null:
		return [AcceptanceReport.RESULT_FAIL, "the main scene shows no generated level"]
	var verdict: Array = judge_view(wiring.debris_view, measurements)
	if verdict[0] != AcceptanceReport.RESULT_PASS:
		return verdict
	var posed: Dictionary[String, int] = first_of_each(wiring.debris_view)
	for kind: String in posed:
		var pose: Variant = pose_for(wiring.debris_view, posed[kind], level.guide_lights.union)
		if pose == null:
			return [AcceptanceReport.RESULT_FAIL, "no place in the mine shows the %s, debris %d" % [kind, posed[kind]]]
		var shot: Dictionary = _draw(runner, level, wiring.debris_view.entry(posed[kind]), pose, kind)
		measurements[kind + "_picture"] = shot.get("path", "skipped: %s" % shot.get("skipped", ""))
	return verdict


## [result, message] for what `view` draws, adding the counts to `measurements`.
static func judge_view(view: DebrisView, measurements: Dictionary) -> Array:
	var counts: Dictionary[String, int] = {}
	for index: int in view.entry_count():
		if not _is_down(view, index):
			continue
		var kind: String = _kind(view, index)
		var problem: String = AcceptanceHazardPose.parts_problem(kind, view.entry_parts(index))
		if problem == "" and kind == AcceptanceHazardPose.CAVE_IN:
			problem = AcceptanceHazardPose.heap_problem(view.entry(index).mesh, Basis.from_euler(view.entry(index).rotation))
		if problem == "" and kind == AcceptanceHazardPose.CAVE_IN_SLAB:
			problem = AcceptanceHazardPose.slab_problem(view.entry(index).mesh, view.entry_size(index),
				ShipState.new().radius)
		if problem != "":
			return [AcceptanceReport.RESULT_FAIL, "the %s, debris %d, %s" % [kind, index, problem]]
		counts[kind] = int(counts.get(kind, 0)) + 1
	for kind: String in AcceptanceHazardPose.KINDS:
		measurements[kind + "_count"] = int(counts.get(kind, 0))
		if not counts.has(kind):
			return [AcceptanceReport.RESULT_FAIL, "no %s is down at the end of the step" % kind]
	return [AcceptanceReport.RESULT_PASS, "%d cave-ins as rocks, %d blast doors as framed doors, %d fires as flames, %d cave-in slabs as rock" % [
		counts[AcceptanceHazardPose.CAVE_IN], counts[AcceptanceHazardPose.BLAST_DOOR], counts[AcceptanceHazardPose.FIRE],
		counts[AcceptanceHazardPose.CAVE_IN_SLAB]]]


## The first hazard down of each kind `view` draws, in the order of `KINDS`.
static func first_of_each(view: DebrisView) -> Dictionary[String, int]:
	var found: Dictionary[String, int] = {}
	for kind: String in AcceptanceHazardPose.KINDS:
		for index: int in view.entry_count():
			if _is_down(view, index) and _kind(view, index) == kind:
				found[kind] = index
				break
	return found


## The eye's pose for entry `index` of `view` in the level `union`, or null.
static func pose_for(view: DebrisView, index: int, union: BoxUnion) -> Variant:
	var blockers: Array[Vector4] = []
	for other: int in view.entry_count():
		if other != index and view.entry_state(other) == DebrisView.EntryState.SOLID:
			var at: Vector3 = view.entry(other).position
			blockers.append(Vector4(at.x, at.y, at.z, _reach(view, other)))
	var thin: int = view.entry_size(index).min_axis_index() if view.entry_is_box(index) else -1
	return AcceptanceHazardPose.eye_pose(union, view.entry(index).position, _reach(view, index), thin, blockers)


static func _is_down(view: DebrisView, index: int) -> bool:
	var state: DebrisView.EntryState = view.entry_state(index)
	return state == DebrisView.EntryState.SOLID or state == DebrisView.EntryState.BURNING


static func _kind(view: DebrisView, index: int) -> String:
	return AcceptanceHazardPose.kind_of(view.entry_is_box(index), view.entry_is_fire(index), view.entry_is_cavein(index))


## Half the widest side of entry `index`, metres.
static func _reach(view: DebrisView, index: int) -> float:
	var size: Vector3 = view.entry_size(index)
	return maxf(view.entry_radius(index), size[size.max_axis_index()] * 0.5)


## Draws `entry` from `pose` (the level's space) and saves it as `shot_name`;
## returns the screenshot's entry. Everything is put back.
static func _draw(runner: AcceptanceRunner, level: LevelView, entry: MeshInstance3D, pose: Transform3D,
		shot_name: String) -> Dictionary:
	var camera: Camera3D = level.get_viewport().get_camera_3d() if level.is_inside_tree() else null
	if camera == null or not AcceptanceFrameHook.draws_here():
		return runner.screenshots.take_named(shot_name, false)
	var lamp: Headlight = runner.main.find_child(Headlight.NODE_NAME, true, false) as Headlight
	var eye: Transform3D = level.global_transform * pose
	var kept_camera: Transform3D = camera.global_transform
	var kept_visible: bool = entry.visible
	var quads: Array[MeshInstance3D] = AcceptanceWallView.vignettes(runner.main)
	AcceptanceWallView.hide_vignettes(quads, true)
	level.cull(pose.origin, pose.basis)
	entry.visible = true  # Hidden with its box while the ship is elsewhere (#1382).
	for particles: GPUParticles3D in [DebrisEffects.flames_of(entry), DebrisEffects.embers_of(entry)]:
		if particles != null:
			particles.request_particles_process(FIRE_SECONDS)
	RenderingServer.camera_set_transform(camera.get_camera_rid(), eye)
	AcceptanceEyeImage.pose_mirror(camera, eye)
	if lamp != null:
		RenderingServer.instance_set_visible(lamp.get_instance(), true)
		RenderingServer.instance_set_transform(lamp.get_instance(), eye.translated_local(Vector3(0.0, -LAMP_DROP_M, 0.0)))
	for draw: int in DRAWS:
		RenderingServer.force_draw(true, 0.0)
	var shot: Dictionary = runner.screenshots.take_named(shot_name, true)
	if lamp != null:
		RenderingServer.instance_set_visible(lamp.get_instance(), lamp.is_visible_in_tree())
		RenderingServer.instance_set_transform(lamp.get_instance(), lamp.global_transform)
	RenderingServer.camera_set_transform(camera.get_camera_rid(), kept_camera)
	AcceptanceEyeImage.pose_mirror(camera, kept_camera)
	entry.visible = kept_visible
	AcceptanceWallView.hide_vignettes(quads, false)
	var back: Transform3D = level.global_transform.affine_inverse() * kept_camera
	level.cull(back.origin, back.basis)
	return shot
