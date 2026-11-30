class_name ChecklistMicRecorder
extends ChecklistRecorder

## The headset microphone behind the checklist's spoken notes (#1541, DEV-6).
## The microphone plays into a muted bus of its own whose record effect keeps
## what it hears, so nothing reaches the speakers; a second player plays a
## saved note on the master bus. Both players hang under the rig and do
## nothing until a note is recorded or played.
##
## On Android, `RECORD_AUDIO` is asked for only when the first note is
## recorded (`ask_permission`), never at start. Other systems need no
## question. Audio input is enabled in `project.godot`; without it the
## microphone stream is silent and a note says "nothing heard".

const BUS: String = "ChecklistNote"
const ANDROID_PERMISSION: String = "android.permission.RECORD_AUDIO"
const INPUT_NAME: String = "ChecklistNoteMic"
const OUTPUT_NAME: String = "ChecklistNotePlayer"

var _input: AudioStreamPlayer = null
var _output: AudioStreamPlayer = null
var _effect: AudioEffectRecord = null
var _state: String = GRANTED
## When the recording running now started (`Time.get_ticks_msec`), or -1.
var _started_ms: int = -1


## Hangs the two players under `parent` and notes whether the system must be asked.
func attach(parent: Node) -> void:
	if _input != null or parent == null:
		return
	_input = AudioStreamPlayer.new()
	_input.name = INPUT_NAME
	parent.add_child(_input)
	_output = AudioStreamPlayer.new()
	_output.name = OUTPUT_NAME
	parent.add_child(_output)
	if OS.get_name() == "Android":
		_state = GRANTED if _granted() else NOT_ASKED
		var tree: SceneTree = parent.get_tree()
		if tree != null:
			tree.on_request_permissions_result.connect(_on_permission_result)


func permission() -> String:
	if _input == null:
		return REFUSED
	if _state != GRANTED and OS.get_name() == "Android" and _granted():
		_state = GRANTED
	return _state


func ask_permission() -> void:
	if _input == null or _state == GRANTED:
		return
	# True when already granted; otherwise the answer comes as a signal.
	_state = GRANTED if OS.request_permission(ANDROID_PERMISSION) else ASKED


func start() -> String:
	if permission() != GRANTED:
		return "microphone not allowed"
	if is_recording():
		return ""
	_effect = _record_effect()
	_input.stream = AudioStreamMicrophone.new()
	_input.bus = BUS
	_input.play()
	_effect.set_recording_active(true)
	_started_ms = Time.get_ticks_msec()
	return ""


func is_recording() -> bool:
	return _started_ms >= 0


func seconds() -> float:
	return (Time.get_ticks_msec() - _started_ms) / 1000.0 if is_recording() else 0.0


func finish(path: String) -> String:
	if not is_recording():
		return "not recording"
	_effect.set_recording_active(false)
	var heard: AudioStreamWAV = _effect.get_recording()
	_stop_input()
	if heard == null or heard.data.is_empty():
		return "nothing heard"
	var failed: Error = heard.save_to_wav(path)
	return "" if failed == OK else "%s: %s" % [path, error_string(failed)]


func cancel() -> void:
	if is_recording():
		_effect.set_recording_active(false)
		_stop_input()


func play(path: String) -> String:
	if _output == null:
		return "no player"
	var note: AudioStreamWAV = AudioStreamWAV.load_from_file(path)
	if note == null:
		return "cannot read %s" % path.get_file()
	_output.stream = note
	_output.play()
	return ""


func stop_playing() -> void:
	if _output != null and _output.playing:
		_output.stop()


func _stop_input() -> void:
	_input.stop()
	_input.stream = null  # Lets the microphone go between notes.
	_started_ms = -1


## The record effect on the note bus, making the bus the first time.
func _record_effect() -> AudioEffectRecord:
	var index: int = AudioServer.get_bus_index(BUS)
	if index < 0:
		AudioServer.add_bus()
		index = AudioServer.bus_count - 1
		AudioServer.set_bus_name(index, BUS)
		AudioServer.set_bus_mute(index, true)  # Recorded, never heard.
		var effect: AudioEffectRecord = AudioEffectRecord.new()
		effect.format = AudioStreamWAV.FORMAT_16_BITS
		AudioServer.add_bus_effect(index, effect)
	return AudioServer.get_bus_effect(index, 0) as AudioEffectRecord


func _granted() -> bool:
	return OS.get_granted_permissions().has(ANDROID_PERMISSION)


func _on_permission_result(name: String, granted: bool) -> void:
	if name == ANDROID_PERMISSION:
		_state = GRANTED if granted else REFUSED
