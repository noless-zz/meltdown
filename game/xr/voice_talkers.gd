class_name VoiceTalkers
extends RefCounted

## Which of the other pilots are talking (#3272, MP-9), told from the voice frames that
## arrive and how loud they are. A pilot with the gripped controls has the microphone
## open all the time, so their frames never stop; only those with a voice in them count.
## It is told the time and keeps no clock. Nothing of it is sent or simulated (MP-2).

var _look: VoiceTalkersLook
## Ship -> steady seconds of its last frame with a voice.
var _voice_at: Dictionary[int, float] = {}


func _init(look: VoiceTalkersLook) -> void:
	_look = look


## Frames of `ship` arrived at `now`, the loudest with this peak, 0 to 1.
func hear(ship: int, loudest: float, now: float) -> void:
	if loudest >= _look.number("voice_peak"):
		_voice_at[ship] = now


## The ships whose pilots talk at `now`, lowest first. A pilot stays for
## `hold_seconds` after the last voice, so nobody flickers between words.
func talking(now: float) -> Array[int]:
	var ships: Array[int] = []
	for ship: int in _voice_at.keys():
		if now - _voice_at[ship] <= _look.number("hold_seconds"):
			ships.append(ship)
		else:
			_voice_at.erase(ship)
	ships.sort()
	return ships


## `ship` was muted.
func forget(ship: int) -> void:
	_voice_at.erase(ship)


func clear() -> void:
	_voice_at.clear()
