extends RefCounted

## The shader warm-up of a frame_budget step (#1953, PRF-1, PRF-2): what it
## covers (every kind the test tunnel draws, and a sample of each weapon
## effect, robot, salvage look and pickup mark), that it fails when a tunnel
## material is missing, that it shows behind a black fade and goes before
## the measured window of every shipped frame step, and how kinds are told
## apart.

const TOP_RATE_HZ: float = 120.0


func _main() -> Node:
	var main: Node = (load("res://main.tscn") as PackedScene).instantiate()
	(main.get_node("TestTunnel") as TestTunnel).build()
	main.call("attach_fade_overlay")
	return main


## The list the warm-up covers: the test tunnel's kinds, and each sample group.
func test_the_warm_up_covers_the_test_tunnel_and_every_sample_group() -> String:
	var main: Node = _main()
	var warm: MaterialWarm = AcceptanceFrameWarm.gather(main)
	var tunnel: Node = main.get_node("TestTunnel")
	var problem: String = ""
	var missing: PackedStringArray = warm.missing(tunnel)
	if not missing.is_empty():
		problem = "the warm-up misses the tunnel's %s" % missing
	var samples: Node3D = AcceptanceWarmSamples.build()
	for group: String in AcceptanceWarmSamples.GROUPS:
		var theirs: MaterialWarm = MaterialWarm.new()
		theirs.add_sources(samples.get_node(group))
		if problem == "" and theirs.kinds.is_empty():
			problem = "the %s samples draw nothing" % group
		if problem == "" and not warm.missing(samples.get_node(group)).is_empty():
			problem = "the warm-up misses %s" % warm.missing(samples.get_node(group))
		theirs.free()
	samples.free()
	warm.free()
	main.free()
	return problem


## The test above bites: a warm-up without the tunnel names what it lacks.
func test_a_tunnel_material_left_out_is_named() -> String:
	var tunnel: TestTunnel = TestTunnel.new()
	tunnel.build()
	var warm: MaterialWarm = MaterialWarm.new()
	warm.add_sources(tunnel.get_node("Shell"))  # The walls but not the markers.
	var missing: PackedStringArray = warm.missing(tunnel)
	var everything: MaterialWarm = MaterialWarm.new()
	everything.add_sources(tunnel)
	var problem: String = ""
	if warm.kinds.is_empty() or missing.is_empty() or missing.size() != everything.kinds.size() - warm.kinds.size():
		problem = "%d tunnel kinds, %d warmed, missing %s" % [everything.kinds.size(), warm.kinds.size(), missing]
	everything.free()
	warm.free()
	tunnel.free()
	return problem


func test_robots_and_bolts_are_their_own_kinds() -> String:
	var samples: Node3D = AcceptanceWarmSamples.build()
	var robots: MaterialWarm = MaterialWarm.new()
	robots.add_sources(samples.get_node("robots"))
	var bolts: MaterialWarm = MaterialWarm.new()
	bolts.add_sources(samples.get_node("bolts"))
	var skins: int = 0
	for kind: String in robots.kinds:
		if kind.contains("robot_skin.gdshader"):
			skins += 1
	var problem: String = "" if skins >= 1 and bolts.kinds.size() >= 1 \
		else "robot skin kinds %d, bolt kinds %d" % [skins, bolts.kinds.size()]
	robots.free()
	bolts.free()
	samples.free()
	return problem


func test_a_colour_is_the_same_kind_and_a_switch_is_not() -> String:
	var mesh: BoxMesh = BoxMesh.new()
	var red: StandardMaterial3D = StandardMaterial3D.new()
	red.albedo_color = Color.RED
	var blue: StandardMaterial3D = StandardMaterial3D.new()
	blue.albedo_color = Color.BLUE
	blue.render_priority = 3
	var see_through: StandardMaterial3D = StandardMaterial3D.new()
	see_through.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	var many: MultiMesh = MultiMesh.new()
	if MaterialWarm.kind_of(red, mesh, 0) != MaterialWarm.kind_of(blue, mesh, 0):
		return "a colour or a draw order made a new kind"
	if MaterialWarm.kind_of(red, mesh, 0) == MaterialWarm.kind_of(see_through, mesh, 0):
		return "transparency did not make a new kind"
	if MaterialWarm.kind_of(red, mesh, 0) == MaterialWarm.kind_of(red, mesh, 0, many):
		return "drawing instanced did not make a new kind"
	red.next_pass = see_through
	if MaterialWarm.kind_of(red, mesh, 0) == MaterialWarm.kind_of(blue, mesh, 0):
		return "a next pass did not make a new kind"
	return ""


## The pieces show under the camera, past the fade, with the fade held black;
## after `warm_frames` frames they are gone.
func test_the_pieces_show_behind_a_black_fade_and_then_go() -> String:
	var main: Node = _main()
	var warm: AcceptanceFrameWarm = AcceptanceFrameWarm.load_file()
	var fade: FadeOverlay = main.get("fade_overlay")
	var camera: Node3D = main.get_node(AcceptanceFrameWarm.CAMERA_PATH)
	warm.after_tick(main)
	var problem: String = ""
	var pieces: MaterialWarm = camera.get_node_or_null(MaterialWarm.NODE_NAME) as MaterialWarm
	if pieces == null or pieces.get_child_count() != warm.kinds or warm.kinds == 0:
		problem = "no pieces under the camera after the first frame"
	elif fade.get_alpha() != 1.0 or not fade.visible:
		problem = "the fade was %s while the pieces showed" % fade.get_alpha()
	elif -(pieces.get_child(0) as Node3D).position.z <= FadeOverlay.DISTANCE:
		problem = "a piece sits in front of the fade"
	for frame: int in warm.warm_frames - 1:
		warm.after_tick(main)
	if problem == "" and (warm.warming() or camera.get_node_or_null(MaterialWarm.NODE_NAME) != null):
		problem = "the pieces were still there after %d frames" % warm.warm_frames
	var measurements: Dictionary = {}
	warm.report(measurements)
	if problem == "" and int(measurements.get(AcceptanceFrameWarm.MEASUREMENT_KEY, 0)) != warm.kinds:
		problem = "report %s" % measurements
	main.free()
	return problem


## The warm-up never lands in a measured frame: it ends inside the settle
## period of every shipped frame_budget step, even at 120 Hz.
func test_the_warm_up_ends_inside_every_frame_steps_settle() -> String:
	var warm: AcceptanceFrameWarm = AcceptanceFrameWarm.load_file()
	if warm.error != "":
		return warm.error
	var paths: Array[String] = []
	for dir: String in ["res://acceptance/suites", "res://acceptance/suites/m6"]:
		for file: String in DirAccess.get_files_at(dir):
			if file.ends_with(".json"):
				paths.append("%s/%s" % [dir, file])
	var steps: int = 0
	for path: String in paths:
		var suite: AcceptanceSuite = AcceptanceSuite.load_file(path)
		for step: AcceptanceStep in suite.steps:
			if not step.has_check(AcceptanceStep.CHECK_FRAME_BUDGET):
				continue
			steps += 1
			if warm.warm_frames / TOP_RATE_HZ >= step.settle_seconds:
				return "%s %s: %d warm frames do not fit its %s s settle" % [path, step.id, warm.warm_frames,
					step.settle_seconds]
	return "" if steps >= 2 else "only %d frame steps found" % steps


func test_a_bad_settings_file_warms_nothing() -> String:
	var path: String = "user://frame_warm_test.json"
	var main: Node = _main()
	for text: String in ["{\"warm_frames\": 0, \"distance_m\": 0.2, \"piece_m\": 0.01}",
			"{\"warm_frames\": 60, \"distance_m\": 0.05, \"piece_m\": 0.01}",
			"{\"warm_frames\": 60, \"distance_m\": 0.2}", "{\"warm_frames\": 60, \"distance_m\": 0.2, \"piece_m\": 0.01, \"x\": 1}"]:
		var file: FileAccess = FileAccess.open(path, FileAccess.WRITE)
		file.store_string(text)
		file.close()
		var warm: AcceptanceFrameWarm = AcceptanceFrameWarm.load_file(path)
		warm.after_tick(main)
		var warmed: bool = warm.warming()
		warm.end()
		if warm.error == "" or warmed:
			DirAccess.remove_absolute(path)
			main.free()
			return "%s was taken" % text
	DirAccess.remove_absolute(path)
	main.free()
	return ""
