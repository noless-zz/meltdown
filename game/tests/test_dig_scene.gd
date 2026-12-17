extends RefCounted

## The carrier's dig between a run's levels (#1959, RUN-1, RUN-3, CRW-2,
## CMF-3, CMF-8, ARC-3, MP-2): it plays at least its least time and until the
## next level's load is done, the depth readout counts from the level escaped
## to the next one, the rock moves every frame until it stops (#2542), and on the still
## presets the hangar holds still around a camera nothing moves.

const FRAME: float = 1.0 / 72.0


static func _write(path: String, values: Dictionary) -> void:
	var file: FileAccess = FileAccess.open(path, FileAccess.WRITE)
	file.store_string(JSON.stringify(values))
	file.close()


static func _shipped() -> Dictionary:
	return JSON.parse_string(FileAccess.get_file_as_string(DigScene.DEFAULT_FILE))


func test_the_shipped_look_loads_and_keeps_preset_1_still() -> String:
	var look: Dictionary = DigScene.load_file()
	if look.has("error"):
		return "the shipped dig scene is rejected: %s" % look["error"]
	var scene: DigScene = DigScene.new(look)
	var result: String = ""
	if not scene.still_for(1) or scene.still_for(2) or scene.still_for(3) or scene.still_for(4):
		result = "preset 1 must be still and presets 2 to 4 judder"
	scene.free()
	return result


func test_a_look_that_moves_preset_1_or_hides_the_depth_is_rejected() -> String:
	var path: String = "user://t1959_dig.json"
	var values: Dictionary = _shipped()
	values["still_presets"] = [2]
	_write(path, values)
	var look: Dictionary = DigScene.load_file(path)
	if not look.has("error") or not "preset 1" in str(look["error"]) or not (look["still_presets"] as Array).has(1.0):
		DirAccess.remove_absolute(path)
		return "a look that judders preset 1 was accepted: %s" % look.get("error", "")
	values = _shipped()
	values["readout_format"] = "DEPTH"
	_write(path, values)
	look = DigScene.load_file(path)
	DirAccess.remove_absolute(path)
	if not look.has("error") or not "%d" in str(look["error"]):
		return "a readout without the depth was accepted: %s" % look.get("error", "")
	return ""


func test_a_port_nearer_than_the_shaft_panel_is_rejected() -> String:
	var path: String = "user://t1959_dig_near.json"
	var values: Dictionary = _shipped()
	values["port_distance_m"] = 1.0
	_write(path, values)
	var look: Dictionary = DigScene.load_file(path)
	DirAccess.remove_absolute(path)
	return "" if look.has("error") and "port_distance_m" in str(look["error"]) else "a port at 1 m was accepted"


func test_the_dig_lasts_at_least_min_seconds_and_until_the_load_is_done() -> String:
	var motion: DigMotion = DigMotion.new(DigScene.load_file())
	if motion.done(true) != true:
		return "a dig that is not playing must count as done"
	motion.start(true, 1, 2)
	motion.advance(motion.min_seconds - FRAME)
	if motion.done(false):
		return "the dig could end before min_seconds"
	motion.advance(FRAME * 2.0)
	if motion.done(true):
		return "the dig could end while the next level still loads"
	if not motion.done(false):
		return "the dig does not end once min_seconds passed and the load is done"
	return ""


func test_the_readout_counts_from_the_level_escaped_to_the_next() -> String:
	var scene: DigScene = DigScene.new(DigScene.load_file())
	scene.start(1, Transform3D.IDENTITY, 3, 4)
	var result: String = ""
	if scene.readout_text() != "DEPTH 3":
		result = "the dig starts showing %s, not DEPTH 3" % scene.readout_text()
	var t: float = 0.0
	while result == "" and t < scene.motion.arrive_seconds - FRAME:
		scene.advance(FRAME)
		scene.show_frame()
		t += FRAME
		if scene.readout_text() != "DEPTH 3":
			result = "at %.2f s, before arriving, the readout shows %s" % [t, scene.readout_text()]
	scene.advance(FRAME * 2.0)
	scene.show_frame()
	if result == "" and scene.readout_text() != "DEPTH 4":
		result = "on arriving the readout shows %s, not DEPTH 4" % scene.readout_text()
	scene.free()
	return result


func test_the_rock_moves_every_frame_until_it_stops_and_wraps_inside_its_band() -> String:
	var scene: DigScene = DigScene.new(DigScene.load_file())
	scene.start(1, Transform3D.IDENTITY, 1, 2)
	var spacing: float = float(scene.look["rock_spacing_m"])
	var band: float = spacing * float(scene.look["rock_strip_count"]) * 0.5
	var last: PackedFloat32Array = scene.strip_heights()
	var result: String = ""
	for i: int in floori(scene.motion.stop_end() / FRAME):
		scene.advance(FRAME)
		scene.show_frame()
		var now: PackedFloat32Array = scene.strip_heights()
		if now == last:
			result = "frame %d: the rock did not move" % i
		for y: float in now:
			if absf(y) > band + 0.001:
				result = "frame %d: a rock strip at %.2f m left its band of %.2f m" % [i, y, band]
		if result != "":
			break
		last = now
	scene.free()
	return result


func test_a_still_preset_moves_only_the_rock_and_never_the_scene() -> String:
	var eye: Transform3D = Transform3D(Basis(Vector3.UP, 0.7), Vector3(0.2, 1.6, -0.1))
	var scene: DigScene = DigScene.new(DigScene.load_file())
	scene.start(1, eye, 1, 2)
	var placed: Transform3D = scene.transform
	var hangar: Node3D = scene.get_node("Hangar") as Node3D
	var result: String = ""
	for i: int in 360:
		scene.advance(FRAME)
		scene.show_frame()
		if scene.transform != placed or hangar.transform != Transform3D.IDENTITY:
			result = "frame %d: on preset 1 the scene or the hangar moved" % i
			break
	if result == "":
		scene.start(2, eye, 1, 2)
		var moved: bool = false
		for i: int in 72:
			scene.advance(FRAME)
			scene.show_frame()
			moved = moved or hangar.position.y != 0.0
			if hangar.basis != Basis.IDENTITY or absf(hangar.position.y) > float(scene.look["judder_m"]) + 0.0001:
				result = "frame %d: on preset 2 the hangar turned or judders past judder_m" % i
				break
		if result == "" and not moved:
			result = "on preset 2 the hangar never judders"
	scene.free()
	return result


func test_every_piece_lies_beyond_the_shaft_panel() -> String:
	var scene: DigScene = DigScene.new(DigScene.load_file())
	var panel: float = (ShaftPanelLook.load_file()["title_position_m"] as Vector3).length()
	var nearest: float = scene.piece_distances()[0]
	scene.free()
	return "" if nearest > panel else "a piece of the dig lies %.2f m away, the panel %.2f m" % [nearest, panel]


func test_the_shaft_choice_plays_the_dig_from_the_escaped_depth_and_hides_it_on_close() -> String:
	var run: RunWiring = RunWiring.new(12345)
	var choice: ShaftChoiceWiring = ShaftChoiceWiring.new()
	var rig: Node3D = Node3D.new()
	choice.attach(rig)
	var result: String = ""
	if not choice.open(run, {}):
		result = "run 12345 offers no shaft after its first level"
	else:
		choice.update(run, false, Transform3D.IDENTITY, true, FRAME)
		if not choice.dig.playing() or not choice.dig.visible:
			result = "the dig is not playing after the escape press"
		elif choice.dig.motion.from_depth != 1 or choice.dig.motion.to_depth != 2:
			result = "the dig goes from %d to %d, not 1 to 2" % [choice.dig.motion.from_depth, choice.dig.motion.to_depth]
		elif not choice.dig.motion.still:
			result = "without a comfort wiring the dig must be still, as on preset 1"
		else:
			var before: float = choice.dig.motion.elapsed
			choice.update(run, true, Transform3D.IDENTITY, true, FRAME)
			if choice.dig.motion.elapsed != before:
				result = "the dig moved on while the session was paused"
			choice.close()
			if result == "" and (choice.dig.playing() or choice.dig.visible):
				result = "the dig still shows after the panel closed"
	rig.free()
	return result


func test_the_dig_takes_the_preset_from_the_comfort_wiring() -> String:
	var run: RunWiring = RunWiring.new(12345)
	var choice: ShaftChoiceWiring = ShaftChoiceWiring.new()
	choice.comfort = ComfortWiring.new(LatestInputSource.new(), ThumbstickMapping.new())
	choice.comfort.set_preset(2)
	var rig: Node3D = Node3D.new()
	choice.attach(rig)
	choice.open(run, {})
	choice.update(run, false, Transform3D.IDENTITY, true, FRAME)
	var still: bool = choice.dig.motion.still
	rig.free()
	return "" if not still else "preset 2 got the still hangar"


## One frame of the shaft choice with A held or not; returns update's answer.
static func _press(choice: ShaftChoiceWiring, run: RunWiring, a: bool) -> bool:
	var values: Dictionary = ControllerSampler.idle_values()
	values["buttons"] = {DestroyedWiring.RESTART_BUTTON: true} if a else {}
	choice.read(values)
	return choice.update(run, false, Transform3D.IDENTITY, true, FRAME)


func test_the_dig_plays_before_the_panel_which_takes_no_press_until_the_least_time() -> String:
	var run: RunWiring = RunWiring.new(12345)
	var choice: ShaftChoiceWiring = ShaftChoiceWiring.new()
	var rig: Node3D = Node3D.new()
	choice.attach(rig)
	var result: String = ""
	if not choice.open(run, {}):
		result = "run 12345 offers no shaft after its first level"
	else:
		var least: float = choice.dig.motion.min_seconds
		var frames: int = 0
		while result == "" and not choice.choosing() and frames < 1000:
			# A pressed and released every other frame: none of it may confirm during the dig.
			if _press(choice, run, frames % 2 == 1):
				result = "a confirm %.2f s into the dig restarted the level" % choice.dig.motion.elapsed
			elif not choice.choosing() and choice.panel.visible:
				result = "the shaft panel shows %.2f s into the dig, before its least time" % choice.dig.motion.elapsed
			elif not choice.dig.visible:
				result = "the dig is not in view before the panel"
			frames += 1
		if result == "" and not choice.choosing():
			result = "the panel never opened after the dig"
		elif result == "" and choice.dig.motion.elapsed < least - 0.0001:
			result = "the panel opened after %.2f s of dig, least %.2f s" % [choice.dig.motion.elapsed, least]
		elif result == "" and run.state.current_shaft() != "":
			result = "a shaft was taken during the dig"
		if result == "":
			_press(choice, run, false)
			if not choice.panel.visible or not choice.dig.visible:
				result = "after the dig the panel (%s) and dig (%s) must both show" % [choice.panel.visible, choice.dig.visible]
			elif not _press(choice, run, true):
				result = "A after the dig did not take the shaft"
	rig.free()
	return result


func test_a_held_through_the_dig_does_not_confirm_when_the_panel_appears() -> String:
	var run: RunWiring = RunWiring.new(12345)
	var choice: ShaftChoiceWiring = ShaftChoiceWiring.new()
	var rig: Node3D = Node3D.new()
	choice.attach(rig)
	choice.open(run, {})
	var result: String = ""
	var frames: int = 0
	# Well past the least time, so the panel has been open for many frames too.
	var count: int = ceili(choice.dig.motion.min_seconds / FRAME) * 2
	while result == "" and frames < count:
		if _press(choice, run, true):
			result = "A held since the escape press confirmed after %d frames" % frames
		frames += 1
	rig.free()
	return result
