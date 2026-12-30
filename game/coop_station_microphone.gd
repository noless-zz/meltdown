class_name CoopStationMicrophone
extends RefCounted

## Whether this headset may use its microphone, for the Co-op station's lobby (#3271,
## MP-9): a pilot learns before the launch that nobody would hear them, and the
## row asks the system. It holds the talk microphone's own permission
## (`VoiceMicPermission`), so what is allowed here is allowed in the game. It
## records nothing and writes neither the lobby nor the simulation (MP-2).

## The rows' labels in `data/coop/station.json`.
const ALLOWED: String = "microphone_allowed"
const NOT_ASKED: String = "microphone_not_asked"
const ASKED: String = "microphone_asked"
const REFUSED: String = "microphone_refused"
## Refused, and the system asks no more.
const CLOSED: String = "microphone_closed"
## Seconds between two looks at the system's settings, which cost a call into Android.
const LOOK_SECONDS: float = 1.0

## The talk microphone's permission; null for none, which shows no row (tests).
var permission: VoiceMicPermission = null

var _shown: String = ""
var _looked_at: float = -LOOK_SECONDS


## The label of the row now, or "" for no row.
func words() -> String:
	if permission == null:
		return ""
	match permission.state:
		VoiceMicPermission.GRANTED:
			return ALLOWED
		VoiceMicPermission.ASKED:
			return ASKED
		VoiceMicPermission.REFUSED:
			return CLOSED if permission.closed else REFUSED
	return NOT_ASKED


## A press of the row.
func ask() -> void:
	if permission != null:
		permission.ask()


## Once a frame while the station is open, `in_lobby` when the row shows: true when
## it reads otherwise than before. The answer comes later than the press, and the
## player may have been in the system's settings meanwhile.
func poll(in_lobby: bool, now: float) -> bool:
	if permission == null or not in_lobby:
		return false
	if now - _looked_at >= LOOK_SECONDS:
		_looked_at = now
		permission.look()
	var before: String = _shown
	_shown = words()
	return _shown != before
