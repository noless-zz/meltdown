class_name QuietPlayers
extends RefCounted

## Which connected players the host has stopped waiting for (#2928, MP-8).
##
## The host steps a tick once it has every player's input, so a player whose
## connection hangs would stop the game for all. When a tick has waited
## `quiet_msec` the players still missing are marked quiet: their ships take
## neutral input and the others play on. The next input from a quiet player ends
## it, and the host waits for them again, for as long as before.
##
## Time is what `NetHost.poll` is given, never a clock (ARC-1).

const FILE: String = "res://data/coop/quiet.json"
const KEY: String = "quiet_msec"
## Used when the file is rejected, so a bad file never stops a game.
## An input lost twice at 150 ms takes about 600 ms, and must not count as quiet
## (MP-6); a joiner hears nothing meanwhile and must not give its host up (`HostSilence`).
const DEFAULT_MSEC: int = 750
const LIMIT_MSEC: int = 10000

## How long one tick waits for a player before the game goes on without them.
var quiet_msec: int = DEFAULT_MSEC
## Inputs filled in for quiet players so far, one per ship and tick.
var filled: int = 0

## Ships whose player is quiet.
var _quiet: Dictionary[int, bool] = {}
## How long the tick now due has waited.
var _waited_msec: int = 0


func _init(file: String = FILE) -> void:
	quiet_msec = parse(FileAccess.get_file_as_string(file))
	if quiet_msec <= 0:
		push_warning("%s needs \"%s\" alone, a whole number from 1 to %d; using %d" % [
				file, KEY, LIMIT_MSEC, DEFAULT_MSEC])
		quiet_msec = DEFAULT_MSEC


## The wait in `text`, or -1 when it is not exactly one valid `quiet_msec`.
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


func is_quiet(ship: int) -> bool:
	return _quiet.has(ship)


## Time passed while the tick now due waited.
func pass_time(elapsed_msec: int) -> void:
	_waited_msec += maxi(elapsed_msec, 0)


## Input came from the player of `ship`, or they are gone and the ship's slot
## waits for them instead (`NetSlots`).
func clear(ship: int) -> void:
	if _quiet.erase(ship):
		_waited_msec = 0


## The due tick still lacks the input of the ships in `missing`. Marks them
## quiet and returns true once it has waited long enough.
func give_up_on(missing: Array[int]) -> bool:
	if missing.is_empty() or _waited_msec < quiet_msec:
		return false
	for ship: int in missing:
		_quiet[ship] = true
	return true


## The due tick was stepped without the inputs of `missing`.
func stepped(missing: Array[int]) -> void:
	filled += missing.size()
	_waited_msec = 0
