extends "res://tests/voice_at_base_checks.gd"

## Two pilots over 127.0.0.1 hear each other at the base, in the game their lobby
## launches, and at the base again (#3299, MP-9, CRW-2). One is the main scene, the
## other a Co-op station whose voice is a tone.

const HELD: Dictionary = {"left_grip": 1.0, "right_grip": 1.0}
const MOST_FRAMES: int = 6000

var _mate: CoopStation = null
var _flight: CoopFlight = null


func test_a_tone_is_heard_at_the_base_in_the_game_and_at_the_base_again() -> String:
	var problem: String = _open(1)
	_mate = AcceptanceCoopRunPair._station()
	for evening: Callable in [_meet, _hear_each_other.bind("at the base"), _launch, _hear_each_other.bind("in the game"),
			_come_home, _meet, _hear_each_other.bind("at the base again")]:
		if problem == "":
			problem = evening.call()
	var level_start: LevelStart = _main.get("level_start")
	for flight: CoopFlight in [_flight, level_start.coop, level_start.coop_flown]:
		if flight != null:
			flight.stop()
	_mate.stop()
	_flight = null
	return _done(problem)


func _wait(done: Callable) -> bool:
	for frame: int in MOST_FRAMES:
		_both()
		if done.call():
			return true
		OS.delay_usec(300)
	return false


## A frame of both headsets.
func _both(controls: Dictionary = {}) -> void:
	_voice_now += ShipState.TICK_DT
	_mate.poll(ShipState.TICK_DT)
	if _flight != null:
		_flight.coop.tick()
	MENU.frame(_main, controls)


func _meet() -> String:
	_hub.coop.server_address = ""
	_hub.coop.beacon_address = "127.0.0.1"
	_hub.coop.beacon_port = 9
	if _hub.coop.press(CoopStationRows.HOST) != "":
		return "no lobby opened"
	_mate.press("%s127.0.0.1:%d" % [CoopStationRows.JOIN_LAN, _hub.coop.lobby_host.port])
	return "" if _wait(func() -> bool: return _mate.screen() == CoopStationRows.LOBBY) else "the other pilot never came in"


func _launch() -> String:
	_mate.press(CoopStationRows.READY)
	_hub.coop.press(CoopStationRows.READY)
	_wait(func() -> bool: return _hub.coop.lobby.launch_problem() == "")
	if _hub.coop.press(CoopStationRows.LAUNCH) != "":
		return "the launch was refused"
	var level_start: LevelStart = _main.get("level_start")
	var flown: bool = _wait(func() -> bool:
		if _flight == null and _mate.flight != null:
			var flight: CoopFlight = _mate.take_flight()
			if flight.fly(AcceptanceCoopRunPair._session(flight), ShipInputSource.new()) != "":
				return true
			_flight = flight
		var there: bool = level_start.coop_flown != null and not level_start.coop_flown.coop.waiting()
		return there and _flight != null and not _flight.coop.waiting())
	return "" if flown and _flight != null else "the game never started"


## The game ends for the scene's pilot, who comes home as from any other.
func _come_home() -> String:
	(_main.get("level_start") as LevelStart).coop_flown.end_reason = "the test is over"
	if not _wait(_hub.is_open):
		return "he never came home"
	_flight.stop()
	_flight = null
	var session: LocalSession = _main.get("session")
	if session.hosted == null:
		return "the session forgot its game; the test proves nothing"
	for frame: int in 5:
		_both(HELD)
	return "" if _voice.capture == null and not _voice.sign.visible else "home and alone, he still talks in the last game"


## Both talk for a second: each hears the other, and the scene shows who it was.
func _hear_each_other(where: String) -> String:
	var ears: Callable = func() -> VoiceInbox:
		return _flight.coop.client.voice.inbox if _flight != null else _mate.lobby.voice.inbox
	for frame: int in 5:
		_both()
	if _voice.capture == null or _heard_frames() > 0:
		return "%s the voice did not start anew" % where
	_speak_up()
	var came: int = 0
	for frame: int in 80:
		if frame % 2 == 0:
			var tone: PackedByteArray = _tone[frame / 2 % _tone.size()]
			if _flight != null:
				_flight.coop.client.speak(tone)
			else:
				_mate.guest.speak(tone)
		_both(HELD)
		for speaker: int in (ears.call() as VoiceInbox).speaking():
			came += (ears.call() as VoiceInbox).pop(speaker).size()
		OS.delay_msec(1)
	if came < 20 or _heard_frames() < 20:
		return "%s %d frames of his voice came and %d of the other's" % [where, came, _heard_frames()]
	return "" if _names() == ["Pilot 2"] else "%s the names are %s" % [where, _names()]


## The tone's frames that were played since the voice started anew.
func _heard_frames() -> int:
	var frames: int = 0
	for speaker: int in _voice.heard:
		frames += _voice.heard[speaker]
	return frames
