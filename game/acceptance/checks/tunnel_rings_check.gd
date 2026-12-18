extends RefCounted

## The `tunnel_rings` check (#2368, LGT-1, GFX-4, GFX-5, PRF-4), lane-b's file
## under `acceptance/checks/`. The `guide_lights_g2` step of `suites/m6/look.json`
## flies G2, which has tunnels and named rooms, then this check reads the level
## view: the look's rings were read and stand in at least one tunnel, all of
## them are one mesh with one surface, they add no light, and the named places
## took colours of their own. It saves `<step id>_ringed_tunnel.png` under
## `m6/`, looking along the tunnel with the most rings; a picture that cannot be
## taken is noted and never fails the step. It reads the view only; the step's
## pinned hash holds the simulation (ARC-1). Whether places are told apart and
## the mine still feels dark stays human-checked in the headset.

const CHECK: String = "tunnel_rings"
const GUIDE_CHECK: GDScript = preload("res://acceptance/checks/guide_lights_check.gd")


static func judges() -> Dictionary[String, Callable]:
	return {CHECK: _judge}


static func _judge(step: AcceptanceStep, runner: AcceptanceRunner, measurements: Dictionary) -> Array:
	var main: Node = runner.main if runner != null else null
	var view: LevelView = main.get_node_or_null(LevelView.NODE_NAME) as LevelView if main != null else null
	var verdict: Array = judge_view(view, measurements)
	if verdict[0] == AcceptanceReport.RESULT_PASS:
		measurements["screenshot_ringed_tunnel"] = _picture(runner, view, "%s_ringed_tunnel.png" % step.id)
	return verdict


## [result, message] for `view`, adding what the rings cost to `measurements`.
static func judge_view(view: LevelView, measurements: Dictionary) -> Array:
	if view == null:
		return [AcceptanceReport.RESULT_FAIL, "the main scene shows no level"]
	var rings: TunnelRings = view.tunnel_rings
	if rings.error != "":
		return [AcceptanceReport.RESULT_FAIL, "the tunnel ring rules were rejected: %s" % rings.error]
	if rings.rings.is_empty():
		return [AcceptanceReport.RESULT_FAIL, "the level draws no tunnel rings"]
	var nodes: Array[Node] = view.find_children(TunnelRings.NODE_NAME + "*", "MeshInstance3D", true, false)
	if nodes.size() != 1:
		return [AcceptanceReport.RESULT_FAIL, "the rings are %d meshes, not one" % nodes.size()]
	var mesh: Mesh = (nodes[0] as MeshInstance3D).mesh
	if mesh == null or mesh.get_surface_count() != 1:
		return [AcceptanceReport.RESULT_FAIL, "the rings are not one draw call"]
	var lights: int = view.find_children("*", "Light3D", true, false).size()
	if lights > 0:
		return [AcceptanceReport.RESULT_FAIL, "the level view holds %d lights" % lights]
	var bake: AmbientBake = view.ambient_bake()
	var colors: Dictionary = {}
	for color: int in bake.place_colors if bake != null else ([] as Array[int]):
		if color >= 0:
			colors[color] = true
	if colors.size() < 2:
		return [AcceptanceReport.RESULT_FAIL, "the named places show %d colours, so none stands apart" % colors.size()]
	measurements["tunnel_rings"] = rings.rings.size()
	measurements["tunnel_ring_triangles"] = (mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX] as PackedVector3Array).size() / 3
	measurements["tunnel_ring_draw_calls"] = 1
	measurements["place_colors"] = colors.size()
	return [AcceptanceReport.RESULT_PASS, "%d rings in one draw call (%d triangles), no light; %d place colours" % [
		rings.rings.size(), measurements["tunnel_ring_triangles"], colors.size()]]


## The box with the most rings, the first on a tie; -1 without rings.
static func most_ringed(rings: Array[Dictionary]) -> int:
	var counts: Dictionary[int, int] = {}
	var best: int = -1
	for ring: Dictionary in rings:
		var box: int = ring["box"]
		counts[box] = int(counts.get(box, 0)) + 1
	for box: int in counts:
		if best < 0 or counts[box] > counts[best]:
			best = box
	return best


static func _picture(runner: AcceptanceRunner, view: LevelView, file: String) -> String:
	var camera: Camera3D = view.get_viewport().get_camera_3d() if view.is_inside_tree() else null
	if camera == null:
		return "skipped %s: the scene has no camera" % file
	if DisplayServer.get_name() == "headless":
		return "skipped %s: headless display, nothing is drawn" % file
	return GUIDE_CHECK._shot_in(runner, view, camera, most_ringed(view.tunnel_rings.rings), file)
