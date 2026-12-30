class_name VoiceSignState
extends RefCounted

## What the talk sign says (#3271, MP-9): whether this pilot's voice really goes
## out, told from the frames that left for the host and how loud they were, not
## from the grips. It is told those once a frame and keeps no clock of its own.
## View only: nothing of it is sent and nothing reads it back (ARC-3).

const HIDDEN: String = ""
## The control was just taken and no frame can have left yet.
const WAITING: String = "waiting"
const SENDING: String = "sending"
const NO_SOUND: String = "no_sound"
const NOT_SENDING: String = "not_sending"
## Why nothing goes out, as `VoiceSignLook.words` keys. The first is told from the
## frames; the others are the caller's to know.
const NO_FRAMES: String = "no_frames"
const NO_VOICE: String = "no_voice"
const ASKED: String = "asked"
const REFUSED: String = "refused"
## Refused, and the system asks no more.
const CLOSED: String = "closed"

## One of the five above.
var state: String = HIDDEN
## The key of the words that go with it, or "".
var words: String = ""
## How loud the voice is, from 0 to 1, falling back smoothly after each sound.
var level: float = 0.0

var _look: VoiceSignLook
## Steady times: when talking began, the last frame left, the last sound that is
## not silence and the last one as loud as a voice came; -1 for not yet.
var _since: float = -1.0
var _sent_at: float = -1.0
var _sound_at: float = -1.0
var _voice_at: float = -1.0
var _sent: int = 0
var _read_at: float = 0.0


func _init(look: VoiceSignLook) -> void:
	_look = look


## Reads one frame. `talking`: the microphone is held open; `open`: it always is,
## as with the gripped controls. `sent`: frames that left so far; `loudest`: the peak
## of those made since the last call, 0 to 1. `trouble`: why none can leave, one of
## the reasons above, or "". `now`: steady seconds.
func read(talking: bool, open: bool, sent: int, loudest: float, trouble: String, now: float) -> void:
	if not talking:
		clear()
		return
	if _since < 0.0:
		_since = now
		_sent = sent
		_read_at = now
	if sent != _sent:
		_sent = sent
		_sent_at = now
	if loudest > _look.number("silence_peak"):
		_sound_at = now
	if loudest >= _look.number("voice_peak"):
		_voice_at = now
	level = maxf(_level_of(loudest), level - _look.number("level_fall_per_second") * (now - _read_at))
	_read_at = now
	words = trouble
	state = NOT_SENDING if trouble != "" else _told_by_the_frames(now)
	if state == NO_SOUND:
		words = NO_SOUND
	elif state == NOT_SENDING and trouble == "":
		words = NO_FRAMES
	# An open microphone would show the sign all the time, so there only a voice does.
	if open and (state != SENDING or _voice_at < 0.0 or now - _voice_at > _look.number("voice_hold_seconds")):
		state = HIDDEN
		words = ""


## The control was let go, or the game ended.
func clear() -> void:
	state = HIDDEN
	words = ""
	level = 0.0
	_since = -1.0
	_sent_at = -1.0
	_sound_at = -1.0
	_voice_at = -1.0


func _told_by_the_frames(now: float) -> String:
	if now - maxf(_sent_at, _since) > _look.number("sending_seconds"):
		return NOT_SENDING
	if _sent_at < 0.0:
		return WAITING
	return NO_SOUND if now - maxf(_sound_at, _since) > _look.number("silence_seconds") else SENDING


func _level_of(loudest: float) -> float:
	if loudest <= 0.0:
		return 0.0
	return clampf(inverse_lerp(_look.number("quiet_db"), _look.number("loud_db"), linear_to_db(loudest)), 0.0, 1.0)
