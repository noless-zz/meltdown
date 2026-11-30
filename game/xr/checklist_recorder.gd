class_name ChecklistRecorder
extends RefCounted

## The small interface the checklist's spoken notes go through (#1541, DEV-6):
## ask for the microphone, record, stop into a WAV file, play one back. The
## headset's one is `ChecklistMicRecorder`; unit tests hand the wiring a fake,
## since a test cannot speak. This base is the build with no microphone: it is
## never allowed, so the note action says so and the checklist works as before.
##
## Nothing here uploads anything (DEV-10): files are written where the caller
## says, in the game's own storage.

## The microphone may be used.
const GRANTED: String = "granted"
## Not asked yet; the first note asks (the permission is asked only then).
const NOT_ASKED: String = "not_asked"
## Asked; the system's question is up and no answer has come.
const ASKED: String = "asked"
## The person said no, or there is no microphone.
const REFUSED: String = "refused"


## One of `GRANTED`, `NOT_ASKED`, `ASKED` or `REFUSED`.
func permission() -> String:
	return REFUSED


## Puts the system's question up; `permission()` gives the answer later.
func ask_permission() -> void:
	pass


## Starts recording. Returns "" or why it could not.
func start() -> String:
	return "no microphone"


func is_recording() -> bool:
	return false


## How long the recording running now has gone, in seconds; 0 when none runs.
func seconds() -> float:
	return 0.0


## Stops recording and writes what was heard to `path` as WAV. Returns "" or what failed.
func finish(_path: String) -> String:
	return "not recording"


## Stops recording and keeps nothing.
func cancel() -> void:
	pass


## Plays the WAV file at `path`. Returns "" or what failed.
func play(_path: String) -> String:
	return "no player"


func stop_playing() -> void:
	pass
