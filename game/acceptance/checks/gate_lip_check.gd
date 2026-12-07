extends RefCounted

## The `gate_lip` check (#1849, GFX-2, ARC-1, ARC-3, decision record 0005),
## lane-c's file under `acceptance/checks/`. Looking down into a gate, the
## owner saw through the frame's lip into the next room: the band's outer side
## had no face where the space behind the opening is wider than the opening.
##
## At the end of the step's replay this check picks one gate of the level shown
## (`pick_gate`): a doorway in a side wall whose frame has such an outer side,
## or else the first framed doorway. It draws it twice from above, looking
## down into it, once from the room the wall belongs to (`room_side`) and once
## from the space behind it (`far_side`), and saves the pictures under `m6/` as
## `<step>_room_side.png` and `<step>_far_side.png`. It passes when both are
## drawn and saved. Whether the lip looks closed is read from the pictures
## and on the headset; that no band has an open side is held by the unit tests
## (`test_level_frame_sides.gd`). The camera, the headlight and the culling
## are put back; the step's pinned hash holds the simulation (ARC-1).

const CHECK: String = "gate_lip"
const CENTRES_SCRIPT: String = "res://acceptance/checks/wall_centres_check.gd"
const SHOT_FOLDER: String = "m6"
const SIDES: Array[String] = ["room_side", "far_side"]
## How far out from the wall, and how far above the gate's middle, the camera
## is put before it is pulled inside the space it looks from.
const OUT_M: float = 2.5
const ABOVE_M: float = 1.5
## How far the camera keeps from any wall of the box it stands in.
const CLEAR_M: float = 0.3


static func judges() -> Dictionary[String, Callable]:
	return {CHECK: _judge}


static func _judge(step: AcceptanceStep, runner: AcceptanceRunner, measurements: Dictionary) -> Array:
	var centres: GDScript = load(CENTRES_SCRIPT) as GDScript
	var main: Node = runner.main if runner != null else null
	var scene: Dictionary = centres.call("shown_level", main)
	if scene.is_empty() or scene["view"] == null:
		return [AcceptanceReport.RESULT_FAIL, "the main scene shows no generated or file level"]
	var root: Node3D = scene["root"]
	var gate: Dictionary = pick_gate(scene["union"], LevelLips.DEPTH_M, LevelLips.WIDTH_M)
	if gate.is_empty():
		return [AcceptanceReport.RESULT_FAIL, "the level has no framed doorway in a side wall"]
	measurements["gate"] = {"box": gate["box"], "centre": str(gate["centre"]), "outer_sides": gate["outer_sides"]}
	var named: String = "gate of box %d at %s (%d outer side quads)" % [gate["box"], gate["centre"], gate["outer_sides"]]
	var camera: Camera3D = root.get_viewport().get_camera_3d() if root.is_inside_tree() else null
	if camera == null:
		return [AcceptanceReport.RESULT_FAIL, "the scene has no camera"]
	if DisplayServer.get_name() == "headless":
		return [AcceptanceReport.RESULT_SKIPPED, "headless display: nothing is drawn; %s" % named]
	var lamp: Headlight = main.find_child(Headlight.NODE_NAME, true, false) as Headlight
	var shots: Dictionary = _draw(runner, scene, camera, lamp, gate["poses"])
	if shots.has("skipped"):
		return AcceptanceEyeImage.missing_verdict(step, str(shots["skipped"]))
	var folder: String = runner.screenshots.dir.path_join(SHOT_FOLDER)
	var saved: PackedStringArray = []
	for side: String in SIDES:
		var path: String = _save(shots[side], folder, "%s_%s.png" % [step.id, side])
		measurements[side] = path
		if path.begins_with("not saved"):
			return [AcceptanceReport.RESULT_FAIL, path]
		saved.append(path.get_file())
	return [AcceptanceReport.RESULT_PASS, "%s drawn from above: %s" % [named, ", ".join(saved)]]


## The gate to draw, in the level's space: {"box", "centre", "normal" (into
## the box), "outer_sides", "poses": {"room_side", "far_side"} as camera
## transforms}, or empty when no side wall has a framed doorway. A gate with
## an outer side is taken first, as that is where the lip was open.
static func pick_gate(union: BoxUnion, depth: float, width: float) -> Dictionary:
	var first: Dictionary = {}
	for index: int in union.boxes.size():
		var box: BoxBounds = union.boxes[index]
		for axis: int in [0, 2]:
			for facing: float in [1.0, -1.0]:
				var plane: float = box.min_corner[axis] if facing > 0.0 else box.max_corner[axis]
				var gate: Dictionary = _gate_on_face(union, index, axis, plane, facing, depth, width)
				if gate.is_empty():
					continue
				if int(gate["outer_sides"]) > 0:
					return gate
				if first.is_empty():
					first = gate
	return first


static func _gate_on_face(union: BoxUnion, index: int, axis: int, plane: float, facing: float,
		depth: float, width: float) -> Dictionary:
	var frames: Array[Dictionary] = LevelFrames.face_frame(union, index, axis, plane, facing, depth, width)
	if frames.is_empty():
		return {}
	var holes: Array[Rect2] = LevelFaces.face_cells(union, index, axis, plane)["holes"]
	var u: int = (axis + 1) % 3
	var v: int = (axis + 2) % 3
	var box: BoxBounds = union.boxes[index]
	var face: Rect2 = Rect2(box.min_corner[u], box.min_corner[v], box.max_corner[u] - box.min_corner[u],
			box.max_corner[v] - box.min_corner[v])
	# A doorway: a hole with wall all round it, so its frame runs all round.
	var hole: Rect2 = Rect2()
	for found: Rect2 in holes:
		if not hole.has_area() and face.grow(-0.01).encloses(found):
			hole = found
	if not hole.has_area():
		return {}
	var centre: Vector3 = Vector3.ZERO
	centre[axis] = plane
	centre[u] = hole.get_center().x
	centre[v] = hole.get_center().y
	var outer: int = 0
	for quad: Dictionary in frames:
		var middle: Vector3 = ((quad["min"] as Vector3) + (quad["max"] as Vector3)) * 0.5
		if int(quad["axis"]) != axis and (centre - middle).dot(quad["normal"]) < 0.0:
			outer += 1
	var normal: Vector3 = Vector3.ZERO
	normal[axis] = facing
	var half_height: float = hole.size.x * 0.5 if u == 1 else hole.size.y * 0.5
	var lift: Vector3 = Vector3.UP * (half_height + ABOVE_M)
	var poses: Dictionary = {
		"room_side": _pose(union, index, centre + normal * OUT_M + lift, centre),
		"far_side": _pose(union, _box_behind(union, index, axis, plane, centre), centre - normal * OUT_M + lift, centre),
	}
	return {"box": index, "centre": centre, "normal": normal, "outer_sides": outer, "poses": poses}


## The box crossing the face's plane at the gate's middle, the space behind it.
static func _box_behind(union: BoxUnion, index: int, axis: int, plane: float, centre: Vector3) -> int:
	for other: int in union.boxes.size():
		var box: BoxBounds = union.boxes[other]
		if other != index and box.min_corner[axis] < plane and plane < box.max_corner[axis] \
				and AABB(box.min_corner, box.max_corner - box.min_corner).has_point(centre):
			return other
	return index


## A camera at `wanted`, or pulled inside box `fallback` when no box holds
## it clear of its walls, looking at `target`.
static func _pose(union: BoxUnion, fallback: int, wanted: Vector3, target: Vector3) -> Transform3D:
	var eye: Vector3 = wanted
	var held: bool = false
	for box: BoxBounds in union.boxes:
		var inner: AABB = AABB(box.min_corner, box.max_corner - box.min_corner).grow(-CLEAR_M)
		held = held or (inner.size.x > 0.0 and inner.size.y > 0.0 and inner.size.z > 0.0 and inner.has_point(wanted))
	if not held:
		var own: BoxBounds = union.boxes[fallback]
		var low: Vector3 = own.min_corner + Vector3.ONE * CLEAR_M
		var high: Vector3 = own.max_corner - Vector3.ONE * CLEAR_M
		eye = wanted.clamp(low.min(high), high.max(low))
	if (target - eye).cross(Vector3.UP).length() < 1e-3:
		eye += Vector3(0.0, 0.0, 0.01)
	return Transform3D(Basis.IDENTITY, eye).looking_at(target, Vector3.UP)


## Each side drawn: {"<side>": Image}, or {"skipped": why}.
static func _draw(runner: AcceptanceRunner, scene: Dictionary, camera: Camera3D, lamp: Headlight,
		poses: Dictionary) -> Dictionary:
	var root: Node3D = scene["root"]
	var view: LevelView = scene["view"]
	var kept_camera: Transform3D = camera.global_transform
	var shots: Dictionary = {}
	for side: String in SIDES:
		var to_level: Transform3D = poses[side]
		var global_pose: Transform3D = root.global_transform * to_level
		view.cull(to_level.origin, to_level.basis)
		RenderingServer.camera_set_transform(camera.get_camera_rid(), global_pose)
		AcceptanceEyeImage.pose_mirror(camera, global_pose)  # The eye mirror sees the same pose (#1935).
		if lamp != null:
			RenderingServer.instance_set_transform(lamp.get_instance(), global_pose.translated_local(Vector3(0.0, -0.25, 0.0)))
		RenderingServer.force_draw(true, 0.0)
		var got: Variant = runner.screenshots.grab.call() if runner.screenshots.grab.is_valid() else "nothing to take it with"
		var missing: String = AcceptanceEyeImage.missing_reason(got)
		if missing != "":
			shots = {"skipped": "no image to save: %s" % missing}
			break
		shots[side] = got
	if lamp != null:
		RenderingServer.instance_set_transform(lamp.get_instance(), lamp.global_transform)
	RenderingServer.camera_set_transform(camera.get_camera_rid(), kept_camera)
	AcceptanceEyeImage.pose_mirror(camera, kept_camera)  # The eye mirror sees the same pose (#1935).
	var back: Transform3D = root.global_transform.affine_inverse() * kept_camera
	view.cull(back.origin, back.basis)
	return shots


static func _save(image: Image, folder: String, file_name: String) -> String:
	DirAccess.make_dir_recursive_absolute(folder)
	var path: String = folder.path_join(file_name)
	var error: Error = image.save_png(path)
	return path if error == OK else "not saved: cannot write %s: %s" % [path, error_string(error)]
