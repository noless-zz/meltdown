extends RefCounted

## The cues, the robots' voices, the sounds of the base, the menu and the shaft
## choice, and the low-hull tone (#3249, CMB-2) name a file that does not load once in the log, as the looping
## players do (#3205, AUD-1, AUD-2, DEV-6), and every file the shipped sound
## tables name is there. The paths differ from test to test, since what failed
## is remembered for the whole game.

const Files := preload("res://tests/test_sound_file.gd")
const LINE: String = Files.LINE
const NO_SOUND: String = Files.NO_SOUND
const PLAYS: int = 100
## Players made one after the other: what one found out, the next one knows.
const PLAYERS: int = 2
const AUDIO_DIR: String = "res://data/audio"


## The shipped table `file` as text, the rows of `group` in `bad` naming those files instead.
static func _with(file: String, group: String, bad: Dictionary[String, String]) -> String:
	var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(file))
	for row: String in bad:
		data[group][row]["sound"] = bad[row]
	return JSON.stringify(data)


## "" when `streams` is silent for each row of `bad` and has every other sound.
static func _silent(streams: Dictionary[String, AudioStream], bad: Dictionary[String, String]) -> String:
	for row: String in streams:
		if (streams[row] == null) != bad.has(row):
			return "%s has %s" % [row, streams[row]]
	return "" if streams.has_all(bad.keys()) else "only %s were read" % [streams.keys()]


static func _capture() -> LogCapture:
	var log_lines: LogCapture = LogCapture.new()
	log_lines.start()
	return log_lines


static func _verdict(result: String, bad: Dictionary[String, String], log_lines: LogCapture) -> String:
	var once: String = Files._once_each(bad.values(), log_lines.stop(LINE))
	return result if result != "" else once


func test_cues_try_a_bad_file_once() -> String:
	var bad: Dictionary[String, String] = {"SHIP_HIT": "res://no/such/cue.wav", "ROBOT_HIT": NO_SOUND % "cues"}
	var table: SoundCueTable = SoundCueTable.parse(_with(SoundCueTable.DEFAULT_FILE, "cues", bad))
	if table.error != "":
		return table.error
	var log_lines: LogCapture = _capture()
	var result: String = ""
	for number: int in PLAYERS:
		var cues: SoundCues = SoundCues.new(table)
		for time: int in PLAYS:
			for cue: String in bad:
				if cues.play(SoundCueHit.new(cue, Vector3.ZERO, 100.0)):
					result = "%s played" % cue
		if cues.player_count() != 0:
			result = "a silent cue took a player"
		if not cues.play(SoundCueHit.new("ROBOT_DESTROYED", Vector3.ZERO, 100.0)):
			result = "the good cue did not play"
		cues.free()
	return _verdict(result, bad, log_lines)


func test_robot_voices_try_a_bad_file_once() -> String:
	var bad: Dictionary[String, String] = {"drone": "res://no/such/voice.wav", "hauler": NO_SOUND % "robot_voices"}
	var table: RobotVoiceTable = RobotVoiceTable.parse(_with(RobotVoiceTable.DEFAULT_FILE, "voices", bad))
	if table.error != "":
		return table.error
	var robots: Array[RobotState] = []
	for id: String in ["drone", "hauler", "glider"]:
		var def: RobotDef = RobotDef.new()
		def.id = id
		robots.append(RobotState.new(def, Vector3(float(robots.size() + 1), 0.0, 0.0)))
	var log_lines: LogCapture = _capture()
	var result: String = ""
	for number: int in PLAYERS:
		var voices: RobotVoices = RobotVoices.new(table)
		voices.enabled = true  # Outside the tree it makes its players but sounds nothing.
		for time: int in PLAYS:
			voices.follow(robots, Vector3.ZERO, null)
			for index: int in voices.player_count():
				var type_id: String = voices.player_type(index)
				if (voices.player(index).stream == null) != bad.has(type_id):
					result = "%s has %s" % [type_id, voices.player(index).stream]
			if voices.sounding() != robots.size():
				result = "%d voices for %d robots" % [voices.sounding(), robots.size()]
			voices.reset()  # So that the next time starts each loop again.
		voices.free()
	return _verdict(result, bad, log_lines)


func test_base_sounds_try_a_bad_file_once() -> String:
	var bad: Dictionary[String, String] = {"point": "res://no/such/base.wav", "select": NO_SOUND % "hub_sounds"}
	var table: HubSoundTable = HubSoundTable.parse(_with(HubSoundTable.DEFAULT_FILE, "sounds", bad))
	if table.error != "":
		return table.error
	var log_lines: LogCapture = _capture()
	var result: String = ""
	for number: int in PLAYERS:
		var sounds: HubStationSounds = HubStationSounds.new(null, table)
		sounds.enabled = true
		for time: int in PLAYS:
			sounds.hear({}, {}, 1.0)  # Its clock, past the gap between two plays.
			for sound_name: String in bad:
				sounds.play(sound_name, "")
		if sounds.requested.size() != PLAYS * bad.size():
			result = "%d plays" % sounds.requested.size()
		elif result == "":
			result = _silent(sounds._streams, bad)
		sounds.free()
	return _verdict(result, bad, log_lines)


func test_menu_sounds_try_a_bad_file_once() -> String:
	var bad: Dictionary[String, String] = {"point": "res://no/such/menu.wav", "open": NO_SOUND % "menu_sounds"}
	var table: MenuSoundTable = MenuSoundTable.parse(_with(MenuSoundTable.DEFAULT_FILE, "sounds", bad))
	if table.error != "":
		return table.error
	var log_lines: LogCapture = _capture()
	var result: String = ""
	for number: int in PLAYERS:
		var sounds: MenuSounds = MenuSounds.new(null, table)
		sounds.enabled = true
		for time: int in PLAYS:
			for sound_name: String in bad:
				sounds.play(sound_name, float(time))
		if sounds.requested.size() != PLAYS * bad.size():
			result = "%d plays" % sounds.requested.size()
		elif result == "":
			result = _silent(sounds._streams, bad)
		sounds.free()
	return _verdict(result, bad, log_lines)


func test_shaft_choice_sounds_try_a_bad_file_once() -> String:
	var bad: Dictionary[String, String] = {"point": "res://no/such/shaft.wav", "select": NO_SOUND % "shaft_sounds"}
	var table: ShaftSoundTable = ShaftSoundTable.parse(_with(ShaftSoundTable.DEFAULT_FILE, "sounds", bad))
	if table.error != "":
		return table.error
	var log_lines: LogCapture = _capture()
	var result: String = ""
	for number: int in PLAYERS:
		var sounds: ShaftChoiceSounds = ShaftChoiceSounds.new(table)
		sounds.enabled = true
		for time: int in PLAYS:
			sounds._clock = float(time)  # Past the gap between two plays.
			for sound_name: String in bad:
				if not sounds.play(sound_name):
					result = "%s was held back" % sound_name
		if result == "":
			result = _silent(sounds._streams, bad)
		sounds.free()
	return _verdict(result, bad, log_lines)


func test_the_low_hull_tone_tries_a_bad_file_once_and_keeps_its_beat() -> String:
	var bad: Dictionary[String, String] = {"gone": "res://no/such/hull.wav", "no sound": NO_SOUND % "hull_warning"}
	var log_lines: LogCapture = _capture()
	var result: String = ""
	for number: int in PLAYERS:
		for why: String in bad:
			var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(HullWarningTable.DEFAULT_FILE))
			data["sound"] = bad[why]
			var table: HullWarningTable = HullWarningTable.parse(JSON.stringify(data))
			var warning: HullWarning = HullWarning.new(table)
			warning.enabled = true
			for time: int in PLAYS:
				warning.update(0.0, table.fast_interval_s, false, Transform3D.IDENTITY)
			if table.error != "" or warning._stream != null:
				result = "%s: %s, it has %s" % [why, table.error, warning._stream]
			elif warning.requested != PLAYS:
				result = "%s: %d tones were asked for" % [why, warning.requested]
	return _verdict(result, bad, log_lines)


func test_the_shipped_low_hull_tone_is_read_and_gives_no_line() -> String:
	var log_lines: LogCapture = _capture()
	var warning: HullWarning = HullWarning.new()
	var lines: PackedStringArray = log_lines.stop(LINE)
	if warning._stream == null or warning._stream != load(warning.table.sound):
		return "the warning has %s" % warning._stream
	return "" if lines.is_empty() else "logged %s" % [lines]


func test_an_empty_path_is_silent_and_gives_no_line() -> String:
	var log_lines: LogCapture = _capture()
	var stream: AudioStream = SoundFile.read("")
	var lines: PackedStringArray = log_lines.stop(LINE)
	if stream != null or not lines.is_empty():
		return "an empty path gave %s and logged %s" % [stream, lines]
	return "an empty path is remembered as a file" if SoundFile.tries.has("") else ""


## Every table in the folder is read, so a new one is held to this too.
func test_every_sound_a_shipped_table_names_loads() -> String:
	var seen: PackedStringArray = PackedStringArray()
	for file: String in DirAccess.get_files_at(AUDIO_DIR):
		if file.get_extension() != "json":
			continue
		var paths: PackedStringArray = PackedStringArray()
		_collect(JSON.parse_string(FileAccess.get_file_as_string("%s/%s" % [AUDIO_DIR, file])), paths)
		if not paths.is_empty():
			seen.append("%s/%s" % [AUDIO_DIR, file])
		for path: String in paths:
			if not ResourceLoader.exists(path) or not load(path) is AudioStream:
				return "%s names %s, which is no sound" % [file, path]
	for table: String in [SoundCueTable.DEFAULT_FILE, RobotVoiceTable.DEFAULT_FILE, HubSoundTable.DEFAULT_FILE,
			MenuSoundTable.DEFAULT_FILE, ShaftSoundTable.DEFAULT_FILE, MusicTable.DEFAULT_FILE,
			RoomToneTable.DEFAULT_FILE, EngineSoundTable.DEFAULT_FILE, HullWarningTable.DEFAULT_FILE]:
		if not seen.has(table):
			return "no sound was found in %s" % table
	return ""


## Adds every `sound` in `value`, however deep, to `paths`.
static func _collect(value: Variant, paths: PackedStringArray) -> void:
	if value is Array:
		for item: Variant in value:
			_collect(item, paths)
	elif value is Dictionary:
		for key: Variant in value:
			if key is String and key == "sound" and value[key] is String:
				paths.append(value[key])
			else:
				_collect(value[key], paths)
