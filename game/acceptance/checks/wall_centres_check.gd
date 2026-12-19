extends RefCounted

## The `wall_centres` check (#1645, GFX-2, GFX-4, GFX-6, LGT-1, DEV-1, decision
## record 0005), lane-a's file under `acceptance/checks/`. The owner found the
## middle of a wall face bare and black: a corridor or room only read once an
## edge strip came into view. In `suites/m6/look.json` the `wall_centres` step
## (the test tunnel) and `wall_centres_g2` (a generated room) fly a replay, then
## this check:
##
## - picks the first box of the first kind in the data's `kinds` that has a
##   side wall with no opening in its middle, and its largest such wall;
## - poses only the renderer's camera `distance_m` in front of that wall's
##   middle, looking straight at it (no node moves, as in `guide_lights_check`);
## - draws it twice: with the headlight only (the lamp posed at the eye, the
##   guide strips off) and with the edge lights only (the lamp hidden, the strips
##   on). Any other light the scene has stays as it is: that is what a pilot sees.
##   The `wall_centres` step names no level, so `AcceptanceWallViewTunnel` draws
##   the test tunnel when it starts, whatever the step before left (#2651).
##   The test tunnel is one box, lit by the mine's own strips and ambient
##   (#2730), so both scenes are judged by the same limits;
## - judges, in each picture, the middle `middle_share` of the wall (both
##   ways); in the headlight picture only the part of that inside the lamp's
##   spot (#2238). Both areas are projected with the camera that drew the
##   picture, the left-eye mirror's on the headset (`AcceptanceWallView`):
##   the 10th to 90th percentile spread of local contrast (luminance less the
##   mean around it, so a lamp's broad falloff is not detail) must be at least
##   `min_spread`, so the face shows form, and the mean at most `max_mean`, so
##   the mine stays dark. Both pairs are data in `wall_centres.json`;
## - draws both again with the wall-centre detail off (strata, veins and dots at
##   their neutral values) and reports those numbers too, for comparison only.
##
## Both pictures are saved as `<step id>_headlight.png` and
## `<step id>_edge_lights.png` under `m6/`, each with a `_judged.png` copy that
## outlines the judged rectangle; the report names each picture's source, size
## and judged rectangle (`AcceptanceWallViewReport`, #2586). Drawn without the comfort vignette
## (only its renderer instance is hidden for the draw, CMF-6, #2238). Everything is put back; the step's
## pinned hash holds the simulation (ARC-1). Off a display that draws, skipped.
## Whether a face reads as a surface before its edge does stays a headset check.

const CHECK: String = "wall_centres"
const DATA_FILE: String = "res://acceptance/checks/wall_centres.json"
const SHOT_FOLDER: String = "m6"
const CONDITIONS: Array[String] = ["headlight", "edge_lights"]
## Uniforms turned to neutral for the "without detail" comparison.
const DETAIL_KEYS: Array[String] = ["strata_strength", "vein_glow", "dot_glow"]
## How far below the eye the check poses the lamp, in metres: as the ship's
## lamp sits below the pilot's eye (`headlight_look.json`), so shadows show.
const LAMP_DROP_M: float = 0.25
## How far beyond a wall a point is tested for an opening, in metres.
const OPENING_PROBE_M: float = 0.3


static func judges() -> Dictionary[String, Callable]:
	return {CHECK: _judge}


static func _judge(step: AcceptanceStep, runner: AcceptanceRunner, measurements: Dictionary) -> Array:
	var data: Variant = load_data()
	if data is String:
		return [AcceptanceReport.RESULT_FAIL, data]
	var main: Node = runner.main if runner != null else null
	var scene: Dictionary = shown_level(main)
	if scene.is_empty():
		return [AcceptanceReport.RESULT_FAIL, "the main scene shows no level and no test tunnel"]
	var root: Node3D = scene["root"]
	var wall: Dictionary = pick_wall(scene["union"], scene["kinds"], data["kinds"])
	if wall.is_empty():
		return [AcceptanceReport.RESULT_FAIL, "no box of %s has a side wall without an opening in its middle" % [data["kinds"]]]
	var where: String = wall_name(scene, wall)
	measurements["wall"] = where
	# The wall is named first, so a step that starts on the wrong level says so headless too (#2651).
	if DisplayServer.get_name() == "headless":
		return [AcceptanceReport.RESULT_SKIPPED, "headless display: %s is not drawn" % where]
	var camera: Camera3D = root.get_viewport().get_camera_3d() if root.is_inside_tree() else null
	if camera == null:
		return [AcceptanceReport.RESULT_FAIL, "the scene has no camera"]
	var lamp: Headlight = main.find_child(Headlight.NODE_NAME, true, false) as Headlight
	if lamp == null:
		return [AcceptanceReport.RESULT_FAIL, "the scene has no headlight"]
	var shots: Dictionary = _draw_all(runner, scene, camera, lamp, wall, float(data["distance_m"]))
	if shots.has("skipped"):
		return AcceptanceEyeImage.missing_verdict(step, str(shots["skipped"]))
	var share: float = float(data["middle_share"])
	var parts: Dictionary = {"edge_lights": AcceptanceWallView.middle_part(wall, share),
		"headlight": AcceptanceWallView.spot_part(wall, share, float(shots["distance"]), LAMP_DROP_M, lamp.spot_angle)}
	var folder: String = runner.screenshots.dir.path_join(SHOT_FOLDER)
	var lines: PackedStringArray = []
	var faults: PackedStringArray = []
	for condition: String in CONDITIONS:
		var image: Image = shots[condition]
		var area: Rect2i = AcceptanceWallView.rect(shots["view"], wall, parts[condition], image.get_size())
		var got: Dictionary = AcceptanceWallStats.stats(image, area)
		var plain: Dictionary = AcceptanceWallStats.stats(shots[condition + "_plain"], area)
		var limits: Dictionary = data[condition]
		var judged: Dictionary = AcceptanceWallViewReport.fields(image, shots["view"], area)
		got.merge(judged)
		got["shot"] = _save(image, folder, "%s_%s.png" % [step.id, condition])
		got["judged_shot"] = _save(AcceptanceWallViewReport.overlay(image, area), folder,
			AcceptanceWallViewReport.overlay_name(step.id, condition))
		got["shot_without_detail"] = _save(shots[condition + "_plain"], folder, "%s_%s_without_detail.png" % [step.id, condition])
		got["spread_without_detail"] = plain["spread"]
		got["mean_without_detail"] = plain["mean"]
		measurements[condition] = got
		var line: String = "%s (%s): spread %.3f (min %.3f), mean %.3f (max %.3f); without the detail spread %.3f, mean %.3f" % [
			condition, AcceptanceWallViewReport.text(judged), got["spread"], limits["min_spread"], got["mean"],
			limits["max_mean"], plain["spread"], plain["mean"]]
		lines.append(line)
		if float(got["spread"]) < float(limits["min_spread"]) or float(got["mean"]) > float(limits["max_mean"]):
			faults.append(line)
	if not faults.is_empty():
		return [AcceptanceReport.RESULT_FAIL, "%s: %s" % [where, "; ".join(faults)]]
	return [AcceptanceReport.RESULT_PASS, "%s: %s" % [where, "; ".join(lines)]]


## What `main` draws: {"name", "root" (the node), "view" (a `LevelView` or
## null), "guides" (its `GuideLights`), "union" and "kinds" in the root's space}. A generated level is its
## `LevelView`; the test tunnel is one box of kind tunnel. Empty when neither.
static func shown_level(main: Node) -> Dictionary:
	if main == null:
		return {}
	var view: LevelView = main.get_node_or_null(LevelView.NODE_NAME) as LevelView
	if view != null and view.guide_lights.union != null:
		var kinds: Array[String] = view.guide_lights.kinds.duplicate()
		while kinds.size() < view.guide_lights.union.boxes.size():
			kinds.append(GuideLightRules.KIND_TUNNEL)
		return {"name": "level", "root": view, "view": view, "guides": view.guide_lights,
			"union": view.guide_lights.union, "kinds": kinds}
	var tunnel: TestTunnel = main.find_child(LevelSwitch.TUNNEL_NODE, true, false) as TestTunnel
	if tunnel != null:
		var boxes: Array[BoxBounds] = [TestTunnel.interior_box()]
		var only: Array[String] = [GuideLightRules.KIND_TUNNEL]
		return {"name": "test tunnel", "root": tunnel, "view": null, "guides": tunnel.guide_lights,
			"union": BoxUnion.new(boxes), "kinds": only}
	return {}


## The wall to judge: {"box", "kind", "centre", "normal" (into the box),
## "along", "width", "height", "depth"} in the level's space, or empty when
## none fits. Boxes are tried kind by kind in the order `wanted` lists them.
static func pick_wall(union: BoxUnion, kinds: Array[String], wanted: Array) -> Dictionary:
	for kind: Variant in wanted:
		for box: int in mini(union.boxes.size(), kinds.size()):
			if kinds[box] != str(kind):
				continue
			var wall: Dictionary = largest_side_wall(union, box)
			if not wall.is_empty():
				wall["kind"] = str(kind)
				return wall
	return {}


## `wall` (`pick_wall`) of `scene` (`shown_level`) in words, for a step's message.
static func wall_name(scene: Dictionary, wall: Dictionary) -> String:
	return "%s box %d (%s), wall %.1f x %.1f m" % [scene["name"], wall["box"], wall["kind"], wall["width"], wall["height"]]


## The check's data, or a String naming what is wrong with it.
static func load_data(path: String = DATA_FILE) -> Variant:
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(path)) if FileAccess.file_exists(path) else null
	if not parsed is Dictionary:
		return "%s is missing or not a JSON object" % path
	var data: Dictionary = parsed
	if not data.get("kinds") is Array or (data["kinds"] as Array).is_empty():
		return "%s: \"kinds\" must list at least one box kind" % path
	for key: String in ["distance_m", "middle_share"]:
		if typeof(data.get(key)) != TYPE_FLOAT or float(data[key]) <= 0.0:
			return "%s: \"%s\" must be a number above 0" % [path, key]
	for condition: String in CONDITIONS:
		var limits: Variant = data.get(condition)
		if not limits is Dictionary or typeof(limits.get("min_spread")) != TYPE_FLOAT or typeof(limits.get("max_mean")) != TYPE_FLOAT:
			return "%s: \"%s\" must hold numbers \"min_spread\" and \"max_mean\"" % [path, condition]
	return data


## The largest of `box`'s four side walls with no opening in its middle third,
## or empty.
static func largest_side_wall(union: BoxUnion, box: int) -> Dictionary:
	var bounds: BoxBounds = union.boxes[box]
	var size: Vector3 = bounds.max_corner - bounds.min_corner
	var middle: Vector3 = (bounds.min_corner + bounds.max_corner) * 0.5
	var best: Dictionary = {}
	for axis: int in [0, 2]:
		var along_axis: int = 2 - axis
		for side: float in [-1.0, 1.0]:
			var outward: Vector3 = Vector3.ZERO
			outward[axis] = side
			var along: Vector3 = Vector3.ZERO
			along[along_axis] = 1.0
			var centre: Vector3 = middle + outward * size[axis] * 0.5
			var wall: Dictionary = {"box": box, "centre": centre, "normal": -outward, "along": along,
				"width": size[along_axis], "height": size.y, "depth": size[axis]}
			if _has_opening(union, wall):
				continue
			if best.is_empty() or float(wall["width"]) * float(wall["height"]) > float(best["width"]) * float(best["height"]):
				best = wall
	return best


static func _has_opening(union: BoxUnion, wall: Dictionary) -> bool:
	for u: float in [-1.0 / 3.0, 0.0, 1.0 / 3.0]:
		for v: float in [-1.0 / 3.0, 0.0, 1.0 / 3.0]:
			var point: Vector3 = wall["centre"] + wall["along"] * u * float(wall["width"]) * 0.5 \
					+ Vector3.UP * v * float(wall["height"]) * 0.5 - wall["normal"] * OPENING_PROBE_M
			if union.holds(point, 0.0):
				return true
	return false


## Draws the four pictures and puts everything back: `headlight`,
## `edge_lights` and each `_plain` (detail off), with `view` (the projection
## and pose in the level's space that drew them, `AcceptanceWallView`) and the
## eye's `distance` from the wall. Only renderer instances are posed or hidden,
## never a node.
static func _draw_all(runner: AcceptanceRunner, scene: Dictionary, camera: Camera3D, lamp: Headlight,
		wall: Dictionary, distance: float) -> Dictionary:
	var root: Node3D = scene["root"]
	var view: LevelView = scene["view"]
	var guides: GuideLights = scene["guides"]
	var away: float = minf(distance, float(wall["depth"]) * 0.9)
	var eye: Vector3 = wall["centre"] + wall["normal"] * away
	var to_level: Transform3D = Transform3D(Basis.IDENTITY, eye).looking_at(wall["centre"], Vector3.UP)
	var pose: Transform3D = root.global_transform * to_level
	var kept_camera: Transform3D = camera.global_transform
	var strips_on: bool = guides.is_on()
	var materials: Array[ShaderMaterial] = _wall_materials(root)
	var kept_detail: Array[Dictionary] = []
	for material: ShaderMaterial in materials:
		var values: Dictionary = {}
		for key: String in DETAIL_KEYS:
			values[key] = material.get_shader_parameter(key)
		kept_detail.append(values)
	if view != null:
		view.cull(to_level.origin, to_level.basis)
	RenderingServer.camera_set_transform(camera.get_camera_rid(), pose)
	AcceptanceEyeImage.pose_mirror(camera, pose)  # The eye mirror sees the same pose (#1935).
	var shots: Dictionary = {"distance": away}
	var quads: Array[MeshInstance3D] = AcceptanceWallView.vignettes(runner.main)
	AcceptanceWallView.hide_vignettes(quads, true)
	for plain: bool in [false, true]:
		for index: int in materials.size():
			for key: String in DETAIL_KEYS:
				materials[index].set_shader_parameter(key, 0.0 if plain else kept_detail[index][key])
		for condition: String in CONDITIONS:
			var headlight: bool = condition == "headlight"
			guides.set_on(not headlight)
			RenderingServer.instance_set_visible(lamp.get_instance(), headlight)
			RenderingServer.instance_set_transform(lamp.get_instance(), pose.translated_local(Vector3(0.0, -LAMP_DROP_M, 0.0)))
			RenderingServer.force_draw(true, 0.0)
			var got: Variant = runner.screenshots.grab.call() if runner.screenshots.grab.is_valid() else "nothing to take it with"
			var missing: String = AcceptanceEyeImage.missing_reason(got)
			if missing != "":
				shots = {"skipped": "no image to measure: %s" % missing}
				break
			shots[condition + ("_plain" if plain else "")] = got
			if not shots.has("view"):
				shots["view"] = AcceptanceWallView.drawn_with(camera, to_level, got as Image)
		if shots.has("skipped"):
			break
	for index: int in materials.size():
		for key: String in DETAIL_KEYS:
			materials[index].set_shader_parameter(key, kept_detail[index][key])
	RenderingServer.instance_set_visible(lamp.get_instance(), lamp.is_visible_in_tree())
	AcceptanceWallView.hide_vignettes(quads, false)
	RenderingServer.instance_set_transform(lamp.get_instance(), lamp.global_transform)
	RenderingServer.camera_set_transform(camera.get_camera_rid(), kept_camera)
	AcceptanceEyeImage.pose_mirror(camera, kept_camera)  # The eye mirror sees the same pose (#1935).
	guides.set_on(strips_on)
	if view != null:
		var back: Transform3D = root.global_transform.affine_inverse() * kept_camera
		view.cull(back.origin, back.basis)
	return shots


## Every wall-shader material drawn under `root`, once each.
static func _wall_materials(root: Node) -> Array[ShaderMaterial]:
	var found: Array[ShaderMaterial] = []
	for node: Node in root.find_children("*", "MeshInstance3D", true, false):
		var mesh_node: MeshInstance3D = node as MeshInstance3D
		var candidates: Array[Material] = [mesh_node.material_override]
		if mesh_node.mesh != null:
			for surface: int in mesh_node.mesh.get_surface_count():
				candidates.append(mesh_node.get_active_material(surface))
		for material: Material in candidates:
			var shaded: ShaderMaterial = material as ShaderMaterial
			if shaded != null and shaded.shader != null and shaded.shader.resource_path == LevelLook.WALL_SHADER \
					and not found.has(shaded):
				found.append(shaded)
	return found


static func _save(image: Image, folder: String, file_name: String) -> String:
	DirAccess.make_dir_recursive_absolute(folder)
	var path: String = folder.path_join(file_name)
	var error: Error = image.save_png(path)
	return path if error == OK else "not saved: cannot write %s: %s" % [path, error_string(error)]
