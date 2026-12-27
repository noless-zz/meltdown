extends RefCounted

## A sound file that does not load is tried once and named in one log line
## (#3161, AUD-3, PRF-1), whichever player asks for it and however often. The
## paths differ from test to test, since what failed is remembered for good.

const LINE: String = "it does not load: "
const FRAMES: int = 100
## A file that loads, but not as a sound.
const NO_SOUND: String = "res://data/audio/%s.json"


## Music that plays `calm` and `low` in flight, beside the shipped top layer.
static func _music(calm: String, low: String) -> MusicTable:
	var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(MusicTable.DEFAULT_FILE))
	data["layers"][0]["sound"] = calm
	data["layers"][1]["sound"] = low
	return MusicTable.parse(JSON.stringify(data))


## "" when each of `paths` was tried once and named in one of `lines`, and nothing else was.
static func _once_each(paths: Array[String], lines: PackedStringArray) -> String:
	for path: String in paths:
		if SoundFile.tries.get(path, 0) != 1:
			return "%s was tried %d times" % [path, SoundFile.tries.get(path, 0)]
		var named: int = 0
		for line: String in lines:
			named += 1 if line.contains(path) else 0
		if named != 1:
			return "%s is named in %d lines" % [path, named]
	return "" if lines.size() == paths.size() else "logged %s" % [lines]


func test_music_tries_a_bad_file_once_and_the_other_layers_play_on() -> String:
	var bad: Array[String] = ["res://no/such/music.wav", NO_SOUND % "music"]
	var table: MusicTable = _music(bad[0], bad[1])
	if table.error != "":
		return table.error
	var player: MusicPlayer = MusicPlayer.new(table)
	player.enabled = true  # Outside the tree it makes its players but sounds nothing.
	var log_lines: LogCapture = LogCapture.new()
	log_lines.start()
	var sounding: Array[String] = []
	for frame: int in FRAMES:
		sounding = player.follow(MusicMix.Mood.RUN, 1.0, ShipState.TICK_DT)
	var result: String = _once_each(bad, log_lines.stop(LINE))
	if result == "" and str(sounding) != str(["calm", "tension_low", "tension_high"]):
		result = "the mix gave %s" % [sounding]
	if result == "" and player.get_child_count() != 1:
		result = "%d layers have a player, not the good one alone" % player.get_child_count()
	if result == "" and (player.get_child(0) as AudioStreamPlayer).stream != load(table.layers[2].sound):
		result = "the layer with a player is not the good one"
	player.free()
	return result


func test_good_music_makes_every_layer_and_logs_nothing() -> String:
	var player: MusicPlayer = MusicPlayer.new()
	player.enabled = true
	var log_lines: LogCapture = LogCapture.new()
	log_lines.start()
	for frame: int in FRAMES:
		player.follow(MusicMix.Mood.RUN, 1.0, ShipState.TICK_DT)
	var lines: PackedStringArray = log_lines.stop(LINE)
	var result: String = "" if lines.is_empty() else "logged %s" % [lines]
	if result == "" and player.get_child_count() != 3:
		result = "%d of the 3 run layers have a player" % player.get_child_count()
	player.free()
	return result


## In co-op each ship's engine asks for the same files.
func test_every_engine_of_a_team_tries_a_bad_file_once() -> String:
	var bad: Array[String] = ["res://no/such/engine.wav", NO_SOUND % "engine"]
	var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(EngineSoundTable.DEFAULT_FILE))
	data["idle"]["sound"] = bad[0]
	data["thrust"]["sound"] = bad[1]
	var table: EngineSoundTable = EngineSoundTable.parse(JSON.stringify(data))
	if table.error != "":
		return table.error
	var log_lines: LogCapture = LogCapture.new()
	log_lines.start()
	var result: String = ""
	var ship: ShipState = ShipState.new()
	var none: Array[SimEvent] = []
	for number: int in 4:
		var engine: EngineSound = EngineSound.new(table)
		engine.enabled = true
		for frame: int in FRAMES:
			engine.follow(ship, ship, Transform3D.IDENTITY, none, true, ShipState.TICK_DT)
		if engine.player("idle").stream != null or engine.player("burst").stream == null:
			result = "engine %d has not only its good sounds" % number
		engine.free()
	var once: String = _once_each(bad, log_lines.stop(LINE))
	return result if result != "" else once


func test_room_tones_try_a_bad_file_once_over_two_levels() -> String:
	var bad: Array[String] = ["res://no/such/hangar.wav"]
	var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(RoomToneTable.DEFAULT_FILE))
	data["hangar"]["sound"] = bad[0]
	var table: RoomToneTable = RoomToneTable.parse(JSON.stringify(data))
	if table.error != "":
		return table.error
	var tones: RoomTones = RoomTones.new(table)
	tones.enabled = true
	var log_lines: LogCapture = LogCapture.new()
	log_lines.start()
	for level: int in 2:
		for frame: int in FRAMES:
			tones.follow(MusicMix.Mood.HUB, null, Vector3.ZERO, null, ShipState.TICK_DT)
		tones.reset()
	tones.free()
	return _once_each(bad, log_lines.stop(LINE))


func test_the_launch_sound_loads() -> String:
	var launch: LaunchSound = LaunchSound.new()
	var result: String = "" if launch.stream != null and not SoundFile.tries.has(LaunchSound.SOUND) \
		else "the launch has no sound"
	launch.free()
	return result
