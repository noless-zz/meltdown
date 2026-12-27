extends RefCounted

## Shared constants and helpers for the tests that make remarks in the real main
## scene, on a fake microphone and clock (#2830, #3154). A base script, so each
## test file stays under the line limit while all use one copy.

const FRAME: float = 1.0 / 72.0
const FOLDER: String = "user://test_remark_everywhere"
const PROFILE_PATH: String = "user://t2830_profile.json"
const FITTING_PATH: String = "user://t2830_fitting.json"
const THREE_LEVELS: String = "{\"first_levels\": 3, \"cap\": 3, \"curve\": \"plus_one\", \"seed_salt\": 2654435769}"
const LEFT: String = "left_stick_click"
const RIGHT: String = "right_stick_click"
const CHORD: Dictionary = {"left_stick_click": true, "right_stick_click": true}

var _now: float = 100.0


func _clock() -> float:
	return _now


static func _clear() -> void:
	for path: String in [PROFILE_PATH, FITTING_PATH]:
		for each: String in [path, SafeFileWrite.temp_path(path)]:
			if FileAccess.file_exists(each):
				DirAccess.remove_absolute(each)
	if DirAccess.dir_exists_absolute(FOLDER):
		for file: String in DirAccess.get_files_at(FOLDER):
			DirAccess.remove_absolute(FOLDER.path_join(file))
		DirAccess.remove_absolute(FOLDER)


## The main scene flying level 1 of a three-level run, at comfort `preset`,
## with its remarks kept in a scratch folder on a fake microphone and clock.
func _main(preset: int = 1) -> Node:
	_clear()
	var main: Node = (load("res://main.tscn") as PackedScene).instantiate()
	main.get_node("XRRig").call("build")
	main.call("_ready")
	main.call("set_comfort_preset", preset)
	var level_start: LevelStart = main.get("level_start")
	var run: RunWiring = RunWiring.new(12345, ProfileStore.new(PROFILE_PATH), func() -> int: return 77, THREE_LEVELS)
	run.ship.fittings = FittingStore.new(FITTING_PATH)
	level_start.run = run
	level_start.source = run.level_source()
	(main.get("destroyed") as DestroyedWiring).escape.run = run
	main.call("restart_level")
	var remarks: RemarkWiring = main.get("remarks")
	remarks.store = RemarkStore.new(FOLDER)
	remarks.recorder = ChecklistFakeRecorder.new()
	remarks.picture = RemarkPicture.new(3)
	remarks.picture.grab = func() -> Variant:
		var image: Image = Image.create(8, 8, false, Image.FORMAT_RGBA8)
		image.fill(Color(0.6, 0.3, 0.2))
		return image
	remarks.clock = _clock
	return main


func _done(main: Node) -> void:
	main.free()
	_clear()


## Flies `count` frames with `buttons` held and `controls` (a stick or trigger -> its value).
func _frames(main: Node, buttons: Dictionary, count: int, controls: Dictionary = {}) -> void:
	for _frame: int in count:
		var values: Dictionary = ControllerSampler.idle_values()
		values.merge(controls, true)
		values["buttons"] = buttons.duplicate()
		main.call("apply_controls", values)
		main.call("advance_frame", FRAME)
		_now += FRAME


## Loses the ship and waits for the destroyed screen.
func _lose(main: Node) -> void:
	(main.get("session") as LocalSession).sim.ships[0].hull = 0.0
	_frames(main, {}, 360)


## Loses the ship and presses A: the hub opens.
func _to_base(main: Node) -> HubWiring:
	_lose(main)
	_frames(main, {DestroyedWiring.RESTART_BUTTON: true}, 1)
	_frames(main, {}, 1)
	return main.get("hub") as HubWiring
