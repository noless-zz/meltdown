extends RefCounted

## The shared picture helper (#3204, DEV-6, DEV-8): it hands over the place of a
## node moved in the same frame before it draws, says "skipped" with the reason
## where nothing is drawn, and lets frames pass between a change and its picture.
## No check may draw and save by a copy of its own.

const FOLDER: String = "acceptance_picture_test"
const FILE: String = "moved.png"
const Probe: GDScript = preload("res://tests/picture_place_probe.gd")
const CHECKS_DIR: String = "res://acceptance/checks"
## The checks whose pictures were stale: they change the scene in one step and
## photograph it in a later one.
const OVER_FRAMES: Array[String] = ["canopy_bars", "console_readouts", "coop_run", "coop_station", "coop_rejoin",
	"coop_leave", "coop_leave_shaft", "coop_suspend", "coop_mute", "menu_look", "menu_plate", "menu_skin", "fit_on_ship", "base_hops",
	"secondary_sight", "console_gauges", "console_alarm", "station_distance", "slot_popup_sides", "base_walk", "base_walk_reach"]


static func _runner(main: Node) -> AcceptanceRunner:
	var runner: AcceptanceRunner = AcceptanceRunner.new()
	runner.main = main
	return runner


func test_a_node_moved_in_the_same_frame_is_handed_over_before_the_picture() -> String:
	var output: Array = []
	OS.execute(OS.get_executable_path(), ["--headless", "--path", ProjectSettings.globalize_path("res://"),
		"-s", (Probe as GDScript).resource_path], output, true)
	var said: String = ""
	for line: String in "".join(PackedStringArray(output)).split("\n"):
		if line.begins_with(Probe.PLACE_LINE):
			said = line.strip_edges()
	var want: String = "%s %s %s" % [Probe.PLACE_LINE, Vector3.ZERO, Probe.PLACE]
	return "" if said == want else "the renderer was told '%s', not '%s'" % [said, want]


func test_a_scene_outside_the_tree_is_left_alone() -> String:
	var top: Node3D = Node3D.new()
	top.add_child(Node3D.new())
	AcceptancePicture.settle(top)
	AcceptancePicture.settle(null)
	top.free()
	return ""


func test_where_nothing_is_drawn_the_picture_is_skipped_with_the_reason() -> String:
	if DisplayServer.get_name() != "headless":
		return ""
	var top: Node3D = Node3D.new()
	var runner: AcceptanceRunner = _runner(top)
	runner.screenshots.grab = func() -> Variant: return Image.create_empty(2, 2, false, Image.FORMAT_RGB8)
	var taken: Dictionary = AcceptancePicture.take(runner, FOLDER, FILE)
	var plain: String = AcceptancePicture.note(runner, FOLDER, FILE)
	var named: String = AcceptancePicture.note(runner, FOLDER, FILE, true)
	runner.free()
	top.free()
	if taken != {"skipped": AcceptancePicture.NO_DISPLAY}:
		return "a headless picture gave %s" % taken
	if plain != "skipped: headless display, nothing is drawn" or named != "skipped moved.png: headless display, nothing is drawn":
		return "it says '%s' and '%s'" % [plain, named]
	return ""


func test_a_saved_picture_is_named_by_its_path() -> String:
	var said: String = AcceptancePicture.said({"path": "user://a.png"}, FILE)
	return "" if said == "user://a.png" else "it says '%s'" % said


## A label builds its letters as the frame ends, so the change and its picture
## must not be in one.
func test_frames_are_drawn_between_the_change_and_its_picture() -> String:
	var top: Node3D = Node3D.new()
	var runner: AcceptanceRunner = _runner(top)
	var base: AcceptanceDrawnBase = AcceptanceDrawnBase.new()
	base.runner = runner
	var hook: AcceptanceFrameHook = AcceptanceFrameHook.new()
	var seen: Dictionary[String, int] = {}
	base.run(hook, AcceptancePicture.show_and_take(base, FOLDER, FILE, "shot", func() -> String:
		seen["shown"] = seen["frame"]
		return ""))
	for frame: int in 20:
		seen["frame"] = frame
		hook.advance()
		if base.measured.has("shot") and not seen.has("taken"):
			seen["taken"] = frame
	runner.free()
	top.free()
	if not seen.has("shown") or not seen.has("taken") or not base.done:
		return "the change or its picture never came: %s" % seen
	var between: int = seen["taken"] - seen["shown"]
	return "" if between >= AcceptanceDrawnBase.SETTLE_FRAMES else "the picture came %d frames after the change" % between


func test_the_stale_pictures_are_taken_over_drawn_frames() -> String:
	for check: String in OVER_FRAMES:
		if not AcceptanceCheckFiles.frame_work().has(check):
			return "%s photographs in the frame that changes the scene: %s" % [check, AcceptanceCheckFiles.problem()]
	return ""


## A step waits for the check before it on the same screen, and no longer.
func test_run_after_waits_for_the_other_check_to_be_through() -> String:
	var hook: AcceptanceFrameHook = AcceptanceFrameHook.new()
	var first: AcceptanceDrawnBase = AcceptanceDrawnBase.new()
	var second: AcceptanceDrawnBase = AcceptanceDrawnBase.new()
	hook.results["first"] = first
	var ran: Array[String] = []
	second.run_after("first", hook, [func() -> String:
		ran.append("second")
		return ""] as Array[Callable])
	for frame: int in 10:
		hook.advance()
	var early: bool = not ran.is_empty()
	first.problem = "it failed"
	for frame: int in 10:
		hook.advance()
	if early or ran != ["second"] or not second.done:
		return "ran early: %s, in the end: %s" % [early, ran]
	return ""


## A function that both draws and saves is a copy of the helper.
func test_no_check_draws_and_saves_by_itself() -> String:
	for file: String in DirAccess.get_files_at(CHECKS_DIR):
		if not file.ends_with(".gd"):
			continue
		for body: String in FileAccess.get_file_as_string(CHECKS_DIR.path_join(file)).split("\nstatic func "):
			if body.contains("force_draw(") and body.contains("save_png("):
				return "%s: %s takes its picture without AcceptancePicture" % [file, body.get_slice("(", 0)]
	return ""
