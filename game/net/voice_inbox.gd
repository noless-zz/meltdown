class_name VoiceInbox
extends RefCounted

## The voice frames one listener will play (MP-9, #2310). Muting is this
## listener's choice alone: a muted ship's frames are dropped here, and every
## other player still hears it. A frame from this listener's own ship, or one
## older than a frame already taken from that ship, is dropped too. Frames
## wait per ship until the view takes them. Nothing here is simulated or
## hashed (MP-2).

## Frames waiting per ship are capped at one second; older ones are dropped,
## so a stalled view never builds a delay.
const MAX_WAITING: int = VoiceMessages.FRAMES_PER_SECOND

## This listener's own ship, whose voice it never plays back.
var own_ship: int = -1
## Frames taken, and those dropped as muted, stale, own or bad.
var taken: int = 0
var dropped: int = 0

var _muted: Dictionary[int, bool] = {}
var _last: Dictionary[int, int] = {}
var _waiting: Dictionary[int, Array] = {}


func _init(p_own_ship: int = -1) -> void:
	own_ship = p_own_ship


## Mutes or unmutes `ship` for this listener; muting drops what is waiting.
func mute(ship: int, muted: bool) -> void:
	if muted:
		_muted[ship] = true
		_waiting.erase(ship)
	else:
		_muted.erase(ship)


func is_muted(ship: int) -> bool:
	return _muted.has(ship)


## Takes a voice frame as it arrived. Returns whether it will be played.
func take(bytes: PackedByteArray) -> bool:
	var frame: Dictionary = VoiceMessages.decode(bytes)
	if frame.has("error") or frame["ship"] == own_ship or _muted.has(frame["ship"]):
		dropped += 1
		return false
	var ship: int = frame["ship"]
	if _last.has(ship) and not VoiceMessages.newer(frame["sequence"], _last[ship]):
		dropped += 1
		return false
	_last[ship] = frame["sequence"]
	var waiting: Array = _waiting.get(ship, [])
	waiting.append(frame["opus"])
	if waiting.size() > MAX_WAITING:
		waiting.pop_front()
		dropped += 1
	_waiting[ship] = waiting
	taken += 1
	return true


## The ships with frames waiting.
func speaking() -> Array[int]:
	var ships: Array[int] = []
	ships.assign(_waiting.keys())
	return ships


## Takes every Opus packet waiting for `ship`, oldest first.
func pop(ship: int) -> Array[PackedByteArray]:
	var packets: Array[PackedByteArray] = []
	packets.assign(_waiting.get(ship, []))
	_waiting.erase(ship)
	return packets
