extends RefCounted

## The `tavern_triangles` check (#3380; PRF-4, PRF-5, CRW-2, COOP-7, DEV-6, decision
## record 0005). In `suites/m6/perf.json`:
##
##     {"id": "tavern_triangles", "run": 12345, "replay": "res://...craft_and_fit_idle.replay",
##      "checks": ["no_script_errors", "tavern_triangles"]}
##
## After the replay the home base opens, its tavern is filled with as many miners as
## the hall's data allows and three visitors stand among them. From each of the views
## in `tavern_triangles.json` one frame is drawn, and the step fails when it has more
## draw calls or triangles than `render_budget.json` allows. The pilot's hands and an
## open menu need not be in these frames, so `kept_free_triangles` are counted for them.
## It also fails when a miner is missing, or a stand-in is nearer than
## `stand_ins_from_at_least_m`.
##
## A view marked `triangles_only` looks back over the whole main room, whose boards
## alone take it past the draw calls allowed with the tavern empty too. Its draw calls
## are in the report and not judged; the crowd is two of them.
##
## `tavern_crowd_frames` times the same hall; a step that judges frame times may not
## draw the left-eye mirror, which is where the headset's numbers come from here.
##
## The report has each view's numbers, the distance at which the stand-ins begin and a
## picture, `<step id>_<view>.png`. Where nothing is drawn the step is skipped. The
## triangles of every mesh shown in the base are added up everywhere
## (`triangles_worked_out`), which is what a view of all of it draws, for the tests.

const CHECK: String = "tavern_triangles"
const DATA_FILE: String = "res://acceptance/checks/tavern_triangles.json"
const PROFILE_FILE: String = "user://meltdown_acceptance_tavern_triangles_profile.json"
const FITTING_FILE: String = "user://meltdown_acceptance_tavern_triangles_fitting.json"
const LAYOUT_CHECK: GDScript = preload("res://acceptance/checks/base_layout_check.gd")
const CROWD_CHECK: GDScript = preload("res://acceptance/checks/tavern_crowd_check.gd")
## PRF-5 counts both eyes, and one viewport here draws one of them.
const EYES: int = 2
const EYE_M: float = LAYOUT_CHECK.STANDING_EYE_M
## Longer than a visitor takes to fade in.
const SHOWN_S: float = 10.0


static func judges() -> Dictionary[String, Callable]:
	return {CHECK: _judge}


static func frame_work() -> Dictionary[String, Callable]:
	return {CHECK: _start}


static func data() -> Dictionary:
	return JSON.parse_string(FileAccess.get_file_as_string(DATA_FILE))


static func _start(step: AcceptanceStep, runner: AcceptanceRunner, frames: AcceptanceFrameHook) -> void:
	var base: AcceptanceDrawnBase = AcceptanceDrawnBase.open(CHECK, runner, frames, PROFILE_FILE, FITTING_FILE)
	frames.on_end(_give_back.bind(base))
	var wanted: Dictionary = data()
	var steps: Array[Callable] = [CROWD_CHECK._hold.bind(base), CROWD_CHECK._fill.bind(base)]
	for view: Dictionary in wanted["views"]:
		steps.append(_measure.bind(base, step.id, view, wanted))
	base.run(frames, steps)


static func _judge(step: AcceptanceStep, runner: AcceptanceRunner, measurements: Dictionary) -> Array:
	var verdict: Array = AcceptanceDrawnBase.judge(CHECK, runner, measurements)
	if verdict[0] != AcceptanceReport.RESULT_PASS:
		return verdict
	var unjudged: String = AcceptanceDrawnBase.of(CHECK, runner).unjudged
	if unjudged != "":
		return AcceptanceEyeImage.missing_verdict(step, unjudged)
	return judge_views(measurements["views"], RenderBudget.load_file(), int(data()["kept_free_triangles"]), measurements)


## [result, message] for `views`, each {"draw_calls", "triangles" for both eyes} by name,
## with `kept_free` triangles left for what the views do not show. The draw calls of one
## with "triangles_only" are not judged.
static func judge_views(views: Dictionary, budget: RenderBudget, kept_free: int, measurements: Dictionary) -> Array:
	if budget.error != "":
		return [AcceptanceReport.RESULT_FAIL, budget.error]
	if views.is_empty():
		return [AcceptanceReport.RESULT_FAIL, "no view was measured"]
	var most: Dictionary[String, int] = {}
	var over: PackedStringArray = []
	for metric: String in ["draw_calls", "triangles"]:
		var free: int = kept_free if metric == "triangles" else 0
		var limit: int = int(budget.limits[metric]) - free
		most[metric] = 0
		for view: String in views:
			if metric == "draw_calls" and views[view].get("triangles_only", false):
				continue
			var drawn: int = views[view][metric]
			most[metric] = maxi(most[metric], drawn)
			if drawn <= 0:
				over.append("%s drew no %s" % [view, metric])
			elif drawn > limit:
				over.append("%s has %d %s, over %d" % [view, drawn, metric, limit])
		measurements["%s_most" % metric] = most[metric]
		measurements["%s_limit" % metric] = limit
	if not over.is_empty():
		return [AcceptanceReport.RESULT_FAIL, "; ".join(over)]
	return [AcceptanceReport.RESULT_PASS, "a full tavern has at most %d draw calls (limit %d) and %d triangles for both eyes (limit %d)"
		% [most["draw_calls"], measurements["draw_calls_limit"], most["triangles"], measurements["triangles_limit"]]]


## Draws one frame of the full hall as a pilot standing at `view` sees it.
static func _measure(base: AcceptanceDrawnBase, step_id: String, view: Dictionary, wanted: Dictionary) -> String:
	var crowd: HubTavernCrowd = base.hub.room.crowd
	var height: float = EYE_M - base.hub.room.spec.eye_height
	var eye: Vector3 = _at(view["eye_m"], height)
	crowd.split(eye)
	crowd.settle()
	var miners: int = crowd.multimesh.visible_instance_count + crowd.far.multimesh.visible_instance_count
	if miners != crowd.spec.hall.max_miners:
		return "%d of %d miners are drawn from %s" % [miners, crowd.spec.hall.max_miners, view["name"]]
	var begins: float = stand_ins_from(crowd, eye)
	if begins < float(wanted["stand_ins_from_at_least_m"]):
		return "from %s a stand-in is %.2f m away, under %.1f" % [view["name"], begins, wanted["stand_ins_from_at_least_m"]]
	var problem: String = _stand_visitors(base.hub.pilots.view, wanted["visitors_m"], eye, height)
	if problem != "":
		return problem
	base.measured["triangles_worked_out"] = triangles_in(base.runner.main) * EYES
	var picture: String = LAYOUT_CHECK._view(base.runner, base.hub.room, "%s_%s" % [step_id, view["name"]], eye,
		_at(view["look_at_m"], 0.9 - base.hub.room.spec.eye_height))
	var seen: Dictionary = {"full_figures": crowd.near_count, "stand_ins": crowd.far_count,
		"stand_ins_from_m": snappedf(begins, 0.01), "triangles_only": view.get("triangles_only", false), "picture": picture}
	if AcceptanceFrameHook.draws_here():
		seen.merge(_drawn(base.hub.room))
	else:
		base.unjudged = "headless display: nothing is drawn"
	base.measured.get_or_add("views", {})[view["name"]] = seen
	return ""


## The visitors, here and whole, looking at the pilot. The lobby's own poses take them
## away again in the next frames, so every view stands them anew.
static func _stand_visitors(pilots: BasePilots, spots: Array, eye: Vector3, height: float) -> String:
	var poses: Dictionary[int, Array] = {}
	var numbers: Dictionary[int, int] = {}
	for i: int in spots.size():
		var at: Vector3 = _at(spots[i], height)
		var head: Transform3D = Transform3D(Basis.looking_at(eye - at), at)
		poses[i + 2] = [head, BasePilotPose.resting_hand(pilots.look, head, -1.0), BasePilotPose.resting_hand(pilots.look, head, 1.0)]
		numbers[i + 2] = i + 2
	pilots.clear()
	pilots.show_pilots(poses, numbers, eye, SHOWN_S)
	var here: int = pilots.bodies.filter(func(body: BasePilot) -> bool: return body.opacity() >= 1.0).size()
	return "" if here == spots.size() else "%d of %d visitors are drawn" % [here, spots.size()]


## How far from `eye`, over the floor, the nearest miner stands who is not a full figure.
static func stand_ins_from(crowd: HubTavernCrowd, eye: Vector3) -> float:
	var nearest: float = INF
	for place: int in crowd.far_places:
		nearest = minf(nearest, crowd.spots[place].distance_to(Vector2(eye.x, eye.z)))
	return nearest


## The triangles of every mesh under `top` that the pilot's camera may draw.
static func triangles_in(top: Node) -> int:
	var mask: int = (top.get_node("XRRig/Camera") as Camera3D).cull_mask
	var sum: int = 0
	for node: Node in top.find_children("*", "GeometryInstance3D", true, false):
		var drawn: GeometryInstance3D = node
		if (drawn.layers & mask) == 0 or not _shown(drawn):
			continue
		if drawn is MeshInstance3D and (drawn as MeshInstance3D).mesh != null:
			sum += triangles_of((drawn as MeshInstance3D).mesh)
		elif drawn is MultiMeshInstance3D and (drawn as MultiMeshInstance3D).multimesh != null:
			var many: MultiMesh = (drawn as MultiMeshInstance3D).multimesh
			sum += triangles_of(many.mesh) * (many.visible_instance_count if many.visible_instance_count >= 0 else many.instance_count)
	return sum


static func triangles_of(mesh: Mesh) -> int:
	@warning_ignore("integer_division")
	return mesh.get_faces().size() / 3


## `is_visible_in_tree`, for a scene that a test has not put in the tree.
static func _shown(node: Node) -> bool:
	while node != null:
		if node is Node3D and not (node as Node3D).visible:
			return false
		node = node.get_parent()
	return true


## The frame just drawn, shadows with it, by the viewport that shows one eye.
static func _drawn(room: HubRoom) -> Dictionary:
	var mirror: AcceptanceEyeMirror = AcceptanceEyeImage.mirror
	var viewport: RID = mirror.get_viewport_rid() if is_instance_valid(mirror) else room.get_viewport().get_viewport_rid()
	var sums: Array[int] = [0, 0]
	for pass_type: RenderingServer.ViewportRenderInfoType in [RenderingServer.VIEWPORT_RENDER_INFO_TYPE_VISIBLE,
			RenderingServer.VIEWPORT_RENDER_INFO_TYPE_SHADOW]:
		sums[0] += RenderingServer.viewport_get_render_info(viewport, pass_type, RenderingServer.VIEWPORT_RENDER_INFO_DRAW_CALLS_IN_FRAME)
		sums[1] += RenderingServer.viewport_get_render_info(viewport, pass_type, RenderingServer.VIEWPORT_RENDER_INFO_PRIMITIVES_IN_FRAME)
	return {"draw_calls": sums[0], "triangles": sums[1] * EYES}


static func _at(spot: Array, height: float) -> Vector3:
	return Vector3(spot[0], height, spot[1])


static func _give_back(base: AcceptanceDrawnBase) -> void:
	if base.hub != null and base.hub.pilots != null and base.hub.pilots.view != null:
		base.hub.pilots.view.clear()
	CROWD_CHECK._give_back(base)
