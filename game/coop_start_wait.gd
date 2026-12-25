class_name CoopStartWait
extends RefCounted

## What a co-op pilot reads while a level waits for its players (#3010, MP-1,
## MP-8). Until everyone is in, no ship answers, so after `sign_msec` a line
## says why: the host reads whom the game waits for, and a joiner, who does not
## know, that it waits for the team. A run's next level may start without a
## player (`CoopHandoff`); the host then reads once, for `left_msec`, who was
## left behind. A first level never does: it ends, and the base says why.
##
## Every lobby name is "Pilot" today, so pilots are named by number, counted
## from the host's 1 as on the shaft panel (`ShaftPanelPicks`).
##
## `CoopAwayWiring` asks it once a frame and shows the words. It reads the
## flight and writes nothing (MP-2); time is passed in.

const FILE: String = "res://data/coop/start_wait.json"
const PILOTS: String = "{pilots}"
const NUMBER: String = "{number}"
## The times and words in the file, each text with what it must hold.
const TIMES: Array[String] = ["sign_msec", "left_msec"]
const TEXTS: Dictionary[String, String] = {"host_text": PILOTS, "team_text": "", "left_text": PILOTS,
	"pilot_text": NUMBER}
## Used when the file is rejected, so a bad file never stops a game.
const DEFAULTS: Dictionary = {"sign_msec": 500, "left_msec": 4000, "host_text": "Waiting for {pilots}",
	"team_text": "Waiting for the team", "left_text": "Going on without {pilots}", "pilot_text": "Pilot {number}"}
const LIMIT_MSEC: int = 60000
## The sign is one short line.
const MOST_LETTERS: int = 40

var rules: Dictionary = {}

## The flight `words` was last asked about; another one starts afresh.
var _flight: CoopFlight = null
## When that flight was first seen waiting; -1 before.
var _from_msec: int = -1
## Its handoff, kept because the game lets go of it on the tick it starts.
var _handoff: CoopHandoff = null
## Who was left behind, and since when the host reads it.
var _left_words: String = ""
var _left_from_msec: int = 0


func _init(file: String = FILE) -> void:
	rules = parse(FileAccess.get_file_as_string(file))
	if rules.is_empty():
		push_warning("%s needs exactly %s: whole numbers from 1 to %d, and 1 to %d letters with their {} marks; using %s" % [
				file, ", ".join(DEFAULTS.keys()), LIMIT_MSEC, MOST_LETTERS, DEFAULTS])
		rules = DEFAULTS


## The line for the pilot of `flight` at `now_msec`, or "" for none. Call once a
## frame; null, a level flown alone, reads nothing.
func words(flight: CoopFlight, now_msec: int) -> String:
	if flight != _flight:
		_flight = flight
		_from_msec = -1
		_handoff = null
		_left_words = ""
	# A pilot on the way back joins a game that has started (#2393).
	if flight == null or flight.coop == null or flight.end_reason != "" or flight.rejoin != null:
		return ""
	if flight.coop.waiting():
		if _from_msec < 0:
			_from_msec = now_msec
		_handoff = flight.coop.handoff
		return _waiting_words(flight) if now_msec - _from_msec >= int(rules["sign_msec"]) else ""
	if _handoff != null:
		var left: Array[int] = _waited_for(_handoff, _handoff.missed)
		_left_words = str(rules["left_text"]).replace(PILOTS, _names(left)) if not left.is_empty() else ""
		_left_from_msec = now_msec
		_handoff = null
	return _left_words if now_msec - _left_from_msec < int(rules["left_msec"]) else ""


## The ships the host's game waits for now, in ship order. A first level lets
## its players in one at a time (`CoopLobbyHost`), so there it is the one whose
## turn it is.
static func missing(flight: CoopFlight) -> Array[int]:
	var host: NetHost = flight.coop.host
	if host == null:
		return []
	if flight.coop.handoff != null:
		return _waited_for(flight.coop.handoff, host.door.away_ships())
	var due: Array[int] = []
	if host.accepted_count() < host.sim.ships.size():
		due.append(host.accepted_count())
	return due


## The values in `text`, or an empty dictionary when any is missing, wrong or
## not known.
static func parse(text: String) -> Dictionary:
	var json: JSON = JSON.new()
	if json.parse(text) != OK or typeof(json.data) != TYPE_DICTIONARY:
		return {}
	var data: Dictionary = json.data
	if data.size() != DEFAULTS.size() or not data.has_all(DEFAULTS.keys()):
		return {}
	var parsed: Dictionary = {}
	for key: String in TIMES:
		# JSON numbers are floats; a bool must not pass as 1.
		if typeof(data[key]) != TYPE_FLOAT:
			return {}
		var msec: float = data[key]
		if msec < 1.0 or msec > LIMIT_MSEC or msec != floorf(msec):
			return {}
		parsed[key] = int(msec)
	for key: String in TEXTS:
		if typeof(data[key]) != TYPE_STRING:
			return {}
		var line: String = data[key]
		if line.strip_edges().is_empty() or line.length() > MOST_LETTERS \
				or (TEXTS[key] != "" and not line.contains(TEXTS[key])):
			return {}
		parsed[key] = line
	return parsed


func _waiting_words(flight: CoopFlight) -> String:
	var ships: Array[int] = missing(flight)
	if ships.is_empty():
		return rules["team_text"]
	return str(rules["host_text"]).replace(PILOTS, _names(ships))


## Those of `ships` the handoff waits for: a player gone since the level before
## was never told to come, and nobody waits for them.
static func _waited_for(handoff: CoopHandoff, ships: Array[int]) -> Array[int]:
	return ships.filter(func(ship: int) -> bool: return handoff.told.has(ship))


func _names(ships: Array[int]) -> String:
	var names: PackedStringArray = []
	for ship: int in ships:
		names.append(str(rules["pilot_text"]).replace(NUMBER, str(ship + 1)))
	return ", ".join(names)
