class_name CoopTeamWait
extends RefCounted

## When a co-op team that decides something together stops waiting (#3151,
## decision record 0024, MP-1): once every pilot in the game is ready, or
## `wait_msec` after the first was. The time starts with the first ready pilot,
## so nobody is hurried before then, and starts afresh when the ones who were
## ready have all left the game.
##
## It knows nothing of what is decided: the shaft vote (`CoopShaftVote`) is its
## first user. Time is what the caller hands in, never a clock (ARC-1).

const FILE: String = "res://data/coop/team_wait.json"
const KEY: String = "wait_msec"
## Used when the file is rejected, so a bad file never stops a run.
const DEFAULT_MSEC: int = 10000
const LIMIT_MSEC: int = 60000
## `left_msec` while nobody is ready.
const NOT_RUNNING: int = -1

var wait_msec: int = DEFAULT_MSEC
## What was left of the wait when `over` was last asked; `NOT_RUNNING` before the first is ready.
var left_msec: int = NOT_RUNNING

var _from_msec: int = -1


func _init(file: String = FILE) -> void:
	wait_msec = parse(FileAccess.get_file_as_string(file))
	if wait_msec < 0:
		push_warning("%s needs \"%s\" alone, a whole number from 1 to %d; using %d" % [
				file, KEY, LIMIT_MSEC, DEFAULT_MSEC])
		wait_msec = DEFAULT_MSEC


## The wait in `text`, or -1 when it is not exactly one valid `wait_msec`.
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


## Whether the team goes on at `now_msec`: of the `pilots` in the game the
## ships in `ready` are ready. Never while none of them is.
func over(ready: Array[int], pilots: Array[int], now_msec: int) -> bool:
	if not pilots.any(ready.has):
		restart()
		return false
	if _from_msec < 0:
		_from_msec = now_msec
	left_msec = 0 if pilots.all(ready.has) else maxi(_from_msec + wait_msec - now_msec, 0)
	return left_msec == 0


## Forgets the wait; the next ready pilot starts it.
func restart() -> void:
	_from_msec = -1
	left_msec = NOT_RUNNING
