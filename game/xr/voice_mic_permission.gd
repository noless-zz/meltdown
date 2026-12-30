class_name VoiceMicPermission
extends RefCounted

## Whether co-op voice may open the microphone (MP-9, #2310). On Android
## `RECORD_AUDIO` is asked for the first time the player talks, never when
## hosting starts, as `ChecklistMicRecorder` does for spoken notes: a fresh
## install then shows the system's question when the player means to speak,
## and the microphone starts once it is allowed. The base's Co-op station can ask
## too (`ask`, #3271). Other systems need no question.

const GRANTED: String = ChecklistRecorder.GRANTED
const NOT_ASKED: String = ChecklistRecorder.NOT_ASKED
const ASKED: String = ChecklistRecorder.ASKED
const REFUSED: String = ChecklistRecorder.REFUSED
const ANDROID_PERMISSION: String = ChecklistMicRecorder.ANDROID_PERMISSION

## One of `GRANTED`, `NOT_ASKED`, `ASKED` or `REFUSED`.
var state: String = NOT_ASKED
## Questions put to the system.
var requests: int = 0
## Refused, and the system will not ask again: only its settings can allow it now.
var closed: bool = false

## `() -> bool`: whether the system already allows the microphone.
var _is_granted: Callable
## `() -> bool`: asks; true when already allowed, else the answer comes later.
var _request: Callable
## `() -> bool`: after a refusal, whether the system would still ask.
var _asks_again: Callable
## True once the talk hold was let go after a refusal.
var _new_press: bool = false


func _init(p_is_granted: Callable, p_request: Callable, p_asks_again: Callable = func() -> bool: return true) -> void:
	_is_granted = p_is_granted
	_request = p_request
	_asks_again = p_asks_again
	if _is_granted.call():
		state = GRANTED


## The permission for this system. On Android, the answer to a question
## arrives through `tree`'s permission signal.
static func for_os(tree: SceneTree) -> VoiceMicPermission:
	if OS.get_name() != "Android":
		return VoiceMicPermission.new(func() -> bool: return true, func() -> bool: return true)
	var permission: VoiceMicPermission = VoiceMicPermission.new(
		func() -> bool: return OS.get_granted_permissions().has(ANDROID_PERMISSION),
		func() -> bool: return OS.request_permission(ANDROID_PERMISSION), _android_asks_again)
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
	if state != ASKED and look() == GRANTED:
		return true
	if state == NOT_ASKED or (state == REFUSED and _new_press):
		ask()
	_new_press = false
	return state == GRANTED


## Puts the question to the system, unless the microphone is allowed already.
func ask() -> void:
	if look() == GRANTED:
		return
	requests += 1
	state = GRANTED if _request.call() else ASKED


## The state now: the player may have allowed the microphone in the settings, or
## for a spoken remark, since it was last asked about here.
func look() -> String:
	if state != GRANTED and _is_granted.call():
		state = GRANTED
	if state == GRANTED:
		closed = false
	return state


## The system's answer to a question; `permission` is the one asked about.
func answered(permission: String, granted: bool) -> void:
	if permission == ANDROID_PERMISSION:
		state = GRANTED if granted else REFUSED
		closed = not granted and not _asks_again.call()


## Call when the talk hold is let go, so the next talk may ask again.
func released() -> void:
	_new_press = true


## Android shows no question once the player refused twice, and answers at once. It
## says so by no longer wanting the reason for the question shown first.
static func _android_asks_again() -> bool:
	if not Engine.has_singleton("AndroidRuntime"):
		return true
	var activity: Object = Engine.get_singleton("AndroidRuntime").call("getActivity")
	return activity == null or bool(activity.call("shouldShowRequestPermissionRationale", ANDROID_PERMISSION))
