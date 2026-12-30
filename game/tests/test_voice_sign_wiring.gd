extends RefCounted

## The talk sign and the lobby's microphone row on the real microphone permission
## (#3271, MP-9, ARC-3): why nothing goes out, the row's words and what a press of it
## does. The step `coop_talk_sign` shows the sign over a real game.

const Check: GDScript = preload("res://acceptance/checks/coop_talk_sign_check.gd")


## The system's side: what it allows, what was asked, and whether it still asks.
class System extends RefCounted:
	var granted: bool = false
	var asked: int = 0
	var asks_again: bool = true
	var permission: VoiceMicPermission = VoiceMicPermission.new(func() -> bool: return granted, _ask,
		func() -> bool: return asks_again)

	func _ask() -> bool:
		asked += 1
		return granted

	func answer(yes: bool) -> void:
		granted = yes
		permission.answered(VoiceMicPermission.ANDROID_PERMISSION, yes)


## A voice in a co-op game that no host has let in, on a clock of its own.
class Game extends RefCounted:
	var system: System = System.new()
	var voice: VoiceWiring = VoiceWiring.new()
	var world: Node3D = Node3D.new()
	var session: LocalSession = LocalSession.new()
	var now: float = 10.0

	func _init() -> void:
		voice.attach(world, system.permission, world)
		voice.clock = func() -> float: return now

	func join() -> void:
		session.hosted = HostedCoop.new()
		session.hosted.client = NetClient.new(Sim.new(1, 2))
		voice.update(session)
		voice.capture.stop()
		voice.capture = Check.Spoken.new()

	func frame(talking: bool, seconds: float = 0.02) -> String:
		now += seconds
		voice.talk.talking = talking
		voice.update(session)
		return voice.sign_state.words if voice.sign.visible else "hidden"


func _in_game(judge: Callable) -> String:
	var game: Game = Game.new()
	var problem: String = judge.call(game)
	game.session.hosted = null
	game.voice.update(game.session)
	game.world.free()
	return problem


func test_never_in_solo_and_gone_with_the_game() -> String:
	return _in_game(func(game: Game) -> String:
		if game.frame(true) != "hidden":
			return "it shows in solo"
		game.join()
		if game.frame(true) == "hidden":
			return "it does not show in co-op"
		game.session.hosted = null
		return "" if game.frame(true) == "hidden" else "it stays after the game")


func test_the_permission_is_told_as_it_changes() -> String:
	return _in_game(func(game: Game) -> String:
		game.join()
		var said: Array[String] = [game.frame(true)]
		game.system.answer(false)
		said.append(game.frame(true))
		game.frame(false)
		game.system.asks_again = false
		game.frame(true)  # A new hold asks again, and the system answers without a question.
		game.system.answer(false)
		said.append(game.frame(true))
		game.frame(false)
		game.system.granted = true  # In the settings.
		said.append(game.frame(true))
		game.now += 0.3
		said.append(game.frame(true))
		var wanted: Array[String] = [VoiceSignState.ASKED, VoiceSignState.REFUSED, VoiceSignState.CLOSED, "",
			VoiceSignState.NO_FRAMES]  # No host takes this client's frames.
		return "" if said == wanted else "it said %s" % [said])


func test_a_build_without_voice_says_so() -> String:
	return _in_game(func(game: Game) -> String:
		game.join()
		game.voice.capture.available = false
		var said: String = game.frame(true)
		return "" if said == VoiceSignState.NO_VOICE else "it said \"%s\"" % said)


func test_the_gripped_controls_leave_the_microphone_open() -> String:
	var talk: VoiceTalkHold = VoiceTalkHold.new()
	talk.read({}, true)
	if not talk.talking or not talk.always_open:
		return "gripped: talking %s, open %s" % [talk.talking, talk.always_open]
	talk.read({"left_grip": 1.0, "right_grip": 1.0}, false)
	return "" if talk.talking and not talk.always_open else "held grips count as an open microphone"


func test_the_capture_says_how_loud_its_frames_are() -> String:
	var capture: VoiceCapture = VoiceCapture.new()
	if not capture.available:
		return "the TwoVoIP extension is missing: run tools/fetch_twovoip.sh, then import the project"
	capture.talking = true
	for peak: float in [0.5, 0.02]:
		var samples: PackedVector2Array = PackedVector2Array()
		samples.resize(int(capture.encoder.call("get_audiosamplesize")))
		for index: int in samples.size():
			samples[index] = Vector2.ONE * peak * sin(index * 0.1)
		capture.encoder.call("push_chunk", samples)
		capture.take_frames()
		if absf(capture.loudest - peak) > peak * 0.05:
			return "a voice of %.2f is %.3f loud" % [peak, capture.loudest]
	capture.take_frames()
	return "" if capture.loudest == 0.0 else "no frame is %.3f loud" % capture.loudest


func test_the_lobby_row_says_whether_the_microphone_is_allowed_and_asks() -> String:
	var system: System = System.new()
	var station: CoopStation = _lobby(system.permission)
	var said: Array[String] = [_row(station)]
	station.press(CoopStationRows.MICROPHONE)
	said.append(_row(station))
	system.answer(false)
	said.append(_row(station))
	system.asks_again = false
	station.press(CoopStationRows.MICROPHONE)
	system.answer(false)
	said.append(_row(station))
	if system.asked != 2:
		return "two presses asked %d times" % system.asked
	system.granted = true
	station.changed = false
	station.poll(2.0)
	said.append(_row(station))
	var wanted: Array[String] = ["Microphone: not asked yet", "Microphone: asking", "Microphone: not allowed",
		"Microphone: not allowed (Allow it in the Quest's app settings)", "Microphone: allowed, off"]
	if said != wanted:
		return "the row read %s" % [said]
	return "" if station.changed else "the station was not redrawn when the settings allowed it"


## The lobby shows the selected row and the one over it, and every pilot stops on Ready.
func test_the_row_is_over_ready_and_only_with_a_permission() -> String:
	var station: CoopStation = _lobby(System.new().permission)
	var actions: Array = station.rows().map(func(row: Dictionary) -> String: return row["action"])
	var at: int = actions.find(CoopStationRows.READY)
	if at < 1 or actions[at - 1] != CoopStationRows.MICROPHONE:
		return "the rows are %s" % [actions]
	station.microphone.permission = null
	return "" if _row(station) == "" else "a station without a microphone shows \"%s\"" % _row(station)


func _lobby(permission: VoiceMicPermission) -> CoopStation:
	var station: CoopStation = CoopStation.new(func() -> String: return "")
	station.microphone.permission = permission
	station.lobby = CoopLobby.new()
	station.lobby.my_id = station.lobby.join("Noa", "")
	station.show_screen(CoopStationRows.LOBBY)
	return station


## The row's words, with its reason, and "off" when it cannot be pressed; "" for no row.
func _row(station: CoopStation) -> String:
	for row: Dictionary in station.rows():
		if row["action"] == CoopStationRows.MICROPHONE:
			var reason: String = " (%s)" % row["detail"] if row.has("detail") else ""
			return row["text"] + reason + ("" if row["enabled"] else ", off")
	return ""
