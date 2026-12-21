extends RefCounted

## The `headlight_far_lights` check (#2755, LGT-1, GFX-4, DEV-6, decision
## record 0005), lane-b's file under `acceptance/checks/`. On the simulator the
## headlight once drew a wall darker when two or more point lights were paired
## with the wall's mesh, even lights that reached none of it (the #2621 run: 28
## of 255 against 46 in the middle of G2's far wall). A level draws each room's
## walls as one mesh, so bolt lights, flares and muzzle flashes anywhere in the
## room would dim the headlight on every wall of it as shots are fired.
##
## In `suites/m6/look.json` the `headlight_far_lights` step flies the G2 replay
## that `wall_centres_g2` flies, then this check:
##
## - picks the wall `wall_centres` picks, with the same rules
##   (`WALL_CENTRES.pick_wall`), and poses only the renderer's camera and the
##   headlight `distance_m` in front of its middle, the guide strips off, as
##   `wall_centres` draws its headlight picture;
## - draws it with 0, 1, 2 and 4 shadowless point lights (`counts`) made in the
##   renderer inside the wall's own box, behind the eye and further from the
##   wall than their range (`AcceptanceFarLights`), so each is paired with the
##   wall's mesh and lights none of the wall in view;
## - does so once in the walls' own material (`level_wall.gdshader`) and once
##   with a plain `StandardMaterial3D` on every wall instance, to tell a fault in
##   the shader from one in the engine;
## - measures the mean brightness of the part of the wall inside the lamp's spot
##   (`AcceptanceWallView.spot_part`) and fails when, in either material, any
##   count differs from the fewest by more than `max_change` of it, or the lamp
##   leaves the wall under `min_mean`.
##
## The pictures with the fewest and the most lights in each material are saved
## as `<step id>_<material>_<count>.png` under `m6/`. Everything is put back and
## the lights are freed; the step's pinned hash holds the simulation (ARC-1).
## Headless the wall and the lights' places are still checked, then skipped.

const CHECK: String = "headlight_far_lights"
const DATA_FILE: String = "res://acceptance/checks/headlight_far_lights.json"
const SHOT_FOLDER: String = "m6"
const WALL_SHADER: String = "wall_shader"
const PLAIN: String = "plain"
const MATERIALS: Array[String] = [WALL_SHADER, PLAIN]
const NUMBERS: Array[String] = ["distance_m", "middle_share", "max_change", "min_mean", "light_range_m",
	"light_energy", "behind_eye_m", "spread_m", "plain_roughness"]
## Most lights drawn at once: GFX-4 allows 8 in view, the headlight among them.
const MOST_LIGHTS: int = 7
## Frames drawn per picture, so the new lights are paired before the one read.
const DRAWS: int = 2
const LIGHT_COLOR: Color = Color(1.0, 0.6, 0.3)
const WALL_CENTRES: GDScript = preload("res://acceptance/checks/wall_centres_check.gd")


static func judges() -> Dictionary[String, Callable]:
	return {CHECK: _judge}


static func _judge(step: AcceptanceStep, runner: AcceptanceRunner, measurements: Dictionary) -> Array:
	var data: Variant = load_data()
	if data is String:
		return [AcceptanceReport.RESULT_FAIL, data]
	var main: Node = runner.main if runner != null else null
	var scene: Dictionary = WALL_CENTRES.shown_level(main)
	if scene.is_empty():
		return [AcceptanceReport.RESULT_FAIL, "the main scene shows no level and no test tunnel"]
	var wall: Dictionary = WALL_CENTRES.pick_wall(scene["union"], scene["kinds"], data["kinds"])
	if wall.is_empty():
		return [AcceptanceReport.RESULT_FAIL, "no box of %s has a side wall without an opening in its middle" % [data["kinds"]]]
	var where: String = WALL_CENTRES.wall_name(scene, wall)
	measurements["wall"] = where
	var range_m: float = float(data["light_range_m"])
	var away: float = minf(float(data["distance_m"]), float(wall["depth"]) * 0.9)
	var counts: Array[int] = data["counts"]
	var places: Array[Vector3] = AcceptanceFarLights.places(wall, away, counts.max(), float(data["behind_eye_m"]),
			float(data["spread_m"]), range_m)
	var union: BoxUnion = scene["union"]
	var misplaced: String = AcceptanceFarLights.misplaced(wall, union.boxes[int(wall["box"])], places, range_m)
	if misplaced != "":
		return [AcceptanceReport.RESULT_FAIL, "%s: %s" % [where, misplaced]]
	if DisplayServer.get_name() == "headless":
		return [AcceptanceReport.RESULT_SKIPPED, "headless display: %s is not drawn" % where]
	var root: Node3D = scene["root"]
	var camera: Camera3D = root.get_viewport().get_camera_3d() if root.is_inside_tree() else null
	if camera == null:
		return [AcceptanceReport.RESULT_FAIL, "the scene has no camera"]
	var lamp: Headlight = main.find_child(Headlight.NODE_NAME, true, false) as Headlight
	if lamp == null:
		return [AcceptanceReport.RESULT_FAIL, "the scene has no headlight"]
	var shots: Dictionary = _draw_all(runner, scene, camera, lamp, wall, away, places, data)
	if shots.has("skipped"):
		return AcceptanceEyeImage.missing_verdict(step, str(shots["skipped"]))
	var part: Dictionary = AcceptanceWallView.spot_part(wall, float(data["middle_share"]), away,
			WALL_CENTRES.LAMP_DROP_M, lamp.spot_angle)
	var folder: String = runner.screenshots.dir.path_join(SHOT_FOLDER)
	var lines: PackedStringArray = []
	var faults: PackedStringArray = []
	for material: String in MATERIALS:
		var means: Dictionary = {}
		var got: Dictionary = {}
		for count: int in counts:
			var image: Image = shots["%s_%d" % [material, count]]
			var area: Rect2i = AcceptanceWallView.rect(shots["view"], wall, part, image.get_size())
			means[count] = AcceptanceWallStats.stats(image, area)["mean"]
			if count == counts.min() or count == counts.max():
				got["shot_%d" % count] = _save(image, folder, "%s_%s_%d.png" % [step.id, material, count])
			got["area"] = [area.position.x, area.position.y, area.size.x, area.size.y]
		var verdict: Array = AcceptanceFarLights.verdict(means, float(data["max_change"]), float(data["min_mean"]))
		got["means"] = means
		got["worst_change"] = verdict[1]
		measurements[material] = got
		var line: String = "%s: %s" % [material, verdict[2]]
		lines.append(line)
		if not bool(verdict[0]):
			faults.append(line)
	if not faults.is_empty():
		return [AcceptanceReport.RESULT_FAIL, "%s: %s" % [where, "; ".join(faults)]]
	return [AcceptanceReport.RESULT_PASS, "%s: %s" % [where, "; ".join(lines)]]


## The check's data, or a String naming what is wrong with it.
static func load_data(path: String = DATA_FILE) -> Variant:
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(path)) if FileAccess.file_exists(path) else null
	if not parsed is Dictionary:
		return "%s is missing or not a JSON object" % path
	var data: Dictionary = parsed
	if not data.get("kinds") is Array or (data["kinds"] as Array).is_empty():
		return "%s: \"kinds\" must list at least one box kind" % path
	for key: String in NUMBERS:
		if typeof(data.get(key)) != TYPE_FLOAT or float(data[key]) <= 0.0:
			return "%s: \"%s\" must be a number above 0" % [path, key]
	var raw_counts: Variant = data.get("counts")
	if not raw_counts is Array or (raw_counts as Array).size() < 2:
		return "%s: \"counts\" must list at least two counts of lights" % path
	var counts: Array[int] = []
	for count: Variant in raw_counts:
		if typeof(count) != TYPE_FLOAT or float(count) != floorf(float(count)) or float(count) < 0.0 \
				or int(count) > MOST_LIGHTS or counts.has(int(count)):
			return "%s: \"counts\" must be different whole numbers from 0 to %d" % [path, MOST_LIGHTS]
		counts.append(int(count))
	counts.sort()
	data["counts"] = counts
	var albedo: Variant = data.get("plain_albedo")
	if not albedo is Array or (albedo as Array).size() != 3:
		return "%s: \"plain_albedo\" must be three numbers" % path
	data["plain_albedo"] = Color(float(albedo[0]), float(albedo[1]), float(albedo[2]))
	return data


## The plain material put on every wall instance for the engine's half of the test.
static func plain_material(data: Dictionary) -> StandardMaterial3D:
	var plain: StandardMaterial3D = StandardMaterial3D.new()
	plain.albedo_color = data["plain_albedo"]
	plain.roughness = float(data["plain_roughness"])
	return plain


## Draws the wall with each material and count of lights, then puts everything
## back: {"<material>_<count>": Image, "view"} or {"skipped": why}. Only
## renderer instances are posed, hidden or given a material, never a node.
static func _draw_all(runner: AcceptanceRunner, scene: Dictionary, camera: Camera3D, lamp: Headlight,
		wall: Dictionary, away: float, places: Array[Vector3], data: Dictionary) -> Dictionary:
	var root: Node3D = scene["root"]
	var view: LevelView = scene["view"]
	var guides: GuideLights = scene["guides"]
	var eye: Vector3 = wall["centre"] + wall["normal"] * away
	var to_level: Transform3D = Transform3D(Basis.IDENTITY, eye).looking_at(wall["centre"], Vector3.UP)
	var pose: Transform3D = root.global_transform * to_level
	var kept_camera: Transform3D = camera.global_transform
	var strips_on: bool = guides.is_on()
	var walls: Array[MeshInstance3D] = wall_instances(root)
	var plain: StandardMaterial3D = plain_material(data)
	var global_places: Array[Vector3] = []
	for place: Vector3 in places:
		global_places.append(root.global_transform * place)
	if view != null:
		view.cull(to_level.origin, to_level.basis)
	RenderingServer.camera_set_transform(camera.get_camera_rid(), pose)
	AcceptanceEyeImage.pose_mirror(camera, pose)  # The eye mirror sees the same pose (#1935).
	var quads: Array[MeshInstance3D] = AcceptanceWallView.vignettes(runner.main)
	AcceptanceWallView.hide_vignettes(quads, true)
	guides.set_on(false)
	RenderingServer.instance_set_visible(lamp.get_instance(), true)
	RenderingServer.instance_set_transform(lamp.get_instance(),
			pose.translated_local(Vector3(0.0, -WALL_CENTRES.LAMP_DROP_M, 0.0)))
	var shots: Dictionary = {}
	var scenario: RID = root.get_world_3d().scenario
	for material: String in MATERIALS:
		for node: MeshInstance3D in walls:
			var over: RID = plain.get_rid() if material == PLAIN else _own_override(node)
			RenderingServer.instance_geometry_set_material_override(node.get_instance(), over)
		for count: int in data["counts"]:
			var made: Array[RID] = AcceptanceFarLights.make(scenario, global_places.slice(0, count),
					float(data["light_range_m"]), float(data["light_energy"]), LIGHT_COLOR)
			for _draw: int in DRAWS:
				RenderingServer.force_draw(true, 0.0)
			var got: Variant = runner.screenshots.grab.call() if runner.screenshots.grab.is_valid() else "nothing to take it with"
			AcceptanceFarLights.free_all(made)
			var missing: String = AcceptanceEyeImage.missing_reason(got)
			if missing != "":
				shots = {"skipped": "no image to measure: %s" % missing}
				break
			shots["%s_%d" % [material, count]] = got
			if not shots.has("view"):
				shots["view"] = AcceptanceWallView.drawn_with(camera, to_level, got as Image)
		if shots.has("skipped"):
			break
	for node: MeshInstance3D in walls:
		RenderingServer.instance_geometry_set_material_override(node.get_instance(), _own_override(node))
	RenderingServer.instance_set_visible(lamp.get_instance(), lamp.is_visible_in_tree())
	RenderingServer.instance_set_transform(lamp.get_instance(), lamp.global_transform)
	AcceptanceWallView.hide_vignettes(quads, false)
	RenderingServer.camera_set_transform(camera.get_camera_rid(), kept_camera)
	AcceptanceEyeImage.pose_mirror(camera, kept_camera)
	guides.set_on(strips_on)
	if view != null:
		var back: Transform3D = root.global_transform.affine_inverse() * kept_camera
		view.cull(back.origin, back.basis)
	return shots


## Every mesh instance under `root` drawn in the wall shader, bevels included.
static func wall_instances(root: Node) -> Array[MeshInstance3D]:
	var found: Array[MeshInstance3D] = []
	for node: Node in root.find_children("*", "MeshInstance3D", true, false):
		var mesh_node: MeshInstance3D = node as MeshInstance3D
		if mesh_node.mesh == null:
			continue
		for surface: int in mesh_node.mesh.get_surface_count():
			var shaded: ShaderMaterial = mesh_node.get_active_material(surface) as ShaderMaterial
			if shaded != null and shaded.shader != null and shaded.shader.resource_path == LevelLook.WALL_SHADER:
				found.append(mesh_node)
				break
	return found


static func _own_override(node: MeshInstance3D) -> RID:
	return node.material_override.get_rid() if node.material_override != null else RID()


static func _save(image: Image, folder: String, file_name: String) -> String:
	DirAccess.make_dir_recursive_absolute(folder)
	var path: String = folder.path_join(file_name)
	var error: Error = image.save_png(path)
	return path if error == OK else "not saved: cannot write %s: %s" % [path, error_string(error)]
