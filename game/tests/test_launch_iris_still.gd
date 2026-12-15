extends RefCounted

## The launch through the iris keeps the view still on every preset (#2364,
## CMF-3, CMF-8, ARC-3): in the main scene, from the press of Launch until the
## level starts behind the full fade, the camera's transform relative to the
## cradle ship, its tracked transform and the iris view's place never change,
## with the walk stick held; the iris is seen opening and the level still
## starts dark, after the launch's own time.

const FRAME: float = 1.0 / 72.0
const PROFILE_PATH: String = "user://t2364_profile.json"
const FITTING_PATH: String = "user://t2364_fitting.json"
const ROOM_CHECK: GDScript = preload("res://acceptance/checks/hub_room_check.gd")
const PRESETS: Array[int] = [1, 2, 3, 4]


func _clean() -> void:
	for path: String in [PROFILE_PATH, FITTING_PATH]:
		for each: String in [path, SafeFileWrite.temp_path(path)]:
			if FileAccess.file_exists(each):
				DirAccess.remove_absolute(each)


func _run_main(preset: int) -> Node:
	_clean()
	var main: Node = (load("res://main.tscn") as PackedScene).instantiate()
	main.get_node("XRRig").call("build")
	main.call("_ready")
	main.call("set_comfort_preset", preset)
	var level_start: LevelStart = main.get("level_start")
	var run: RunWiring = RunWiring.new(12345, ProfileStore.new(PROFILE_PATH), func() -> int: return 77,
		"{\"first_levels\": 3, \"cap\": 3, \"curve\": \"plus_one\", \"seed_salt\": 2654435769}", false)
	run.ship.fittings = FittingStore.new(FITTING_PATH)
	level_start.run = run
	level_start.source = run.level_source()
	(main.get("destroyed") as DestroyedWiring).escape.run = run
	main.call("restart_level")
	return main


func test_nothing_moves_the_view_from_launch_to_the_fade_on_any_preset() -> String:
	for preset: int in PRESETS:
		var main: Node = _run_main(preset)
		var problem: String = _launch(main)
		main.free()
		_clean()
		if problem != "":
			return "preset %d: %s" % [preset, problem]
	return ""


func _launch(main: Node) -> String:
	var hub: HubWiring = main.get("hub")
	var verdict: Array = ROOM_CHECK.judge_open_room(main, hub, {})
	if verdict[0] != AcceptanceReport.RESULT_PASS:
		return "opening: %s" % verdict[1]
	var camera: Node3D = main.get_node("XRRig/Camera") as Node3D
	var ship: Node3D = hub.room.ship()
	var launch: HubLaunch = hub.launching
	if ship == null or launch.iris_view == null:
		return "the base has no cradle ship or no iris view"
	var ended: LocalSession = main.get("session")
	launch.start()
	var tracked: Transform3D = camera.transform
	var to_ship: Transform3D = ship.global_transform.affine_inverse() * camera.global_transform
	var placed: Transform3D = launch.iris_view.global_transform
	var opened: bool = false
	var frames: int = 0
	var cap: int = ceili(launch.fade.launch_seconds() / FRAME) + 10
	while main.get("session") == ended and frames < cap:
		_frame(main, Vector2(0.3, 1.0))  # The walk stick held: it must not walk the pilot now.
		frames += 1
		if main.get("session") != ended:
			break
		if not camera.transform.is_equal_approx(tracked):
			return "the camera's tracked transform changed at frame %d" % frames
		if not (ship.global_transform.affine_inverse() * camera.global_transform).is_equal_approx(to_ship):
			return "the camera moved relative to the ship at frame %d" % frames
		if not launch.iris_view.global_transform.is_equal_approx(placed):
			return "the iris view moved at frame %d" % frames
		if launch.fade.alpha() == 0.0 and launch.iris_view.visible and launch.iris_view.iris.openness >= 1.0:
			opened = true
	if main.get("session") == ended:
		return "the level did not start after %d frames" % frames
	if not opened:
		return "the iris was never seen open before the fade"
	if absf(frames * FRAME - launch.fade.launch_seconds()) > 2.0 * FRAME:
		return "the level started after %.2f s, expected %.2f s" % [frames * FRAME, launch.fade.launch_seconds()]
	if (main.get("fade_overlay") as FadeOverlay).get_alpha() != 1.0:
		return "the level did not start behind a full fade"
	return ""


func _frame(main: Node, stick: Vector2) -> void:
	var values: Dictionary = ControllerSampler.idle_values()
	values["left_stick"] = stick
	values["right_stick"] = stick
	main.call("apply_controls", values)
	main.call("advance_frame", FRAME)
