extends RefCounted

## The frame warm-up of `m6/steep_view_frames` (#2378, PRF-1, PRF-2). In the
## owner's 12 Dec run the step compiled a pipeline at frame 401, the tick the
## climb view turns from up to down on the replay's third pass, as four draws
## came in: the exit's hangar, iris blades, ring and EXIT text at the foot of
## the shaft, which only the climb view's picture shows from there. These
## tests pin that the warm-up covers every kind the step's level draws, the
## exit's label included, and draws them through a picture viewport made like
## the climb view's on the step's preset.

const SUITE_PATH: String = "res://acceptance/suites/m6.json"
const STEP_ID: String = "steep_view_frames"
## The four draws the climb view adds looking down from the shaft (scratch
## run of the step's level and replay, ticks 400 and 401).
const DOWN_DRAWS: Array[String] = ["ExitIrisHangar", "ExitIris/Blades", "ExitMarker/Ring", "ExitMarker/Text"]


func _step() -> AcceptanceStep:
	var suite: AcceptanceSuite = AcceptanceSuite.load_file(SUITE_PATH)
	for step: AcceptanceStep in suite.steps:
		if step.id == STEP_ID:
			return step
	return null


## The scene as the step flies it: its preset, and its seed's level from its replay.
func _flown_main(step: AcceptanceStep) -> Node:
	var main: Node = (load("res://main.tscn") as PackedScene).instantiate()
	main.get_node("XRRig").call("build")
	main.call("_ready")
	main.call("set_comfort_preset", step.preset)
	var replay: Replay = Replay.load_file(step.replay_path)
	var problem: String = AcceptanceStepLevel.fly_seed(main, step.level_seed, replay,
		ReplayInputSource.new(replay, step.loop_replay))
	if problem != "":
		push_error(problem)
	main.call("advance_frame", ShipState.TICK_DT)  # Builds what the flight shows from its first frame.
	return main


func test_the_warm_up_covers_every_kind_the_steep_level_shows() -> String:
	var step: AcceptanceStep = _step()
	if step == null:
		return "no %s step in %s" % [STEP_ID, SUITE_PATH]
	var main: Node = _flown_main(step)
	var warm: MaterialWarm = AcceptanceFrameWarm.gather(main)
	var problem: String = ""
	for path: String in DOWN_DRAWS:
		var drawn: GeometryInstance3D = main.get_node_or_null(path) as GeometryInstance3D
		if drawn == null:
			problem = "the level has no %s to warm" % path
			break
		var theirs: MaterialWarm = MaterialWarm.new()
		theirs.add_sources(drawn)
		var kinds: int = theirs.kinds.size()
		theirs.free()
		var missing: PackedStringArray = warm.missing(drawn)
		if kinds == 0:
			problem = "%s is no kind the warm-up knows" % path
			break
		if not missing.is_empty():
			problem = "the warm-up misses %s's %s" % [path, missing]
			break
	if problem == "" and not warm.missing(main).is_empty():
		problem = "the warm-up misses kinds the scene draws: %s" % warm.missing(main)
	warm.free()
	main.free()
	return problem


func test_a_label_is_its_own_kind_and_gets_a_piece() -> String:
	var sign: Label3D = Label3D.new()
	sign.text = "EXIT"
	sign.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	sign.shaded = false
	var same: Label3D = sign.duplicate() as Label3D
	same.text = "OTHER"
	same.modulate = Color.RED
	var flat: Label3D = sign.duplicate() as Label3D
	flat.billboard = BaseMaterial3D.BILLBOARD_DISABLED
	var holder: Node3D = Node3D.new()
	for label: Label3D in [sign, same, flat]:
		holder.add_child(label)
	var warm: MaterialWarm = MaterialWarm.new()
	warm.add_sources(holder)
	var problem: String = ""
	if warm.kinds.size() != 2:
		problem = "three labels, two kinds of switches, made %d kinds: %s" % [warm.kinds.size(), warm.kinds.keys()]
	if problem == "":
		warm.build(0.2, 0.01)
		var piece: Label3D = warm.get_child(0) as Label3D
		if warm.get_child_count() != 2 or piece == null:
			problem = "the label kinds built %d pieces, the first a %s" % [warm.get_child_count(), warm.get_child(0)]
		elif LabelWarm.kind_of(piece) != LabelWarm.kind_of(sign) or piece.text == "":
			problem = "the piece is %s, not %s" % [LabelWarm.kind_of(piece), LabelWarm.kind_of(sign)]
		elif piece.pixel_size * piece.font_size > 0.0101 or not is_equal_approx(piece.position.z, -0.2):
			problem = "the piece is %s m tall at %s" % [piece.pixel_size * piece.font_size, piece.position]
	warm.free()
	holder.free()
	return problem


## On the step's preset the pieces are drawn through a picture viewport made
## as the climb view makes its own, held where the head camera is; both go
## after the warm-up's frames.
func test_the_climb_view_preset_warms_a_picture_like_the_climb_views() -> String:
	var step: AcceptanceStep = _step()
	var main: Node = _flown_main(step)
	var warm: AcceptanceFrameWarm = AcceptanceFrameWarm.load_file()
	var head: Node3D = main.get_node(AcceptanceFrameWarm.CAMERA_PATH)
	warm.after_tick(main)
	var made: SubViewport = main.get_node_or_null(AcceptancePictureWarm.NODE_NAME) as SubViewport
	var like: SubViewport = ClimbViewPanel.new_picture(ClimbViewMount.for_file(
		(main.get("comfort") as ComfortWiring).preset.cockpit_file).pixels)
	var problem: String = ""
	if made == null:
		problem = "preset %d warmed no picture" % step.preset
	elif made.msaa_3d != like.msaa_3d or made.size != like.size \
			or made.positional_shadow_atlas_size != like.positional_shadow_atlas_size \
			or made.render_target_clear_mode != like.render_target_clear_mode:
		problem = "the picture is not made like the climb view's"
	elif made.render_target_update_mode != SubViewport.UPDATE_ALWAYS or not warm.picture.camera.current:
		problem = "the picture does not draw"
	elif not warm.picture.camera.transform.is_equal_approx(head.transform):
		problem = "the picture's camera is at %s, the head's at %s" % [warm.picture.camera.transform.origin,
			head.transform.origin]
	like.free()
	for frame: int in warm.warm_frames - 1:
		warm.after_tick(main)
	var measurements: Dictionary = {}
	warm.report(measurements)
	if problem == "" and (main.get_node_or_null(AcceptancePictureWarm.NODE_NAME) != null or warm.picture != null):
		problem = "the picture was still there after %d frames" % warm.warm_frames
	if problem == "" and measurements.get(AcceptanceFrameWarm.PICTURE_KEY) != true:
		problem = "report %s" % measurements
	main.free()
	return problem


## A preset without the climb view warms no picture, so other frame steps pay nothing.
func test_a_preset_without_the_climb_view_warms_no_picture() -> String:
	var main: Node = (load("res://main.tscn") as PackedScene).instantiate()
	(main.get_node("TestTunnel") as TestTunnel).build()
	main.call("attach_fade_overlay")
	main.call("set_comfort_preset", 2)
	var warm: AcceptanceFrameWarm = AcceptanceFrameWarm.load_file()
	warm.after_tick(main)
	var measurements: Dictionary = {}
	warm.report(measurements)
	var problem: String = ""
	if not warm.warming() or warm.picture != null or main.get_node_or_null(AcceptancePictureWarm.NODE_NAME) != null:
		problem = "preset 2 warmed a picture, or nothing"
	elif measurements.get(AcceptanceFrameWarm.PICTURE_KEY) != false:
		problem = "report %s" % measurements
	warm.end()
	main.free()
	return problem
