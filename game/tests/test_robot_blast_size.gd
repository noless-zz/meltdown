extends RefCounted

## A robot's blast sized to the robot (#2443, CMB-3, GFX-4, GFX-6, ARC-4): it
## grows with the robot's drawn size through the curve in
## `robot_burst_look.json`, is capped by that file, stays short of the eye at
## every distance, and costs no light and no draw call more than before.

const EPSILON: float = 1e-4
const SCRATCH_PATH: String = "user://test_robot_burst_look.json"
## Drawn sizes sampled, metres: from smaller than the needler to past the cap.
const SIZES: Array[float] = [0.2, 0.4, 0.6, 0.9, 1.5, 4.0]


func _burst(radius: float, id: String = "drone") -> Array[Dictionary]:
	return [{"position": Vector3.ZERO, "radius": radius, "start": 0.0, "id": id}] as Array[Dictionary]


## The shell's radius late in a far blast of a robot drawn `size` across.
func _late_shell(size: float) -> float:
	var bursts: RobotBursts = RobotBursts.new()
	var effects: Dictionary = RobotLook.DEFAULT_EFFECTS
	bursts.set_viewer(Vector3(0.0, 0.0, 200.0))
	bursts.show_bursts(_burst(size), effects, float(effects["burst_seconds"]) * 0.6)
	var radius: float = bursts.shell(0).scale.x if bursts.shell(0).visible else 0.0
	bursts.free()
	return radius


func test_the_shipped_curve_parses() -> String:
	var look: Dictionary = RobotBurstLook.parse(FileAccess.get_file_as_string(RobotBurstLook.DEFAULT_FILE))
	if look.has("error"):
		return "robot_burst_look.json is rejected: %s" % look["error"]
	if look != RobotBurstLook.FALLBACK:
		return "the fallback %s is not the shipped curve %s" % [RobotBurstLook.FALLBACK, look]
	if float(look["size_power"]) <= 1.0:
		return "a big robot's blast should grow faster than its body, power %s" % look["size_power"]
	return ""


func test_a_bad_curve_is_rejected_by_key() -> String:
	var cases: Dictionary[String, String] = {
		"{\"reference_m\": 0.5}": "reference_radius_m",
		"{\"reference_m\": 0.5, \"reference_radius_m\": 1.2, \"size_power\": 9, \"max_shell_m\": 9, \"min_sparks\": 1, \"max_sparks\": 2}": "size_power",
		"{\"reference_m\": 0.5, \"reference_radius_m\": 1.2, \"size_power\": 1, \"max_shell_m\": 9, \"min_sparks\": 5, \"max_sparks\": 2}": "min_sparks",
		"{\"reference_m\": 0.5, \"reference_radius_m\": 1.2, \"size_power\": 1, \"max_shell_m\": true, \"min_sparks\": 1, \"max_sparks\": 2}": "max_shell_m",
		"{\"reference_m\": 0.5, \"reference_radius_m\": 1.2, \"size_power\": 1, \"max_shell_m\": 9, \"min_sparks\": 1.5, \"max_sparks\": 2}": "min_sparks",
		"{\"wobble\": 1}": "wobble",
	}
	for text: String in cases:
		var look: Dictionary = RobotBurstLook.parse(text)
		if not look.has("error") or not str(look["error"]).contains(cases[text]):
			return "%s gave %s, not an error naming %s" % [text, look, cases[text]]
	var file: FileAccess = FileAccess.open(SCRATCH_PATH, FileAccess.WRITE)
	file.store_string("{\"size_power\": 9}")
	file.close()
	var fallen: Dictionary = RobotBurstLook.load_or_fallback(SCRATCH_PATH)
	DirAccess.remove_absolute(ProjectSettings.globalize_path(SCRATCH_PATH))
	if fallen != RobotBurstLook.FALLBACK:
		return "a rejected file did not fall back: %s" % fallen
	return ""


func test_a_blast_grows_with_the_robot_and_is_capped_by_the_file() -> String:
	var cap: float = RobotBurstLook.FALLBACK["max_shell_m"]
	var last: float = 0.0
	var capped: bool = false
	for size: float in SIZES:
		var shell: float = _late_shell(size)
		if shell > cap + EPSILON:
			return "a robot of %.1f m bursts to %.2f m, past the file's cap of %.1f m" % [size, shell, cap]
		if shell + EPSILON < last or (shell <= last + EPSILON and last < cap - EPSILON):
			return "a robot of %.1f m bursts to %.2f m, no bigger than a smaller one's %.2f m" % [size, shell, last]
		capped = capped or shell >= cap - EPSILON
		last = shell
	if not capped:
		return "no sampled size reached the cap"
	var tighter: Dictionary = RobotBurstLook.FALLBACK.duplicate()
	tighter["max_shell_m"] = 2.0
	var bursts: RobotBursts = RobotBursts.new()
	bursts.set_burst_look(tighter)
	bursts.set_viewer(Vector3(0.0, 0.0, 200.0))
	var effects: Dictionary = RobotLook.DEFAULT_EFFECTS
	bursts.show_bursts(_burst(1.5), effects, float(effects["burst_seconds"]) * 0.6)
	var shell_now: float = bursts.shell(0).scale.x
	bursts.free()
	if absf(shell_now - 2.0) > EPSILON:
		return "with a cap of 2 m in the file the shell is %.2f m" % shell_now
	return ""


func test_the_robots_look_scale_sizes_the_blast() -> String:
	var view: RobotView = RobotView.new()
	var bursts: RobotBursts = view.find_child(RobotBursts.NODE_NAME, false, false) as RobotBursts
	var result: String = ""
	if bursts == null:
		result = "the robot view has no bursts"
	else:
		var small: Dictionary = _burst(_def_radius("needler"), "needler")[0]
		var large: Dictionary = _burst(_def_radius("warden"), "warden")[0]
		var small_m: float = bursts.blast_radius(small)
		var large_m: float = bursts.blast_radius(large)
		var drawn: float = _def_radius("warden") * float(view.look_for("warden")["scale"])
		if absf(large_m - RobotBurstLook.blast_radius(RobotBurstLook.FALLBACK, drawn)) > EPSILON:
			result = "the warden's blast of %.2f m is not sized from its drawn %.2f m" % [large_m, drawn]
		elif large_m < small_m * 2.0:
			result = "the warden's blast %.2f m is not well above the needler's %.2f m" % [large_m, small_m]
	view.free()
	return result


func test_a_big_blast_keeps_clear_of_the_eye() -> String:
	var bursts: RobotBursts = RobotBursts.new()
	var effects: Dictionary = RobotLook.DEFAULT_EFFECTS
	var result: String = ""
	for size: float in [0.25, 0.9, 4.0]:
		for distance: float in [0.3, 0.8, 1.5, 3.0, 6.0, 10.0]:
			bursts.set_viewer(Vector3(0.0, 0.0, distance))
			for share: float in [0.02, 0.2, 0.5, 0.9]:
				bursts.show_bursts(_burst(size), effects, float(effects["burst_seconds"]) * share)
				for node: MeshInstance3D in [bursts.shell(0), bursts.core(0)]:
					if node.visible and node.scale.x > distance - RobotBursts.NEAR_M + EPSILON:
						result = "a %.1f m robot's blast at %.1f m reaches the eye at %.2f m" % [size, distance, node.scale.x]
	bursts.free()
	return result


func test_a_big_blast_adds_no_light_and_no_draw_call() -> String:
	var counts: Array[Dictionary] = []
	for size: float in [0.25, 4.0]:
		var bursts: RobotBursts = RobotBursts.new()
		bursts.set_viewer(Vector3(0.0, 0.0, 200.0))
		var effects: Dictionary = RobotLook.DEFAULT_EFFECTS
		bursts.show_bursts(_burst(size), effects, float(effects["burst_seconds"]) * 0.2)
		var meshes: int = 0
		for node: Node in bursts.find_children("*", "GeometryInstance3D", true, false):
			if (node as GeometryInstance3D).visible:
				meshes += 1
		counts.append({"lights": bursts.find_children("*", "Light3D", true, false).size(),
			"drawn": meshes, "spark_bursts": bursts.sparks().shown().size()})
		bursts.free()
	for count: Dictionary in counts:
		if int(count["lights"]) != 0:
			return "a blast added a light: %s" % [counts]
	# Today's per burst: a shell, a core and one spark burst.
	if int(counts[0]["drawn"]) != 3 or counts[1] != counts[0]:
		return "a big blast draws other than a small one's shell, core and spark burst: %s" % [counts]
	return ""


func test_a_big_robot_throws_more_and_faster_sparks_within_the_file() -> String:
	var look: Dictionary = RobotBurstLook.FALLBACK
	var small: int = RobotBurstLook.spark_count(look, RobotBurstLook.blast_radius(look, 0.25), RobotBursts.SPARK_COUNT)
	var large: int = RobotBurstLook.spark_count(look, RobotBurstLook.blast_radius(look, 0.9), RobotBursts.SPARK_COUNT)
	var huge: int = RobotBurstLook.spark_count(look, RobotBurstLook.blast_radius(look, 10.0), RobotBursts.SPARK_COUNT)
	if large <= small:
		return "a big robot throws %d sparks, a small one %d" % [large, small]
	if small < int(look["min_sparks"]) or huge != int(look["max_sparks"]):
		return "spark counts %d and %d are outside %s..%s" % [small, huge, look["min_sparks"], look["max_sparks"]]
	return ""


static func _def_radius(id: String) -> float:
	var def: RobotDef = RobotDef.parse_json(FileAccess.get_file_as_string("res://data/robots/%s.json" % id))
	return def.radius if def != null else 0.0
