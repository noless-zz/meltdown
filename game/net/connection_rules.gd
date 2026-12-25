class_name ConnectionRules
extends RefCounted

## How patient a game connection is with a cut (#3005, MP-8), the same on the
## host's side and the joiner's.
##
## ENet drops a peer once a message has gone unanswered for `timeout_max_msec`,
## or for `timeout_min_msec` when it was also sent again often enough for its
## waits, which double, to reach `timeout_attempts` times the first
## (`ENetPacketPeer.set_timeout`). Both lie above `HostSilence.lost_msec`, so a
## joiner decides for itself when its host is lost, and the host still holds the
## connection of a joiner who is waiting.
##
## ENet also thins out unreliable messages, down to one in 32, and lets less wait
## for an answer when round trips vary, as they do by a frame or two between
## headsets that poll once a frame. Measured, that lost nearly every request for
## missed ticks, so it is turned off here: a game's traffic is small (MP-7).
##
## A joiner whose game has stood still for `ask_after_msec` asks for the ticks it
## lacks every `ask_every_msec` (`NetCatchUp`).

const FILE: String = "res://data/coop/connection.json"
## Used when the file is rejected, so a bad file never stops a game.
const DEFAULTS: Dictionary[String, int] = {"timeout_attempts": 32, "timeout_min_msec": 9000,
		"timeout_max_msec": 10000, "ask_after_msec": 1000, "ask_every_msec": 250}
const LIMIT: int = 60000
## `ENetPacketPeer.throttle_configure`: ENet's own interval and acceleration, and
## no deceleration, so nothing is ever thinned out.
const THROTTLE: Array[int] = [5000, 2, 0]

var timeout_attempts: int = 0
var timeout_min_msec: int = 0
var timeout_max_msec: int = 0
var ask_after_msec: int = 0
var ask_every_msec: int = 0


func _init(file: String = FILE) -> void:
	var values: Dictionary[String, int] = parse(FileAccess.get_file_as_string(file))
	if values.is_empty():
		push_warning("%s needs exactly %s: whole numbers from 1 to %d, no minimum over its maximum; using %s" % [
				file, ", ".join(DEFAULTS.keys()), LIMIT, DEFAULTS])
		values = DEFAULTS
	timeout_attempts = values["timeout_attempts"]
	timeout_min_msec = values["timeout_min_msec"]
	timeout_max_msec = values["timeout_max_msec"]
	ask_after_msec = values["ask_after_msec"]
	ask_every_msec = values["ask_every_msec"]


## Gives `peer`'s connection these timeouts and turns the thinning off. Call it once the connection stands:
## a joiner still knocking may find the host busy building the level for longer.
func apply(peer: ENetPacketPeer) -> void:
	peer.set_timeout(timeout_attempts, timeout_min_msec, timeout_max_msec)
	peer.throttle_configure(THROTTLE[0], THROTTLE[1], THROTTLE[2])


## The values in `text`, or an empty dictionary when any is missing, wrong or
## not known.
static func parse(text: String) -> Dictionary[String, int]:
	var none: Dictionary[String, int] = {}
	var json: JSON = JSON.new()
	if json.parse(text) != OK or typeof(json.data) != TYPE_DICTIONARY:
		return none
	var data: Dictionary = json.data
	if data.size() != DEFAULTS.size() or not data.has_all(DEFAULTS.keys()):
		return none
	var values: Dictionary[String, int] = {}
	for key: String in DEFAULTS:
		# A bool must not pass as 1.
		if typeof(data[key]) != TYPE_FLOAT and typeof(data[key]) != TYPE_INT:
			return none
		var value: float = data[key]
		if value < 1.0 or value > LIMIT or value != floorf(value):
			return none
		values[key] = int(value)
	return none if values["timeout_min_msec"] > values["timeout_max_msec"] else values
