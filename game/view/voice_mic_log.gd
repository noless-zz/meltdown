class_name VoiceMicLog
extends RefCounted

## What the log says of the talk microphone in one co-op game (MP-9, #3270):
## that it started, and that the pilot held the talk control for a second and no
## voice frame was made, with the reason. Each is said once a game, so a
## microphone that stays silent does not fill the log.

const LOG_PREFIX: String = "Meltdown: talk microphone"
## Seconds of talking without a frame before it is said.
const SILENT_SECONDS: float = 1.0

## Everything said so far, in order.
var lines: PackedStringArray = PackedStringArray()

## When talking began, or the last frame came while talking; -1 while not talking.
var _since: float = -1.0
var _encoded: int = 0


func started() -> void:
	_say("started")


## Reads one frame: whether the control is held, the frames `encoded` in this
## game so far, `why` none may come, and the steady time in seconds.
func read(talking: bool, encoded: int, why: String, now: float) -> void:
	if not talking:
		_since = -1.0
	elif _since < 0.0 or encoded != _encoded:
		_since = now
	elif now - _since >= SILENT_SECONDS:
		_say("no voice frame in %.0f s of talking (%s)" % [SILENT_SECONDS, why])
	_encoded = encoded


func _say(what: String) -> void:
	var line: String = "%s: %s" % [LOG_PREFIX, what]
	if lines.has(line):
		return
	lines.append(line)
	print(line)
