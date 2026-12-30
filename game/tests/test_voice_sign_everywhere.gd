extends "res://tests/remark_scene_checks.gd"

## The talk sign, and the names of who talks (#3272), are seen wherever talking works
## (#3271, MP-9, CMF-8): in the mine on
## every preset, on an end screen, at the shaft choice and in the control
## room, the head camera draws it over all else there. What it says is tested apart.

const MARK_CHECKS: GDScript = preload("res://tests/remark_mark_checks.gd")
const Watch: GDScript = preload("res://tests/test_coop_watch.gd")


## Has `sign` say that the microphone is not allowed, which shows most of its parts,
## and then that the voice goes out, while `names` lists three pilots, one of them far
## away. What hides or covers a part in `main`, or "".
func _seen(main: Node, sign: VoiceSign, names: VoiceTalkersSign) -> String:
	if sign == null or names == null:
		return "there is no sign"
	names.show_talking([1, 2, 3] as Array[int], [2] as Array[int])
	var state: VoiceSignState = VoiceSignState.new(sign.look)
	var parts: Array[GeometryInstance3D] = [sign.microphone, sign.stroke, sign.bars, sign.label]
	var rows: Array[GeometryInstance3D] = []
	rows.append_array(names.icons)
	rows.append_array(names.names)
	var all: Array[GeometryInstance3D] = parts + rows  # Side by side: `test_voice_talkers` holds them apart.
	for trouble: String in [VoiceSignState.REFUSED, ""]:
		state.read(true, false, 1, 0.3, trouble, 1.0)
		sign.show_state(state)
		for part: GeometryInstance3D in all:
			var problem: String = MARK_CHECKS.shown_problem(main, part, all) if part.visible or rows.has(part) else ""
			if problem != "":
				return "%s: %s" % [part, problem]
	return "" if rows.size() == 6 else "three names have %d parts" % rows.size()


func _both_seen(main: Node) -> String:
	var voice: VoiceWiring = main.get("voice") as VoiceWiring
	return _seen(main, voice.sign, voice.who.sign)


func test_in_the_mine_on_every_preset_and_on_the_end_screen() -> String:
	for preset: int in [1, 2, 3, 4]:
		var main: Node = _main(preset)
		_frames(main, {}, 10)
		var problem: String = _both_seen(main)
		if problem == "" and preset == 1:
			_lose(main)
			problem = _both_seen(main) if (main.get("destroyed") as DestroyedWiring).sequence.line_shown() \
				else "the end screen never showed"
		_done(main)
		if problem != "":
			return "preset %d: %s" % [preset, problem]
	return ""


func test_at_the_shaft_choice() -> String:
	var main: Node = _main()
	_frames(main, {}, 10)
	var choice: ShaftChoiceWiring = (main.get("destroyed") as DestroyedWiring).escape.choice
	choice.dig = null  # The panel alone.
	var problem: String = "" if choice.open((main.get("level_start") as LevelStart).run, {}) else "the shaft choice did not open"
	if problem == "":
		_frames(main, {}, 5)
		problem = _both_seen(main)
	_done(main)
	return problem


func test_in_the_control_room() -> String:
	var watching: RefCounted = Watch.Watching.new()
	var problem: String = watching.start()
	if problem == "" and not watching.in_room():
		problem = "the control room never came"
	if problem == "":
		var camera: Camera3D = Camera3D.new()
		camera.name = "Camera"
		watching.seat.rig.add_child(camera)
		problem = _seen(watching.seat.world, VoiceSign.hang_under(camera, VoiceSignLook.new()),
			VoiceTalkersSign.hang_under(camera, VoiceTalkersLook.new()))
	watching.stop()
	return problem
