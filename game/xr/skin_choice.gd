class_name SkinChoice
extends RefCounted

## The skin pack chosen in the dev menu (#1726, SKN-4, decision record 0014),
## kept between starts in its own small file on this device, the way
## `MapChoice` keeps the map's place:
##
##     {"skin": "<pack id>"}
##
## A view setting only (ARC-3, CMF-6): it is never written into the profile or
## any simulation data, so it stays on the developer's headset and changes
## nothing a session computes. A missing file (an older install) gives
## `default`; an unreadable one gives `default` with one warning. A saved pack
## that is refused at start (deleted, broken, over budget) leaves `default`
## in use as `Skins.apply` does (SKN-3), and the file is left as it is.
##
## At the start the saved pack is read in one go, as nothing is shown yet. A
## pack chosen later loads away from the main thread (`SkinLoader`, #2784).

const DEFAULT_PATH: String = "user://meltdown_skin_choice.json"
const FIELD: String = "skin"
## What the dev menu's Skin row returns on a confirm, before the pack id.
const PREFIX: String = "skin:"
const LOG_PREFIX: String = "Meltdown: skin"

## Every warning pushed, so tests can read them.
var warnings: PackedStringArray = PackedStringArray()

var _path: String
var _loader: SkinLoader = SkinLoader.new()


func _init(path: String = DEFAULT_PATH) -> void:
	_path = path


## The saved pack id, or `default` when nothing usable is saved.
func saved() -> String:
	if not FileAccess.file_exists(_path):
		return Skins.DEFAULT_ID
	var json: JSON = JSON.new()
	var data: Variant = json.data if json.parse(FileAccess.get_file_as_string(_path)) == OK else null
	if data is Dictionary and (data as Dictionary).size() == 1 and (data as Dictionary).get(FIELD) is String \
			and String((data as Dictionary)[FIELD]) != "":
		return String((data as Dictionary)[FIELD])
	_warn("%s ignored: expected {\"%s\": \"<pack id>\"}" % [_path, FIELD])
	return Skins.DEFAULT_ID


## Puts the saved pack in use; called once when the game starts. Returns ""
## or the reason it was refused.
func start() -> String:
	var id: String = saved()
	return Skins.apply(id) if id != Skins.DEFAULT_ID else ""


## Begins loading pack `id`; the pack in use stays until `step` puts it on. A
## pack still loading is dropped: the last choice wins.
func choose(id: String) -> void:
	_loader.start(id)


## The pack chosen and still loading, "" for none.
func loading() -> String:
	return _loader.wanted


## Once a frame. Returns {} while nothing has come in; in the frame the chosen
## pack goes on, {"id", "reason": ""} and the choice is saved; when it is
## refused, its reason: the pack in use then stays and nothing is saved.
func step() -> Dictionary:
	var done: Dictionary = _loader.step()
	if done.get("reason") == "":
		_save(String(done["id"]))
	return done


func _save(id: String) -> void:
	var file: FileAccess = FileAccess.open(_path, FileAccess.WRITE)
	if file == null:
		_warn("could not save %s (%s)" % [_path, error_string(FileAccess.get_open_error())])
		return
	file.store_string(JSON.stringify({FIELD: id}))
	file.close()


func _warn(text: String) -> void:
	var line: String = "%s %s" % [LOG_PREFIX, text]
	warnings.append(line)
	push_warning(line)
