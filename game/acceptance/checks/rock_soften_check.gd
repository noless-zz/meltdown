extends RefCounted

## The `rock_soften` check (#2517, CMF-1, CMF-6, ARC-3, DEV-6, decision record
## 0005), lane-c's file under `acceptance/checks/`. The owner flew the dev
## menu's Rock soften test (#2274) off and on and could not tell the
## difference. This check makes the difference a picture pair and a number.
##
## In `suites/m6/ship.json` the `rock_soften` step flies `m1_afterburner.replay`
## in the test tunnel. After the flight the check:
##
## - re-runs the replay's simulation and fails if the ship never reaches the
##   data's `speed_mps`: a speed the view never reaches is a fault, not a verdict;
## - poses only the renderer's camera (and the lamp with it) `look_from_m` into
##   the tunnel, looking along it, as a pilot flying it sees the walls;
## - brings every wall material to what the per-frame fade
##   (`WallDetailFade.ease_material`, the path the dev switch drives) gives at
##   that speed, with the switch off and then on, and draws each with and
##   without the veins (`vein_glow` 0 for the plain picture);
## - measures the veins' mean brightness in each (`AcceptanceRockSoften.vein_glow`)
##   and passes when, with the switch on, it is at most `max_vein_share` of
##   what it is with it off.
##
## The pair is saved as `rock_soften_off.png` and `rock_soften_on.png` under
## `m6/`, drawn without the comfort vignette (only its renderer instance is
## hidden). The switch, the uniforms, the camera and the lamp are put back; the
## step's pinned hash holds the simulation (ARC-3). Off a display that draws,
## skipped. Whether the difference feels better stays a headset check.

const CHECK: String = "rock_soften"
const DATA_FILE: String = "res://acceptance/checks/rock_soften.json"
const SHOT_FOLDER: String = "m6"
const NUMBERS: Array[String] = ["speed_mps", "max_vein_share", "vein_threshold", "look_from_m"]
## The uniforms the check sets, put back after.
const KEPT: Array[String] = [WallDetailFade.PARAMETER, WallDetailFade.ROCK_PARAMETER, "vein_glow"]
## Long enough for the fade's easing to reach its target in one step.
const SETTLE_S: float = 60.0
const WALL_CENTRES: GDScript = preload("res://acceptance/checks/wall_centres_check.gd")


static func judges() -> Dictionary[String, Callable]:
	return {CHECK: _judge}


static func _judge(step: AcceptanceStep, runner: AcceptanceRunner, measurements: Dictionary) -> Array:
	var data: Variant = load_data()
	if data is String:
		return [AcceptanceReport.RESULT_FAIL, data]
	var speed: float = float(data["speed_mps"])
	var peak: float = AcceptanceRockSoften.peak_speed(Replay.load_file(step.replay_path))
	measurements["peak_speed_mps"] = peak
	if peak < speed:
		return [AcceptanceReport.RESULT_FAIL, "the replay's fastest is %.1f m/s, under the %.1f m/s judged" % [peak, speed]]
	var main: Node = runner.main if runner != null else null
	var tunnel: Node3D = main.find_child(LevelSwitch.TUNNEL_NODE, true, false) as Node3D if main != null else null
	if tunnel == null:
		return [AcceptanceReport.RESULT_FAIL, no_tunnel_message(main)]
	# The tunnel is looked for first, so a step that starts without it fails headless too (#2587).
	if DisplayServer.get_name() == "headless":
		return [AcceptanceReport.RESULT_SKIPPED, "headless display: nothing is drawn"]
	var camera: Camera3D = tunnel.get_viewport().get_camera_3d() if tunnel.is_inside_tree() else null
	if camera == null:
		return [AcceptanceReport.RESULT_FAIL, "the scene has no camera"]
	var materials: Array[ShaderMaterial] = WALL_CENTRES._wall_materials(tunnel)
	if materials.is_empty():
		return [AcceptanceReport.RESULT_FAIL, "the test tunnel draws no wall material"]
	var shots: Dictionary = _draw_all(runner, tunnel, camera, materials, speed, float(data["look_from_m"]))
	if shots.has("skipped"):
		return AcceptanceEyeImage.missing_verdict(step, str(shots["skipped"]))
	var glow: Dictionary = AcceptanceRockSoften.vein_glow(shots["off"], shots["off_plain"], shots["on"],
		shots["on_plain"], float(data["vein_threshold"]))
	var folder: String = runner.screenshots.dir.path_join(SHOT_FOLDER)
	measurements["shot_off"] = WALL_CENTRES._save(shots["off"], folder, "%s_off.png" % step.id)
	measurements["shot_on"] = WALL_CENTRES._save(shots["on"], folder, "%s_on.png" % step.id)
	measurements["rock_soften"] = shots["soften"]
	measurements["fine_detail"] = shots["fine_detail"]
	measurements["vein_pixels"] = glow["pixels"]
	measurements["vein_glow_off"] = glow["off"]
	measurements["vein_glow_on"] = glow["on"]
	if int(glow["pixels"]) == 0:
		return [AcceptanceReport.RESULT_FAIL, "no vein shows in the picture at %.1f m/s" % speed]
	var share: float = float(glow["on"]) / float(glow["off"])
	measurements["vein_share"] = share
	var line: String = "at %.1f m/s (replay's fastest %.1f): veins' mean brightness %.4f off, %.4f on, %.2f of off (max %.2f), over %d pixels; soften %.2f, fine detail %.2f" % [
		speed, peak, glow["off"], glow["on"], share, data["max_vein_share"], glow["pixels"], shots["soften"], shots["fine_detail"]]
	if share > float(data["max_vein_share"]):
		return [AcceptanceReport.RESULT_FAIL, line]
	return [AcceptanceReport.RESULT_PASS, line]


## Why no wall could be judged (#2587): the node looked for, where, and what
## the main scene showed and flew instead.
static func no_tunnel_message(main: Node) -> String:
	if main == null:
		return "no main scene to look for the \"%s\" node in" % LevelSwitch.TUNNEL_NODE
	var level_start: LevelStart = main.get("level_start") as LevelStart
	var source: String = level_start.source if level_start != null else ""
	return "the main scene shows no test tunnel: no \"%s\" node under %s; it shows %s, its level source is %s" % [
		LevelSwitch.TUNNEL_NODE, main.name, LevelSwitch.shown(main), "\"%s\"" % source if source != "" else "the test tunnel's (none set)"]


## The check's data, or a String naming what is wrong with it.
static func load_data(path: String = DATA_FILE) -> Variant:
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(path)) if FileAccess.file_exists(path) else null
	if not parsed is Dictionary:
		return "%s is missing or not a JSON object" % path
	var data: Dictionary = parsed
	for key: String in NUMBERS:
		if typeof(data.get(key)) != TYPE_FLOAT or float(data[key]) <= 0.0:
			return "%s: \"%s\" must be a number above 0" % [path, key]
	return data


## Draws `off`, `off_plain`, `on` and `on_plain`, and puts everything back.
## Only renderer instances are posed or hidden, never a node.
static func _draw_all(runner: AcceptanceRunner, tunnel: Node3D, camera: Camera3D, materials: Array[ShaderMaterial],
		speed: float, look_from: float) -> Dictionary:
	var high: float = TestTunnel.HEIGHT * 0.5
	var eye: Vector3 = Vector3(0.0, high, TestTunnel.START_Z - look_from)
	var ahead: Vector3 = Vector3(0.0, high, TestTunnel.START_Z - TestTunnel.LENGTH)
	var pose: Transform3D = tunnel.global_transform * Transform3D(Basis.IDENTITY, eye).looking_at(ahead, Vector3.UP)
	var kept_camera: Transform3D = camera.global_transform
	var kept_switch: bool = WallDetailFade.rock_soften_on
	var kept: Array[Dictionary] = []
	for material: ShaderMaterial in materials:
		var values: Dictionary = {}
		for key: String in KEPT:
			values[key] = material.get_shader_parameter(key)
		kept.append(values)
	var lamp: Headlight = runner.main.find_child(Headlight.NODE_NAME, true, false) as Headlight
	RenderingServer.camera_set_transform(camera.get_camera_rid(), pose)
	AcceptanceEyeImage.pose_mirror(camera, pose)
	if lamp != null:
		RenderingServer.instance_set_transform(lamp.get_instance(), pose)
	var quads: Array[MeshInstance3D] = AcceptanceWallView.vignettes(runner.main)
	AcceptanceWallView.hide_vignettes(quads, true)
	var shots: Dictionary = {}
	for on: bool in [false, true]:
		WallDetailFade.rock_soften_on = on
		for index: int in materials.size():
			materials[index].set_shader_parameter("vein_glow", kept[index]["vein_glow"])
			WallDetailFade.ease_material(materials[index], speed, SETTLE_S)
		if on:
			shots["soften"] = float(materials[0].get_shader_parameter(WallDetailFade.ROCK_PARAMETER))
			shots["fine_detail"] = float(materials[0].get_shader_parameter(WallDetailFade.PARAMETER))
		for plain: bool in [false, true]:
			if plain:
				for material: ShaderMaterial in materials:
					material.set_shader_parameter("vein_glow", 0.0)
			RenderingServer.force_draw(true, 0.0)
			var got: Variant = runner.screenshots.grab.call() if runner.screenshots.grab.is_valid() else "nothing to take it with"
			var missing: String = AcceptanceEyeImage.missing_reason(got)
			if missing != "":
				shots["skipped"] = "no image to measure: %s" % missing
				break
			shots[("on" if on else "off") + ("_plain" if plain else "")] = got
		if shots.has("skipped"):
			break
	WallDetailFade.rock_soften_on = kept_switch
	for index: int in materials.size():
		for key: String in KEPT:
			materials[index].set_shader_parameter(key, kept[index][key])
	AcceptanceWallView.hide_vignettes(quads, false)
	if lamp != null:
		RenderingServer.instance_set_transform(lamp.get_instance(), lamp.global_transform)
	RenderingServer.camera_set_transform(camera.get_camera_rid(), kept_camera)
	AcceptanceEyeImage.pose_mirror(camera, kept_camera)
	return shots
