extends RefCounted

## The talk microphone on every level of an evening and in the lobby at the base before
## and between them (MP-9, MP-2, #3270, #3299): each lobby and each game has a new
## encoder, which must be the one that hears the bus, and the microphone must be on again
## after a remark switched it off. They run in `voice_levels_probe.gd`.

const Probe: GDScript = preload("res://tests/voice_levels_probe.gd")
## Half of what 0.6 s of talking makes at 50 frames a second.
const LEAST_FRAMES: int = 15
const LEAST_LOUD: float = 0.2

static var _said: Array[Dictionary] = []
## What the probe said back at the base after a game, with no lobby yet.
static var _base: Dictionary = {}


## What the probe said of each game; it runs once for all tests here. A game's "log"
## is what was printed during it, as that is what is read after a headset session.
static func _games() -> Array[Dictionary]:
	if not _said.is_empty():
		return _said
	var output: Array = []
	OS.execute(OS.get_executable_path(), ["--headless", "--path", ProjectSettings.globalize_path("res://"),
		"-s", (Probe as GDScript).resource_path], output, true)
	var printed: Array[String] = []
	for line: String in "".join(PackedStringArray(output)).split("\n"):
		if line.begins_with(VoiceMicLog.LOG_PREFIX):
			printed.append(line.strip_edges())
		elif line.begins_with(Probe.BASE_LINE):
			_base = JSON.parse_string(line.trim_prefix(Probe.BASE_LINE))
			print("  ", line.strip_edges())
		elif line.begins_with(Probe.GAME_LINE):
			var game: Dictionary = JSON.parse_string(line.trim_prefix(Probe.GAME_LINE))
			game["log"] = printed.duplicate()
			printed.clear()
			_said.append(game)
			print("  ", line.strip_edges())
	return _said


## `judge` on every game: "" or what is wrong with it.
static func _each(judge: Callable) -> String:
	var games: Array[Dictionary] = _games()
	if games.size() != Probe.GAMES.size():
		return "%d of %d games were flown" % [games.size(), Probe.GAMES.size()]
	for game: Dictionary in games:
		var problem: String = judge.call(game)
		if problem != "":
			return "%s: %s" % [game["game"], problem]
	return ""


func test_the_tone_is_encoded_in_every_game() -> String:
	return _each(func(game: Dictionary) -> String:
		if game["encoded"] < LEAST_FRAMES:
			return "%d frames encoded" % game["encoded"]
		return "" if game["loudest"] > LEAST_LOUD else "the tone is not in the frames (%.3f)" % game["loudest"])


func test_the_bus_holds_one_encoder_and_lets_the_old_one_go() -> String:
	return _each(func(game: Dictionary) -> String:
		if game["encoders"] != 1:
			return "%d encoders on the bus" % game["encoders"]
		return "" if game["old_encoder_gone"] else "the last game's encoder is still held")


func test_at_the_base_the_bus_is_empty_and_the_encoder_let_go() -> String:
	_games()
	if _base.is_empty():
		return "the probe said nothing of the base"
	if _base["encoders"] != 0:
		return "%d encoders on the bus after the game" % _base["encoders"]
	return "" if _base["old_encoder_gone"] else "the last game's encoder is still held"


func test_the_microphone_is_on_again_after_a_remark_ends() -> String:
	return _each(func(game: Dictionary) -> String:
		return "" if game["off_frames"] == 0 else "off for %d frames of talking" % game["off_frames"])


func test_every_game_prints_the_start_once_and_no_silence() -> String:
	return _each(func(game: Dictionary) -> String:
		return "" if game["log"] == ["Meltdown: talk microphone: started"] else "the log says %s" % [game["log"]])


func test_a_second_of_talking_without_a_frame_is_logged_once() -> String:
	var said: VoiceMicLog = VoiceMicLog.new()
	said.read(true, 0, "why", 10.0)
	said.read(true, 0, "why", 10.9)
	if not said.lines.is_empty():
		return "said after 0.9 s: %s" % said.lines
	for now: float in [11.0, 11.1, 14.0]:
		said.read(true, 0, "why", now)
	var want: PackedStringArray = ["Meltdown: talk microphone: no voice frame in 1 s of talking (why)"]
	return "" if said.lines == want else "said %s" % said.lines


func test_frames_and_letting_go_start_the_second_again() -> String:
	var said: VoiceMicLog = VoiceMicLog.new()
	said.read(true, 0, "why", 0.0)
	said.read(true, 1, "why", 0.9)
	said.read(true, 1, "why", 1.8)
	said.read(false, 1, "why", 1.85)
	said.read(true, 1, "why", 1.9)
	said.read(true, 1, "why", 2.8)
	said.read(false, 1, "why", 9.0)
	return "" if said.lines.is_empty() else "said %s" % said.lines


func test_without_permission_the_log_says_so() -> String:
	var voice: VoiceWiring = VoiceWiring.new()
	var world: Node3D = Node3D.new()
	voice.attach(world, VoiceMicPermission.new(func() -> bool: return false, func() -> bool: return false))
	var now: Array[float] = [0.0]
	voice.clock = func() -> float: return now[0]
	var session: LocalSession = LocalSession.new()
	session.hosted = HostedCoop.new()
	session.hosted.client = NetClient.new(Sim.new(1, 2))
	voice.update(session)
	voice.talk.talking = true
	for second: int in 4:
		now[0] = float(second)
		voice.update(session)
	var lines: PackedStringArray = voice.mic_log.lines
	world.free()
	if lines.size() != 1 or not lines[0].contains("microphone permission: %s" % VoiceMicPermission.ASKED):
		return "said %s" % lines
	return ""
