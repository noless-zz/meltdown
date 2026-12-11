extends ScreenPassScan

## The `no_screen_pass` and `no_screen_pass_at_base` checks (#1522, GFX-6, PRF-2,
## ARC-4, DEV-6, decision record 0005), lane-a's file under `acceptance/checks/`.
##
## On the Quest 3 a pass over the whole view costs the GPU time PRF-2 needs, as
## the cockpit glass of #1478 showed (#1503). A shader that reads the screen
## (`hint_screen_texture`, `SCREEN_TEXTURE`) or depth (`hint_depth_texture`,
## `DEPTH_TEXTURE`), or multiplies what is behind it (`blend_mul`), is one.
##
## `tests/test_no_screen_pass.gd` scans every shader, material and scene file
## under `view/` and `xr/` as text. The checks here walk the live tree:
## `no_screen_pass` as the flight left it (the stress scene, meltdown running,
## PRF-8), `no_screen_pass_at_base` once losing the ship opens the home base as
## the `hub_room` check does. A visible `ShaderMaterial` doing one of these fails,
## naming the node, unless its file is in `ALLOW_FILE` (data, ARC-4) with the
## issue that will remove it. That file sits here, not under `tests/`, because
## the exports leave `tests/` out and the headset must read it. A stale entry
## fails the unit test. The checks only read the scene; the hash holds the sim.
## The text scan, its patterns and the allow list's reader are `ScreenPassScan`'s
## (#2068), which this extends, so the names are the same as before.

const CHECK: String = "no_screen_pass"
const CHECK_AT_BASE: String = "no_screen_pass_at_base"
const HUB_ROOM_CHECK: String = "res://acceptance/checks/hub_room_check.gd"
const PROFILE_FILE: String = "user://meltdown_acceptance_no_screen_pass_profile.json"
const FITTING_FILE: String = "user://meltdown_acceptance_no_screen_pass_fitting.json"


static func judges() -> Dictionary[String, Callable]:
	return {CHECK: _judge, CHECK_AT_BASE: _judge_at_base}


static func _judge(_step: AcceptanceStep, runner: AcceptanceRunner, measurements: Dictionary) -> Array:
	if runner == null or runner.main == null:
		return [AcceptanceReport.RESULT_FAIL, "no main scene"]
	if not runner.flown():
		return [AcceptanceReport.RESULT_FAIL, "the step's replay was not flown"]
	return judge_tree(_scene_root(runner.main), load_allow(ALLOW_FILE), measurements)


static func _judge_at_base(_step: AcceptanceStep, runner: AcceptanceRunner, measurements: Dictionary) -> Array:
	if runner == null or runner.main == null or not runner.flown():
		return [AcceptanceReport.RESULT_FAIL, "no replay was flown"]
	var main: Node = runner.main
	var level_start: LevelStart = main.get("level_start") as LevelStart
	var hub: HubWiring = main.get("hub") as HubWiring
	if level_start == null or hub == null or level_start.run == null or not level_start.run.active():
		return [AcceptanceReport.RESULT_FAIL, "the scene flies no run"]
	var hub_room: GDScript = load(HUB_ROOM_CHECK) as GDScript
	_remove_scratch()
	level_start.run.store = ProfileStore.new(PROFILE_FILE)
	level_start.run.ship.fittings = FittingStore.new(FITTING_FILE)
	var opened: Array = hub_room.judge_open_room(main, hub, {})
	var verdict: Array = opened
	if opened[0] == AcceptanceReport.RESULT_PASS:
		var arrival: String = hub_room.wait_for_arrival(main, hub)
		verdict = [AcceptanceReport.RESULT_FAIL, arrival] if arrival != "" \
			else judge_tree(_scene_root(main), load_allow(ALLOW_FILE), measurements)
	else:
		verdict = [AcceptanceReport.RESULT_FAIL, "the home base did not open: %s" % opened[1]]
	hub.close()
	_remove_scratch()
	return verdict


## [result, message] for the visible materials under `root`, adding what was
## found to `measurements`. `allow` is what `load_allow` returned.
static func judge_tree(root: Node, allow: Dictionary, measurements: Dictionary) -> Array:
	if str(allow["error"]) != "":
		return [AcceptanceReport.RESULT_FAIL, "%s: %s" % [ALLOW_FILE, allow["error"]]]
	if root == null:
		return [AcceptanceReport.RESULT_FAIL, "no scene to walk"]
	var found: Dictionary = find_in_tree(root, allow["files"])
	var problems: Array[String] = found["problems"]
	var allowed: Array[String] = found["allowed"]
	measurements["screen_pass_materials"] = found["materials"]
	measurements["screen_pass_allowed"] = ", ".join(allowed)
	measurements["screen_pass_found"] = ", ".join(problems)
	if int(found["materials"]) == 0:
		return [AcceptanceReport.RESULT_FAIL, "no visible material was found to judge"]
	if not problems.is_empty():
		return [AcceptanceReport.RESULT_FAIL, "full-screen passes: " + "; ".join(problems)]
	return [AcceptanceReport.RESULT_PASS, "%d visible materials, none reads the screen or depth or multiplies the view%s" % [
		found["materials"], "" if allowed.is_empty() else " (allowed: %s)" % ", ".join(allowed)]]


## {"materials": count, "problems": [...], "allowed": [...]} for the visible
## `ShaderMaterial`s under `root`; each line names the node path, the shader's
## file and what it does. `allowed` maps a file under `res://` to its issue.
static func find_in_tree(root: Node, allowed_files: Dictionary) -> Dictionary:
	var result: Dictionary = {"materials": 0, "problems": [] as Array[String], "allowed": [] as Array[String]}
	var pending: Array[Node] = [root]
	while not pending.is_empty():
		var node: Node = pending.pop_back()
		if not is_shown(node):
			continue  # A hidden branch draws nothing, whatever its children are.
		for material: Material in materials_of(node):
			result["materials"] = int(result["materials"]) + 1
			var shader_material: ShaderMaterial = material as ShaderMaterial
			if shader_material == null or shader_material.shader == null:
				continue
			var file: String = shader_file(shader_material.shader)
			var does: Array[String] = []
			for hit: Dictionary in scan_text(shader_material.shader.code):
				if not does.has(str(hit["pattern"])):
					does.append(str(hit["pattern"]))
			if does.is_empty():
				continue
			var where: String = str(root.get_path_to(node)) if root.is_ancestor_of(node) else str(node.name)
			var line: String = "%s: %s %s" % [where, file if file != "" else "(built in code)", "/".join(does)]
			var list: Array[String] = result["allowed"] if allowed_files.has(file) else result["problems"]
			if not list.has(line):
				list.append(line)
		for child: Node in node.get_children():
			pending.append(child)
	return result


## True unless `node` itself is hidden; parents are judged on the way down.
static func is_shown(node: Node) -> bool:
	if node is Node3D:
		return (node as Node3D).visible
	if node is CanvasItem:
		return (node as CanvasItem).visible
	if node is CanvasLayer:
		return (node as CanvasLayer).visible
	return true


## Every material `node` draws with, next passes included.
static func materials_of(node: Node) -> Array[Material]:
	var direct: Array[Material] = []
	if node is GeometryInstance3D:
		var geometry: GeometryInstance3D = node as GeometryInstance3D
		direct.append(geometry.material_override)
		direct.append(geometry.material_overlay)
	if node is MeshInstance3D:
		var mesh_instance: MeshInstance3D = node as MeshInstance3D
		if mesh_instance.mesh != null:
			for surface: int in mesh_instance.mesh.get_surface_count():
				direct.append(mesh_instance.get_active_material(surface))
	elif node is MultiMeshInstance3D:
		var multi: MultiMesh = (node as MultiMeshInstance3D).multimesh
		if multi != null and multi.mesh != null:
			for surface: int in multi.mesh.get_surface_count():
				direct.append(multi.mesh.surface_get_material(surface))
	if node is CanvasItem:
		direct.append((node as CanvasItem).material)
	var all: Array[Material] = []
	for material: Material in direct:
		var each: Material = material
		while each != null and not all.has(each):
			all.append(each)
			each = each.next_pass
	return all



static func _scene_root(main: Node) -> Node:
	return main.get_tree().root if main.is_inside_tree() else main


static func _remove_scratch() -> void:
	for path: String in [PROFILE_FILE, FITTING_FILE]:
		for each: String in [path, SafeFileWrite.temp_path(path)]:
			if FileAccess.file_exists(each):
				DirAccess.remove_absolute(each)
