class_name ChecklistFakeRecorder
extends ChecklistRecorder

## A microphone for the spoken-note tests (#1541): a test sets what the
## system answers and how long a recording has gone, and `finish` writes a
## small stand-in file where a WAV would go, so the store's files are real.

## What `permission()` says; `ask_permission` turns NOT_ASKED into `answer`.
var state: String = GRANTED
var answer: String = GRANTED
var asked: int = 0
var elapsed: float = 0.0
var recording: bool = false
## What `start` and `finish` refuse with; "" lets them work.
var start_error: String = ""
var played: Array[String] = []
var playing: bool = false
var cancelled: int = 0


func permission() -> String:
	return state


func ask_permission() -> void:
	asked += 1
	state = answer


func start() -> String:
	if start_error != "":
		return start_error
	recording = true
	elapsed = 0.0
	return ""


func is_recording() -> bool:
	return recording


func seconds() -> float:
	return elapsed if recording else 0.0


func finish(path: String) -> String:
	if not recording:
		return "not recording"
	recording = false
	var file: FileAccess = FileAccess.open(path, FileAccess.WRITE)
	if file == null:
		return "cannot write %s" % path
	file.store_string("RIFF fake note %.1f s" % elapsed)
	file.close()
	return ""


func cancel() -> void:
	recording = false
	cancelled += 1


func play(path: String) -> String:
	if not FileAccess.file_exists(path):
		return "no file %s" % path.get_file()
	played.append(path)
	playing = true
	return ""


func stop_playing() -> void:
	playing = false
