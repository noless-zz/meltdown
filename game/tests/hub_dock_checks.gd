extends "res://tests/hub_visit_checks.gd"

## The main scene's base with other pilots in its lobby, for the tests of the dock
## hatch (#3294). A base script, so each of them keeps under the 300-line limit.

const TRIES: int = 3000

## Who joined the scene's lobby, and the one the scene joined.
var _mates: Array[CoopLobbyGuest] = []
var _other: CoopLobbyHost = CoopLobbyHost.new()


func _open(preset: int, open_now: bool = true) -> String:
	_mates.clear()
	var problem: String = super._open(preset, open_now)
	_hub.level_start = _main.get("level_start")  # As a run's end leaves it, for a launch.
	_hub.coop.server_address = ""  # Nothing reaches the owner's room server or the network.
	_hub.coop.beacon_address = "127.0.0.1"
	_hub.coop.beacon_port = 9
	return problem


func _done(problem: String) -> String:
	for mate: CoopLobbyGuest in _mates:
		mate.stop()
	_other.stop()
	return super._done(problem)


## Lets one more pilot into the scene's lobby, who has `card` to show.
func _join(card: PackedByteArray) -> CoopLobbyGuest:
	var mate: CoopLobbyGuest = CoopLobbyGuest.new()
	mate.start("127.0.0.1", _hub.coop.lobby_host.port, "Pilot", CoopLobbyParty.ship())
	if not card.is_empty():
		mate.offer_card(card, Callable())
	_mates.append(mate)
	return mate


## Hosts, with two teammates: 2 has 4 miners and 3 has 9.
func _host_two() -> String:
	_hub.coop.press(CoopStationRows.HOST)
	for miners: int in [4, 9]:
		_join(_bytes_of(_card(miners)))
		if not _has_card(_mates.size() + 1):
			return "teammate %d never came" % (_mates.size() + 1)
	return ""


## Joins another pilot's lobby, whose base has 7 miners.
func _join_a_host() -> String:
	var problem: String = _other.start("Pilot", CoopLobbyParty.ship(), 0, "127.0.0.1", "127.0.0.1", 9)
	if problem != "":
		return problem
	_other.offer_card(_bytes_of(_card(7)), Callable())
	_hub.coop.press("%s127.0.0.1:%d" % [CoopStationRows.JOIN_LAN, _other.port])
	var there: bool = _until(func() -> bool:
		return _hub.coop.lobby != null and _hub.coop.lobby.cards.state(1) == CoopLobbyCards.THERE)
	return "" if there else "the host's card never came: %s" % _hub.coop.join_problem


func _has_card(id: int) -> bool:
	var there: bool = _until(func() -> bool: return _hub.coop.lobby.cards.state(id) == CoopLobbyCards.THERE)
	_frame()
	return there


## Frames of the scene and its lobby's others until `done`; false if it never is.
func _until(done: Callable) -> bool:
	for tries: int in TRIES:
		if done.call():
			return true
		_step()
		OS.delay_usec(300)
	return false


## The others' clocks are the station's: with one that stands still a pilot sends one
## pose and never another.
func _step() -> void:
	_other.poll(_hub.coop._seconds)
	for mate: CoopLobbyGuest in _mates:
		mate.poll(_hub.coop._seconds)
	_frame()


## Takes the hatch into use and presses the row of `action`; "" once the way is over.
func _through(action: String) -> String:
	if not AcceptanceBaseWalk.choose_station(_main, _hub, HubDock.STATION):
		return "the hatch was not taken into use"
	if not AcceptanceBaseWalk.press_in_station(_main, _hub, {"action": HubText.ACTION_OUTSIDE, "station": HubDock.STATION, "do": action}):
		return "no row does \"%s\": %s" % [action, _hub.stations.texts()]
	return _way_over()


func _way_over() -> String:
	var text: HubText = _hub.text
	var seen: Transform3D = _hub.room.transform
	for frame: int in Check.FRAMES_MAX:
		var said: Array = [_hub.dock.sign.visible, _hub.dock.sign.text]
		_step()
		if _hub.visit.changing() and said != [_hub.dock.sign.visible, _hub.dock.sign.text] and _hub.launching.alpha() < 1.0:
			return "the sign changed under a cover of %.2f" % _hub.launching.alpha()
		if (_hub.text != text or _hub.room.transform != seen) and _hub.launching.alpha() < 1.0:
			return "the base changed under a cover of %.2f" % _hub.launching.alpha()
		text = _hub.text
		seen = _hub.room.transform
		if frame > 2 and not _hub.visit.changing() and _hub.launching.alpha() <= 0.0:
			_frame()
			return ""
	return "the way never ended"


## Waits for the way home that nobody pressed; what is wrong with it, or "".
func _sent_home(word: String, values: Dictionary) -> String:
	if _hub.visit.card == null:
		return "he is at home already"
	var there: String = _hub.dock.sign.text
	if not _until(func() -> bool: return _hub.visit.changing()):
		return "nothing sent him home"
	if _hub.dock.sign.text != there:
		return "the sign changed before the view went dark"
	var problem: String = _way_over()
	var said: String = str(_hub.dock.words[word]).format(values)
	if problem == "" and (_hub.visit.card != null or _hub.dock.host_id != 0):
		problem = "he is not at home"
	elif problem == "" and (not _hub.dock.sign.visible or _hub.dock.sign.text != said):
		problem = "the sign says \"%s\", not \"%s\"" % [_hub.dock.sign.text, said]
	elif problem == "" and not _hub.room.pilot_eye.is_equal_approx(_hub.hop.places.arrival_eye()):
		problem = "he stands at %s, where he cannot read it" % _hub.room.pilot_eye
	return problem


## What is wrong with the hatch: its sign says the word `sign`, its rows the words of
## `rows`, each "<word>" or "<word>:<name>", and in `host`'s base a sign names them.
func _shows(sign: String, rows: Array[String], host: String = "") -> String:
	var said: String = _hub.stations.signs.sign_of(HubDock.STATION).text
	if said != str(_hub.dock.words[sign]):
		return "the hatch's sign says \"%s\", not \"%s\"" % [said, _hub.dock.words[sign]]
	var wanted: Array[String] = []
	for row: String in rows:
		wanted.append(str(_hub.dock.words[row.get_slice(":", 0)]).format({"name": row.get_slice(":", 1)}))
	var offered: Array[String] = []
	for row: Dictionary in _hub.dock.rows():
		offered.append(row["text"])
		if bool(row["enabled"]) != (str(row["action"]) != "") or bool(row["enabled"]) != (sign != "sign_closed" and not row["text"].contains("cannot")):
			return "the row \"%s\" is enabled: %s" % [row["text"], row["enabled"]]
	if offered != wanted:
		return "the hatch offers %s, not %s" % [offered, wanted]
	if host != "" and (not _hub.dock.sign.visible or not _hub.dock.sign.text.begins_with(host + "'s ")):
		return "no sign says that this is %s's base: \"%s\"" % [host, _hub.dock.sign.text]
	return ""


static func _bytes_of(card: BaseCard) -> PackedByteArray:
	return BaseCardBytes.write(card)
