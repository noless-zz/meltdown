class_name CoopRunSaveStore
extends RefCounted

## Keeps one suspended team run on the host's headset (#3206, RUN-8), in a file
## of its own, so neither the solo run that waits (`RunSaveStore`) nor the
## profile is ever touched by it. A second team run replaces the first (decision
## record 0027). Writes go through `SafeFileWrite`: a kill in the middle of a
## save leaves the old file whole. The file name uses the codename (NAM-1).
##
## Unlike `RunSaveStore.take`, `read` leaves the file: the host looks at the run
## in the lobby, and a launch can still fail. `CoopRunKeep.follow` discards it
## once the run is under way again.

const DEFAULT_PATH: String = "user://meltdown_coop_run.json"

var path: String = DEFAULT_PATH
## What the last call had to say; empty when all went well.
var message: String = ""
## Test seam: the save writes the temporary file and stops before the rename,
## as a kill at that moment would.
var stop_before_rename: bool = false


func _init(save_path: String = DEFAULT_PATH) -> void:
	path = save_path


func temp_path() -> String:
	return SafeFileWrite.temp_path(path)


## Whether a team run waits on disk; a temporary file left by a kill is none.
func has_save() -> bool:
	return FileAccess.file_exists(path)


## Writes `run` over any run kept before. Refuses, with `message` set and the
## file on disk unchanged, a save that would not read back, or one over a file
## written by a newer build.
func save(run: CoopRunSave) -> bool:
	message = run.error if run.error != "" else run.check()
	if message != "":
		message = "not saving the team's run: %s" % message
		return false
	if from_newer_build():
		message = "%s came from a newer build; not saving over it" % path
		return false
	message = SafeFileWrite.write(path, run.to_json(), "team run save", stop_before_rename)
	return message == ""


## The kept run, its file left on disk; null with `message` set when there is
## none, or one that is unreadable or from a newer build.
func read() -> CoopRunSave:
	message = ""
	if not has_save():
		message = "no team run is kept at %s" % path
		return null
	var file: FileAccess = FileAccess.open(path, FileAccess.READ)
	if file == null:
		message = "cannot open %s (%s)" % [path, error_string(FileAccess.get_open_error())]
		return null
	var run: CoopRunSave = CoopRunSave.parse_json(file.get_as_text())
	file.close()
	if run.error != "":
		message = "%s: %s; it is left untouched" % [path, run.error]
		return null
	return run


## Removes the kept run and any temporary file a killed save left, but never a
## newer build's run. True when neither file remains.
func discard() -> bool:
	message = ""
	if from_newer_build():
		message = "%s came from a newer build; not deleting it" % path
		return false
	for file_path: String in [path, temp_path()]:
		if FileAccess.file_exists(file_path):
			var remove_error: Error = DirAccess.remove_absolute(file_path)
			if remove_error != OK:
				message = "cannot delete %s (%s)" % [file_path, error_string(remove_error)]
	return message == ""


## Whether the kept file came from a newer build, whose run is never touched.
func from_newer_build() -> bool:
	return has_save() and CoopRunSave.parse_json(FileAccess.get_file_as_string(path)).too_new
