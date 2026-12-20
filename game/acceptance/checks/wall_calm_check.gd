extends RefCounted

## The `wall_calm` check (#1715, GFX-2, CMF-1, ARC-3, ARC-4, DEV-1, DEV-7,
## decision record 0005), lane-a's file under `acceptance/checks/`. After
## minutes of fast flight the wall detail of #1645 felt close to motion
## sickness to the owner, so the detail was made calmer. He compares old and
## new side by side: at the end of the step's replay this check draws the same
## frame three ways, from two poses, and saves the pictures under `m6/`:
##
## - `before`: the wall values as #1645 shipped them (`before` in `wall_calm.json`);
## - `after`: the values in use, at rest;
## - `after_fast`: the values in use with the veins and dots dimmed as they are
##   at full speed (`WallDetailFade.amount`).
##
## The poses are `flight`, the camera where the replay left it, and `wall`, the
## middle of a whole side wall as `wall_centres` picks it. Each pose gets its
## three pictures and one of them side by side, `<step>_<pose>_side_by_side.png`.
## The `wall_calm` step names no level, so `AcceptanceWallViewTunnel` draws the
## test tunnel when it starts, whatever the step before left (#2651).
## Every run of one replay draws the same pictures (#2721): the parts that age
## by the engine's frame time, not the replay's ticks (the comfort vignette, the
## reactor's pulse, sparks, flashes, spinning pickups, particles), are held
## still for the draw by `AcceptanceWallCalmStill`, the headlight is placed in
## both poses, and each pose is drawn once before its pictures, so the first is
## not a frame the others are not.
## It passes when in the flight pose the local contrast spread (as
## `wall_centres` measures it) of `after_fast` is below `before`'s, so less
## detail streams past in fast flight, and every `after` mean stays within
## `max_mean`, so the mine stays dark. Everything is put back; the step's pinned
## hash holds the simulation (ARC-1). Off a display that draws, skipped. Whether
## the discomfort is gone stays a headset check.

const CHECK: String = "wall_calm"
const DATA_FILE: String = "res://acceptance/checks/wall_calm.json"
const CENTRES_SCRIPT: String = "res://acceptance/checks/wall_centres_check.gd"
const SHOT_FOLDER: String = "m6"
const LOOKS: Array[String] = ["before", "after", "after_fast"]
const POSES: Array[String] = ["flight", "wall"]
## A speed past any fade's end, for `after_fast`.
const FAST_MPS: float = 1000.0

## Hides (true) or shows again the vignettes it is given; tests watch it here.
static var hide_vignettes: Callable = AcceptanceWallView.hide_vignettes


static func judges() -> Dictionary[String, Callable]:
	return {CHECK: _judge}


static func _judge(step: AcceptanceStep, runner: AcceptanceRunner, measurements: Dictionary) -> Array:
	var data: Variant = load_data()
	if data is String:
		return [AcceptanceReport.RESULT_FAIL, data]
	var centres: GDScript = load(CENTRES_SCRIPT) as GDScript
	var main: Node = runner.main if runner != null else null
	var scene: Dictionary = centres.call("shown_level", main)
	if scene.is_empty():
		return [AcceptanceReport.RESULT_FAIL, "the main scene shows no level and no test tunnel"]
	var wall: Dictionary = centres.call("pick_wall", scene["union"], scene["kinds"], data["kinds"])
	var where: String = str(centres.call("wall_name", scene, wall)) if not wall.is_empty() else str(scene["name"])
	measurements["wall"] = where
	# Named first, so a step that starts on the wrong level says so headless too (#2651).
	if DisplayServer.get_name() == "headless":
		return [AcceptanceReport.RESULT_SKIPPED, "headless display: %s is not drawn" % where]
	var root: Node3D = scene["root"]
	var camera: Camera3D = root.get_viewport().get_camera_3d() if root.is_inside_tree() else null
	if camera == null:
		return [AcceptanceReport.RESULT_FAIL, "the scene has no camera"]
	var lamp: Headlight = main.find_child(Headlight.NODE_NAME, true, false) as Headlight
	var materials: Array[ShaderMaterial] = centres.call("_wall_materials", root)
	if materials.is_empty():
		return [AcceptanceReport.RESULT_FAIL, "no wall is drawn with the wall shader"]
	var poses: Dictionary = {"flight": root.global_transform.affine_inverse() * camera.global_transform}
	if not wall.is_empty():
		var eye: Vector3 = wall["centre"] + wall["normal"] * minf(float(data["distance_m"]), float(wall["depth"]) * 0.9)
		poses["wall"] = Transform3D(Basis.IDENTITY, eye).looking_at(wall["centre"], Vector3.UP)
	var shots: Dictionary = draw_looks(runner, scene, camera, lamp, materials, poses, data["before"])
	if shots.has("skipped"):
		return AcceptanceEyeImage.missing_verdict(step, str(shots["skipped"]))
	var folder: String = runner.screenshots.dir.path_join(SHOT_FOLDER)
	var lines: PackedStringArray = []
	var faults: PackedStringArray = []
	for pose: String in poses:
		var numbers: Dictionary = {}
		var images: Array[Image] = []
		for look: String in LOOKS:
			var image: Image = shots["%s_%s" % [pose, look]]
			images.append(image)
			var got: Dictionary = AcceptanceWallStats.stats(image, Rect2i(Vector2i.ZERO, image.get_size()))
			got["shot"] = _save(image, folder, "%s_%s_%s.png" % [step.id, pose, look])
			numbers[look] = got
		numbers["side_by_side"] = _save(side_by_side(images), folder, "%s_%s_side_by_side.png" % [step.id, pose])
		measurements[pose] = numbers
		lines.append("%s: spread before %.3f, after %.3f, after fast %.3f; mean before %.3f, after %.3f (max %.3f)" % [
			pose, numbers["before"]["spread"], numbers["after"]["spread"], numbers["after_fast"]["spread"],
			numbers["before"]["mean"], numbers["after"]["mean"], data["max_mean"]])
		if float(numbers["after"]["mean"]) > float(data["max_mean"]):
			faults.append("%s: the new look is too bright, mean %.3f" % [pose, numbers["after"]["mean"]])
		if pose == "flight" and float(numbers["after_fast"]["spread"]) >= float(numbers["before"]["spread"]):
			faults.append("flight: at speed the walls show as much detail as before (%.3f, before %.3f)" % [
				numbers["after_fast"]["spread"], numbers["before"]["spread"]])
	if wall.is_empty():
		lines.append("no whole side wall to pose at")
	if not faults.is_empty():
		return [AcceptanceReport.RESULT_FAIL, "%s: %s" % [where, "; ".join(faults)]]
	return [AcceptanceReport.RESULT_PASS, "%s: %s" % [where, "; ".join(lines)]]


## Every pose drawn in every look: {"<pose>_<look>": Image}, or {"skipped":
## why}. The materials' uniforms, the camera, the lamp, the culling and the
## vignette are put back, whether every picture was taken or not.
static func draw_looks(runner: AcceptanceRunner, scene: Dictionary, camera: Camera3D, lamp: Headlight,
		materials: Array[ShaderMaterial], poses: Dictionary, before: Dictionary) -> Dictionary:
	var root: Node3D = scene["root"]
	var view: LevelView = scene["view"]
	var kept_camera: Transform3D = camera.global_transform
	var kept: Array[Dictionary] = []
	for material: ShaderMaterial in materials:
		kept.append(uniforms_of(material))
	var shots: Dictionary = {}
	var still: AcceptanceWallCalmStill = AcceptanceWallCalmStill.new()
	still.hide_vignettes = hide_vignettes
	still.hold(runner.main if runner != null else null)
	for pose: String in poses:
		var to_level: Transform3D = poses[pose]
		var global_pose: Transform3D = root.global_transform * to_level
		if view != null:
			view.cull(to_level.origin, to_level.basis)
		RenderingServer.camera_set_transform(camera.get_camera_rid(), global_pose)
		AcceptanceEyeImage.pose_mirror(camera, global_pose)  # The eye mirror sees the same pose (#1935).
		if lamp != null:
			# Placed in the flight pose too, where it stays where it is: left alone, the lamp lit the
			# near walls about one run in seven far less than in the others.
			var lamp_pose: Transform3D = lamp.global_transform if pose == "flight" else global_pose.translated_local(Vector3(0.0, -0.25, 0.0))
			RenderingServer.instance_set_transform(lamp.get_instance(), lamp_pose)
		RenderingServer.force_draw(true, 0.0)  # Not kept: the pose's first frame differed from run to run.
		for look: String in LOOKS:
			for index: int in materials.size():
				set_look(materials[index], look, kept[index], before)
			RenderingServer.force_draw(true, 0.0)
			var got: Variant = runner.screenshots.grab.call() if runner.screenshots.grab.is_valid() else "nothing to take it with"
			var missing: String = AcceptanceEyeImage.missing_reason(got)
			if missing != "":
				shots = {"skipped": "no image to measure: %s" % missing}
				break
			shots["%s_%s" % [pose, look]] = got
		if shots.has("skipped"):
			break
	for index: int in materials.size():
		restore(materials[index], kept[index])
	still.release()
	if lamp != null:
		RenderingServer.instance_set_transform(lamp.get_instance(), lamp.global_transform)
	RenderingServer.camera_set_transform(camera.get_camera_rid(), kept_camera)
	AcceptanceEyeImage.pose_mirror(camera, kept_camera)  # The eye mirror sees the same pose (#1935).
	if view != null:
		var back: Transform3D = root.global_transform.affine_inverse() * kept_camera
		view.cull(back.origin, back.basis)
	return shots


## `material`'s wall uniforms and its fade, to put back with `restore`.
static func uniforms_of(material: ShaderMaterial) -> Dictionary:
	var values: Dictionary = {}
	for uniform: String in LevelWallMaterial.UNIFORMS.values():
		values[uniform] = material.get_shader_parameter(uniform)
	values[WallDetailFade.PARAMETER] = material.get_shader_parameter(WallDetailFade.PARAMETER)
	return values


## Draws `material` in `look`: `before` (theme values, missing keys neutral),
## or its own values `kept` at rest or at full speed.
static func set_look(material: ShaderMaterial, look: String, kept: Dictionary, before: Dictionary) -> void:
	restore(material, kept)
	if look == "before":
		LevelWallMaterial.apply(material, before)
		material.set_shader_parameter(WallDetailFade.PARAMETER, 1.0)
		return
	var fast: float = WallDetailFade.amount(WallDetailFade.values_of(material), FAST_MPS)
	material.set_shader_parameter(WallDetailFade.PARAMETER, fast if look == "after_fast" else 1.0)


static func restore(material: ShaderMaterial, kept: Dictionary) -> void:
	for uniform: String in kept:
		material.set_shader_parameter(uniform, kept[uniform])


## `images` left to right in one picture, each at its own size, top-aligned.
static func side_by_side(images: Array[Image]) -> Image:
	var width: int = 0
	var height: int = 0
	for image: Image in images:
		width += image.get_width()
		height = maxi(height, image.get_height())
	var joined: Image = Image.create_empty(maxi(width, 1), maxi(height, 1), false, Image.FORMAT_RGBA8)
	var x: int = 0
	for image: Image in images:
		var copy: Image = image.duplicate() as Image
		copy.convert(Image.FORMAT_RGBA8)
		joined.blit_rect(copy, Rect2i(Vector2i.ZERO, copy.get_size()), Vector2i(x, 0))
		x += copy.get_width()
	return joined


## The check's data with `before` checked and filled from the neutral values,
## or a String naming what is wrong with it.
static func load_data(path: String = DATA_FILE) -> Variant:
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(path)) if FileAccess.file_exists(path) else null
	if not parsed is Dictionary:
		return "%s is missing or not a JSON object" % path
	var data: Dictionary = parsed
	if not data.get("kinds") is Array or (data["kinds"] as Array).is_empty():
		return "%s: \"kinds\" must list at least one box kind" % path
	for key: String in ["distance_m", "max_mean"]:
		if typeof(data.get(key)) != TYPE_FLOAT or float(data[key]) <= 0.0:
			return "%s: \"%s\" must be a number above 0" % [path, key]
	if not data.get("before") is Dictionary:
		return "%s: \"before\" must be a wall theme" % path
	var before: Variant = LevelWallMaterial.check_theme(data["before"], "before")
	if before is String:
		return "%s: %s" % [path, before]
	data["before"] = before
	return data


static func _save(image: Image, folder: String, file_name: String) -> String:
	DirAccess.make_dir_recursive_absolute(folder)
	var path: String = folder.path_join(file_name)
	var error: Error = image.save_png(path)
	return path if error == OK else "not saved: cannot write %s: %s" % [path, error_string(error)]
