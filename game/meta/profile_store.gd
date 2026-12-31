class_name ProfileStore
extends RefCounted

## Keeps the player's `Profile` on disk (#928, CRF-2, RUN-8). A save writes a
## temporary file next to the profile and then renames it over the old one, so a
## kill at any moment leaves either the old profile or the new one whole, never a
## half-written file (`SafeFileWrite`). The file name uses the codename (NAM-1).

const DEFAULT_PATH: String = "user://meltdown_profile.json"
const TEMP_SUFFIX: String = SafeFileWrite.TEMP_SUFFIX

var path: String = DEFAULT_PATH
## What the last `load_profile` or `save` had to say; empty when all went well.
var message: String = ""
## Set when the file on disk came from a newer build. Saves are then refused, so
## the newer profile is left exactly as it is.
var locked: bool = false
## Test seam: the save writes the temporary file and stops before the rename,
## as a kill at that moment would.
var stop_before_rename: bool = false
## Draws the story seed of a profile that has none (#3003); tests hand in their own.
var draw_seed: Callable = StorySeed.draw
## The same for the pilot's lasting number (#3334).
var draw_number: Callable = StorySeed.draw


func _init(profile_path: String = DEFAULT_PATH) -> void:
	path = profile_path


func temp_path() -> String:
	return SafeFileWrite.temp_path(path)


## Reads the profile. A missing or unreadable file gives an empty profile and a
## message; a file from a newer build also locks the store against saving. A
## temporary file left by a killed save is ignored: the profile it was replacing
## is still whole. A crew saved before ranks existed gets them here, once (#2592),
## and a profile without a story seed (#3003) or a lasting number (#3334) gets one.
## The file is then written at once, because another load would draw others; only one
## that could not be read is left as it is.
func load_profile() -> Profile:
	message = ""
	locked = false
	if not FileAccess.file_exists(path):
		# On disk at once: a teammate's save may know this pilot by the number before
		# anything else here is worth a save.
		var first: Profile = _new_profile()
		_keep_drawn(first)
		message = "no profile at %s yet; starting with an empty one" % path
		return first
	var file: FileAccess = FileAccess.open(path, FileAccess.READ)
	if file == null:
		message = "cannot open %s (%s); starting with an empty profile" % [
			path, error_string(FileAccess.get_open_error())]
		return _new_profile()
	var text: String = file.get_as_text()
	file.close()
	var read: Profile = Profile.parse_json(text)
	if read.too_new:
		locked = true
		message = "%s: %s; it is left untouched and this build will not save over it" % [path, read.error]
		return _new_profile()
	if read.error != "":
		message = "%s is unreadable (%s); starting with an empty profile" % [path, read.error]
		return _new_profile()
	if CrewRankSpread.needed(read):
		var roles: CrewRoles = CrewRoles.parse_json(FileAccess.get_file_as_string(CrewRoles.ROLES_FILE))
		var problem: String = CrewRankSpread.apply(read, roles, CrewRanks.shipped())
		# Not in `message`: the profile itself was read well and may be saved.
		if problem != "":
			print("Meltdown: the saved crew got no ranks: %s" % problem)
	if _draw_missing(read):
		_keep_drawn(read)
	return read


func _new_profile() -> Profile:
	var profile: Profile = Profile.new()
	_draw_missing(profile)
	return profile


## Draws what `profile` keeps for good and does not have yet; true if anything.
func _draw_missing(profile: Profile) -> bool:
	var drawn: bool = false
	if profile.story_seed == StorySeed.NONE:
		profile.story_seed = draw_seed.call()
		drawn = true
	if profile.lasting_number == StorySeed.NONE:
		profile.lasting_number = draw_number.call()
		drawn = true
	return drawn


## Writes what was just drawn for `read` to its file. A profile shipped with the
## game is only ever read, and a crew that got no ranks waits for these too
## (see `Profile.to_json`).
func _keep_drawn(read: Profile) -> void:
	if path.begins_with("res://") or CrewRankSpread.needed(read):
		return
	if not save(read):
		# Not in `message`, for the same reason as above.
		print("Meltdown: the story seed and the lasting number were not saved: %s" % message)
		message = ""


## Writes `profile` safely (see the class comment). Returns false, with
## `message` set and the old file unchanged, when it could not.
func save(profile: Profile) -> bool:
	message = ""
	if locked:
		message = "%s came from a newer build; not saving over it" % path
		return false
	if profile.version > Profile.VERSION:
		message = "profile version %d is newer than this build writes" % profile.version
		return false
	var failure: String = SafeFileWrite.write(path, profile.to_json(), "profile", stop_before_rename)
	if failure != "":
		message = failure
		return false
	return true
