class_name VoiceMicPermission
extends RefCounted

## Whether co-op voice may open the microphone (MP-9, #2310). On Android
## `RECORD_AUDIO` is asked for the first time the player talks, never when
## hosting starts, as `ChecklistMicRecorder` does for spoken notes: a fresh
## install then shows the system's question when the player means to speak,
## and the microphone starts once it is allowed. Other systems need no question.

const GRANTED: String = ChecklistRecorder.GRANTED
const NOT_ASKED: String = ChecklistRecorder.NOT_ASKED
const ASKED: String = ChecklistRecorder.ASKED
const REFUSED: String = ChecklistRecorder.REFUSED
const ANDROID_PERMISSION: String = ChecklistMicRecorder.ANDROID_PERMISSION

## One of `GRANTED`, `NOT_ASKED`, `ASKED` or `REFUSED`.
var state: String = NOT_ASKED
## Questions put to the system.
var requests: int = 0

## `() -> bool`: whether the system already allows the microphone.
var _is_granted: Callable
## `() -> bool`: asks; true when already allowed, else the answer comes later.
var _request: Callable
## True once the talk hold was let go after a refusal.
var _new_press: bool = false


func _init(p_is_granted: Callable, p_request: Callable) -> void:
	_is_granted = p_is_granted
	_request = p_request
	if _is_granted.call():
		state = GRANTED


## The permission for this system. On Android, the answer to a question
## arrives through `tree`'s permission signal.
static func for_os(tree: SceneTree) -> VoiceMicPermission:
	if OS.get_name() != "Android":
		return VoiceMicPermission.new(func() -> bool: return true, func() -> bool: return true)
	var permission: VoiceMicPermission = VoiceMicPermission.new(
		func() -> bool: return OS.get_granted_permissions().has(ANDROID_PERMISSION),
		func() -> bool: return OS.request_permission(ANDROID_PERMISSION))
	if tree != null:
		tree.on_request_permissions_result.connect(permission.answered)
	return permission


## Whether the microphone may run this frame. While `talking` and never asked,
## asks once; a refusal is asked about again on a later talk, since the player
## pressed to talk knowing what it does.
func allows(talking: bool) -> bool:
	if state == GRANTED:
		return true
	if not talking:
		return false
	if state != ASKED and _is_granted.call():
		state = GRANTED
		return true
	if state == NOT_ASKED or (state == REFUSED and _new_press):
		requests += 1
		state = GRANTED if _request.call() else ASKED
	_new_press = false
	return state == GRANTED


## The system's answer to a question; `permission` is the one asked about.
func answered(permission: String, granted: bool) -> void:
	if permission == ANDROID_PERMISSION:
		state = GRANTED if granted else REFUSED


## Call when the talk hold is let go, so the next talk may ask again.
func released() -> void:
	_new_press = true
