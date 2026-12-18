extends RefCounted

## Every part of a frame's view update has a name (#2654, PRF-1, PRF-2): each
## script's `_process` marks its work through `ViewPartTimes` or is listed here
## with its reason, the simulation's ticks are counted to no view part, and the
## engine's work at the two ends of the frame is told apart from the scripts'.
## Without these the headset's report could again end in "the rest".

const PROCESS_FUNCS: Array[String] = ["func _process(", "func _physics_process("]
const BEGIN: String = "ViewPartTimes.begin()"
const LAP: String = "ViewPartTimes.lap("
## Scripts whose `_process` does not mark itself, each with the reason.
const EXCEPTIONS: Dictionary[String, String] = {
	"res://main.gd": "its work is in MainDevice.sample and MainFrame, which mark it",
	"res://acceptance/acceptance_frame_edges.gd": "its nodes are the marks at the frame's two ends",
}


## Every script of the game under `dir`, the tests left out.
static func _scripts(dir: String) -> Array[String]:
	var found: Array[String] = []
	for name: String in DirAccess.get_files_at(dir):
		if name.ends_with(".gd"):
			found.append(dir.path_join(name))
	for name: String in DirAccess.get_directories_at(dir):
		if not name.begins_with(".") and dir.path_join(name) != "res://tests":
			found.append_array(_scripts(dir.path_join(name)))
	return found


## Why a `_process` in `source` is not marked from start to end, or "".
static func _unmarked(source: String) -> String:
	var lines: PackedStringArray = source.split("\n")
	for at: int in lines.size():
		var line: String = lines[at].strip_edges()
		if not PROCESS_FUNCS.any(func(name: String) -> bool: return line.begins_with(name)):
			continue
		var indent: int = lines[at].length() - lines[at].lstrip("\t").length()
		var begun: bool = false
		var lapped: bool = false
		for next: int in range(at + 1, lines.size()):
			var body: String = lines[next]
			if body.strip_edges() == "":
				continue
			if body.length() - body.lstrip("\t").length() <= indent:
				break
			if body.contains(BEGIN):
				begun = true
				lapped = false
			elif body.contains(LAP):
				lapped = begun
			elif begun and body.strip_edges().split(" ")[0] == "return":
				return "line %d returns between begin and lap" % (next + 1)
		if not begun or not lapped:
			return "line %d: %s has no begin and lap" % [at + 1, line]
	return ""


func test_every_process_is_marked_or_listed() -> String:
	var scripts: Array[String] = _scripts("res://")
	var processing: int = 0
	for path: String in scripts:
		var source: String = FileAccess.get_file_as_string(path)
		if not PROCESS_FUNCS.any(func(name: String) -> bool: return source.contains(name)):
			continue
		processing += 1
		var problem: String = _unmarked(source)
		if problem != "" and not EXCEPTIONS.has(path):
			return "%s: %s; mark it with ViewPartTimes or list it here with the reason" % [path, problem]
		if problem == "" and EXCEPTIONS.has(path):
			return "%s marks itself now; take it off the list" % path
	return "" if processing >= 20 else "only %d scripts with a _process were found" % processing


func test_an_unmarked_process_is_found() -> String:
	var marked: String = "func _process(delta: float) -> void:\n\tViewPartTimes.begin()\n\tage(delta)\n\tViewPartTimes.lap(&\"x\")\n"
	if _unmarked(marked) != "":
		return "a marked _process was called unmarked: %s" % _unmarked(marked)
	for source: String in ["func _process(delta: float) -> void:\n\tage(delta)\n\n\nfunc other() -> void:\n\tViewPartTimes.begin()\n\tViewPartTimes.lap(&\"x\")\n",
			marked.replace("\tage(delta)\n", "\tif hidden:\n\t\treturn\n"),
			marked.replace("\tViewPartTimes.lap(&\"x\")\n", ""),
			"class Inner:\n\tfunc _process(delta: float) -> void:\n\t\tage(delta)\n"]:
		if _unmarked(source) == "":
			return "this was not found to be unmarked:\n%s" % source
	return ""


func test_the_ticks_are_counted_to_no_view_part() -> String:
	var clock: AcceptanceCpuParts.Clock = AcceptanceCpuParts.Clock.new()
	ViewPartTimes.set_enabled(true)
	ViewPartTimes.begin()
	clock.begin(SimPhaseMarks.Phase.TICK)
	clock.begin(SimPhaseMarks.Phase.ROBOTS)
	OS.delay_usec(20000)
	clock.end(SimPhaseMarks.Phase.ROBOTS)
	clock.end(SimPhaseMarks.Phase.TICK)
	ViewPartTimes.lap(&"session_copies")
	var taken: Dictionary[StringName, int] = ViewPartTimes.take()
	ViewPartTimes.set_enabled(false)
	var counted: int = taken.get(&"session_copies", -1)
	# Below 0 the robots' time inside the tick was taken off a second time.
	return "" if counted >= 0 and counted < 20000 else "a 20 ms tick left %d usec in the view part, expected about 0" % counted


func test_the_main_frame_names_the_sessions_own_work() -> String:
	var main: Node = (load("res://main.tscn") as PackedScene).instantiate()
	ViewPartTimes.set_enabled(true)
	main.call("advance_frame", 1.0 / 90.0)
	var taken: Dictionary[StringName, int] = ViewPartTimes.take()
	ViewPartTimes.set_enabled(false)
	main.free()
	for part: StringName in [&"session_copies", &"tick_events"]:
		if not taken.has(part):
			return "the main frame did not mark %s; it marked %s" % [part, taken.keys()]
	return ""


func test_the_frames_two_ends_are_marked_while_a_step_measures() -> String:
	var tree: SceneTree = SceneTree.new()  # The runner has none of its own.
	var edges: AcceptanceFrameEdges = AcceptanceFrameEdges.new()
	var before: int = tree.root.get_child_count()
	edges.attach(tree)
	edges.attach(tree)  # A second call adds nothing.
	var nodes: Array[Node] = tree.root.get_children().slice(before)
	var connected: bool = tree.process_frame.is_connected(ViewPartTimes.begin)
	ViewPartTimes.set_enabled(true)
	for node: Node in nodes:
		node.call("_process", 0.01)
	edges.drawn()
	var taken: Dictionary[StringName, int] = ViewPartTimes.take()
	ViewPartTimes.set_enabled(false)
	edges.detach(tree)
	var left: bool = tree.process_frame.is_connected(ViewPartTimes.begin)
	var problem: String = _judge_edges(nodes, connected, left, taken)
	tree.free()
	return problem


static func _judge_edges(nodes: Array[Node], connected: bool, left: bool, taken: Dictionary[StringName, int]) -> String:
	if nodes.size() != 2 or not connected:
		return "%d marking nodes were added, signal connected: %s" % [nodes.size(), connected]
	if nodes[0].process_priority >= 0 or nodes[1].process_priority <= RenderScaler.PROCESS_LAST:
		return "the marking nodes are processed at %d and %d, not first and last" % [
			nodes[0].process_priority, nodes[1].process_priority]
	if left or not nodes.all(func(node: Node) -> bool: return node.is_queued_for_deletion()):
		return "the marks stayed in the tree after the step"
	for part: StringName in [AcceptanceFrameEdges.BEFORE, AcceptanceFrameEdges.AFTER]:
		if not taken.has(part):
			return "%s was not marked: %s" % [part, taken]
	return ""


func test_the_acceptance_runs_own_work_is_shown_but_never_the_part_to_cut() -> String:
	var views: AcceptanceViewParts = AcceptanceViewParts.new()
	views.add(6.0, {&"acceptance": 3000, &"map": 1000})
	var measurements: Dictionary = {}
	views.report(measurements)
	if not is_equal_approx(float(measurements.get("cpu_view_part_acceptance_mean_ms", 0.0)), 3.0):
		return "the acceptance part is not reported: %s" % measurements
	return "" if views.costliest() == "map" else "the costliest part is %s, expected map" % views.costliest()
