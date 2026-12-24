class_name CoopHandoff
extends RefCounted

## Moves a co-op team from one level's game to the next (#2391, RUN-1, MP-1).
## The host opens the next level's game first; the game of the level before
## keeps running beside it with the host's own ship idle, so a player still on
## the escape screen or the shaft panel keeps hearing the host. Every player
## still in the old game gets the next-level message
## (`NetSessionMessages.encode_next`) and takes the ship they flew in the new
## one with their own token (`NetHostDoor.keep_seats`), in whatever order they come.
##
## The team goes on with the players who are there (#2957, MP-8). A player gone
## from the old game is not waited for, and one who was told has `arrive_msec`
## to come. Then the new game starts, a missing player's ship in it as a dropped
## one is: idle, and kept for its player. The old game closes.
##
## Holds no nodes and runs only when polled (ARC-1); the new `HostedCoop`
## polls it with its own network and the time that passed.

const FILE: String = "res://data/coop/next_level.json"
const KEY: String = "arrive_msec"
## Used when the file is rejected, so a bad file never stops a run.
const DEFAULT_MSEC: int = 30000
const LIMIT_MSEC: int = 120000

## The game of the level before; null once it is closed.
var previous: HostedCoop = null
## Ships told to move on so far; the host's own needs no telling.
var told: Array[int] = []
## Ships the new game started without, in ship order.
var missed: Array[int] = []
## How long a player who was told may take to reach the new game.
var arrive_msec: int = DEFAULT_MSEC
## How long the new game has waited so far.
var waited_msec: int = 0

var _message: PackedByteArray


## Hands `previous`'s players on with `message`. The host's ship in `previous`
## flies idle from now on.
func _init(p_previous: HostedCoop, message: PackedByteArray, file: String = FILE) -> void:
	previous = p_previous
	_message = message
	arrive_msec = parse(FileAccess.get_file_as_string(file))
	if arrive_msec < 0:
		push_warning("%s needs \"%s\" alone, a whole number from 1 to %d; using %d" % [
				file, KEY, LIMIT_MSEC, DEFAULT_MSEC])
		arrive_msec = DEFAULT_MSEC
	if previous != null and previous.client != null:
		previous.client.set_input_source(ShipInputSource.new())


## The wait in `text`, or -1 when it is not exactly one valid `arrive_msec`.
static func parse(text: String) -> int:
	var json: JSON = JSON.new()
	if json.parse(text) != OK or typeof(json.data) != TYPE_DICTIONARY:
		return -1
	var data: Dictionary = json.data
	var value: Variant = data.get(KEY)
	# A bool must not pass as 1.
	if data.size() != 1 or (typeof(value) != TYPE_FLOAT and typeof(value) != TYPE_INT):
		return -1
	var msec: float = value
	return int(msec) if msec >= 1.0 and msec <= LIMIT_MSEC and msec == floorf(msec) else -1


## Moves the old game on one tick and tells its players to come to `next`.
## Once nobody is waited for any more, starts `next`, closes the old game and
## returns true. `elapsed_msec` is the time since the last poll.
func poll(next: NetHost, elapsed_msec: int) -> bool:
	if previous == null:
		return true
	previous.tick()
	waited_msec += maxi(elapsed_msec, 0)
	var away: Array[int] = next.door.away_ships()
	for ship: int in away:
		# One who dropped and came back to the old game is told then.
		if not told.has(ship) and previous.host.send_to_ship(ship, _message):
			told.append(ship)
	if waited_msec < arrive_msec and away.any(told.has):
		return false
	missed = away
	next.door.start_without_missing()
	stop()
	return true


func stop() -> void:
	if previous != null:
		previous.stop()
		previous = null
