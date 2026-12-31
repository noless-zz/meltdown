extends "res://tests/voice_at_base_checks.gd"

## Talking with the team at the base (#3299; MP-9, MP-10, CRW-2, COOP-7, ARC-3) in the
## main scene, its teammates over 127.0.0.1. The voices are real ones, so the TwoVoIP
## extension is needed; only the pilot's own microphone is a stand-in.

const HELD: Dictionary = {"left_grip": 1.0, "right_grip": 1.0}
const NOBODY: Array[CoopLobbyGuest] = []


func test_a_teammate_here_is_heard_where_he_stands_and_one_away_on_the_radio() -> String:
	var problem: String = _open_with_two(3)
	if problem == "":
		_voice.speakers.radio_db = -6.5  # Not the shipped one, which is as loud as a voice nearby.
		_stand(_mates[0], 1)
		_talk(60, _mates)
		problem = _heard(2, AT)
	if problem == "":
		problem = _heard(3, null)
	if problem == "" and _names() != ["Pilot 2", "Pilot 3"]:
		problem = "the names are %s" % [_names()]
	if problem == "":
		_stand(_mates[0], 1, AT + Vector3(0.4, 0.0, 0.0))
		_talk(60, _mates)
		problem = _heard(2, AT + Vector3(0.4, 0.0, 0.0))
	if problem == "":  # He goes home, and the other comes.
		_stand(_mates[0], 2)
		_stand(_mates[1], 1)
		_talk(90, _mates)
		problem = _heard(2, null) + _heard(3, AT)
	if problem == "":
		_talk(90, NOBODY)
		problem = "" if _names().is_empty() else "the names %s stay after the talk" % [_names()]
	return _done(problem)


## The pilot goes to a teammate's base: whoever is in it is heard there from then on.
func test_in_a_base_he_visits_its_pilot_is_heard_there() -> String:
	var problem: String = _open_with_two()
	_stand(_mates[0], 2)
	if problem == "":
		_talk(30, _mates)
		problem = _heard(2, null)
	if problem == "":
		problem = _through(HubDock.VISIT + "2")
	if problem == "":
		_talk(60, _mates)
		problem = _heard(2, AT) + _heard(3, null)
	return _done(problem)


func test_both_grips_talk_and_a_station_in_use_stays_in_use() -> String:
	for gripped: bool in [false, true]:
		var problem: String = _open_with_two()
		(_main.get("scheme") as ControlSchemeSwitch).scheme = ControlSchemeSwitch.GRIPPED if gripped else ControlSchemeSwitch.THUMBSTICKS
		if problem == "" and not AcceptanceBaseWalk.choose_station(_main, _hub, "coop"):
			problem = "the Co-op station was not taken into use"
		if problem == "":
			problem = _talks_at_the_station()
		problem = _done(problem)
		if problem != "":
			return "gripped controls %s: %s" % [gripped, problem]
	return ""


func _talks_at_the_station() -> String:
	_speak_up()
	_talk(20, NOBODY)
	if _voice.sign.visible or _voice.frames_sent > 0:
		return "%d frames left before he talked, the sign shows: %s" % [_voice.frames_sent, _voice.sign.visible]
	var before: Array = [_hub.stations.in_use, _hub.stations.highlighted_id(), _hub.stations.texts(), _hub.hop.eye()]
	_talk(20, NOBODY, HELD)
	if not _voice.sign.visible or _voice.sign_state.state != VoiceSignState.SENDING:
		return "with both grips the sign says \"%s\"" % _voice.sign_state.state
	var now: Array = [_hub.stations.in_use, _hub.stations.highlighted_id(), _hub.stations.texts(), _hub.hop.eye()]
	if now != before or before[0] != "coop":
		return "the base was %s and is %s" % [before, now]
	for mate: CoopLobbyGuest in _mates:
		if mate.lobby.voice.inbox.pop(1).size() < 5:
			return "player %d did not hear him" % mate.lobby.my_id
	_talk(2, NOBODY, {"left_grip": 1.0})
	return "" if not _voice.sign.visible else "the sign stays with one grip"


## What the base, the checklist and the menu read; one grip alone still moves the
## checklist's board.
func test_the_grips_that_talk_reach_nothing_else() -> String:
	var problem: String = _open_with_two()
	var one: Dictionary = {"left_grip": 0.0, "right_grip": 1.0, "buttons": {}}
	if problem == "" and _voice.hold_at_base(one)["right_grip"] != 1.0:
		problem = "one grip alone is held back"
	var both: Dictionary = _voice.hold_at_base({"left_grip": 1.0, "right_grip": 1.0, "buttons": {}})
	if problem == "" and (both["left_grip"] != 0.0 or both["right_grip"] != 0.0):
		problem = "the grips that talk read %s" % both
	if problem == "" and _voice.hold_at_base(one)["right_grip"] != 0.0:
		problem = "the last grip of a talk is felt before it is let go"
	if problem == "":
		var checklist: ChecklistWiring = _main.get("checklist")
		checklist.open()
		var moving: ChecklistBoardMoving = checklist.moving
		_talk(2, NOBODY)
		_talk(3, NOBODY, HELD)
		if not checklist.is_open() or moving._grip_was_down:
			problem = "the checklist's board feels the talk (open: %s)" % checklist.is_open()
	return _done(problem)


func test_alone_nothing_records_and_nothing_shows() -> String:
	var problem: String = _open(1)
	for place: String in ["without a lobby", "alone in his lobby", "after the others left"]:
		if problem != "":
			break
		if place == "alone in his lobby":
			_hub.coop.press(CoopStationRows.HOST)
		elif place == "after the others left":
			problem = _host_two()
			_talk(5, _mates, HELD)
			if problem == "" and (_voice.capture == null or not _voice.sign.visible):
				problem = "with the others there he cannot talk"
			for mate: CoopLobbyGuest in _mates:
				mate.stop()
			if problem == "" and not _until(func() -> bool: return _hub.coop.lobby.players.size() == 1):
				problem = "the others never left"
		_talk(5, NOBODY, HELD)
		if problem == "" and (_voice.capture != null or _voice.speakers != null or _voice._microphone != null
				or _voice.sign.visible or _voice.is_talking() or not _names().is_empty()):
			problem = "%s the grips still talk" % place
	return _done(problem)


func test_a_pilot_muted_in_the_lobby_is_silent_until_unmuted() -> String:
	var problem: String = _open_with_two()
	_stand(_mates[0], 1)
	if problem == "":
		_talk(30, _mates)
		problem = _heard(2, AT)
	_hub.coop.press(CoopStationRows.MUTE + "2")
	var heard: int = _voice.heard.get(2, 0)
	_talk(1, _mates)
	if problem == "" and (_voice.speakers.player_of(2) != null or _names() != ["Pilot 3"]):
		problem = "a frame after the mute he sounds, and the names are %s" % [_names()]
	_talk(30, _mates)
	if problem == "" and (_voice.heard[2] != heard or _voice.speakers.player_of(2) != null):
		problem = "the muted pilot is heard"
	if problem == "":
		problem = _heard(3, null)
	_hub.coop.press(CoopStationRows.MUTE + "2")
	_talk(30, _mates)
	return _done(problem if problem != "" else _heard(2, AT))


## A number is the place on the board, which changes as somebody leaves.
func test_who_leaves_is_forgotten_and_the_names_follow_the_board() -> String:
	var problem: String = _open_with_two()
	_talk(30, _mates)
	_mates[0].stop()
	if problem == "" and not _until(func() -> bool: return _hub.coop.lobby.players.size() == 2):
		problem = "pilot 2 never left"
	_talk(20, [_mates[1]] as Array[CoopLobbyGuest])
	if problem == "" and (_voice.speakers.player_of(2) != null or _names() != ["Pilot 2"]):
		problem = "the names are %s, a voice of who left: %s" % [_names(), _voice.speakers.player_of(2)]
	return _done(problem if problem != "" else _heard(3, null))


## Talking turns nothing of the base down.
func test_the_music_and_the_sounds_of_the_base_stay() -> String:
	var problem: String = _open_with_two()
	_stand(_mates[0], 1)
	_talk(5, NOBODY)
	var before: Array = _loudness()
	_talk(40, _mates, HELD)
	if problem == "" and _loudness() != before:
		problem = "the sounds were %s and are %s" % [before, _loudness()]
	if problem == "" and (before[1] as Dictionary).is_empty():
		problem = "the scene has no sounds; the test proves nothing"
	return _done(problem)


## The buses but the microphone's own, and every player's loudness but the voices'.
func _loudness() -> Array:
	var buses: Dictionary = {}
	for bus: int in AudioServer.bus_count:
		if AudioServer.get_bus_name(bus) != VoiceCapture.BUS_NAME:
			buses[AudioServer.get_bus_name(bus)] = [AudioServer.get_bus_volume_db(bus), AudioServer.is_bus_mute(bus),
				AudioServer.get_bus_effect_count(bus)]
	var players: Dictionary = {}
	for type: String in ["AudioStreamPlayer", "AudioStreamPlayer3D"]:
		for node: Node in _main.find_children("*", type, true, false):
			if not _voice.speakers.is_ancestor_of(node) and node != _voice._microphone:
				players[_main.get_path_to(node)] = [node.get("volume_db"), node.get("bus"), node.get("stream_paused")]
	return [buses, players]


## The signs are over all else there too (#3271, #3272).
func test_the_signs_are_seen_at_the_base() -> String:
	var seen: RefCounted = (load("res://tests/test_voice_sign_everywhere.gd") as GDScript).new()
	var problem: String = _open_with_two()
	return _done(problem if problem != "" else seen._both_seen(_main))
