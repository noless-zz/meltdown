class_name LabelSetting
extends RefCounted

## The controller labels setting (#1852, PLT-5, CMF-4): Auto (the labels fade
## while the hand is out of view, `LabelFade`), Always shown, or Hidden. Kept
## between starts with the other headset settings, in its own small file, the
## way `MapChoice` keeps the map's place:
##
##     {"mode": "auto" | "shown" | "hidden"}
##
## Until the pilot chooses (no file), a profile that has not finished its
## first-launch flight test sees the labels Always shown, since they teach the
## controls; afterwards it sees Auto. A choice the pilot made always wins.
## A file with an unknown key or value counts as no choice, with one warning,
## so it never stops the game.
##
## View only: the file holds one word, and the mode decides only the labels'
## opacity, never input or ship state (ARC-3, CMF-6).

const DEFAULT_PATH: String = "user://meltdown_labels.json"
const FIELD_MODE: String = "mode"
const AUTO: String = "auto"
const SHOWN: String = "shown"
const HIDDEN: String = "hidden"
## In the order the menu row steps through them.
const MODES: Array[String] = [AUTO, SHOWN, HIDDEN]
## What the dev menu's row returns on a confirm, before the mode.
const PREFIX: String = "labels:"
const LOG_PREFIX: String = "Meltdown: control labels"
## Labels at least this opaque count as shown for the quick switch.
const SHOWN_ALPHA: float = 0.5

## Every warning pushed, so tests can read them.
var warnings: PackedStringArray = PackedStringArray()

## Where the choice is saved; "" keeps it in memory only (the tests, a rig
## that the game has not handed its saved setting).
var _path: String
## One of `MODES`, or "" while the pilot has not chosen.
var _chosen: String = ""


func _init(path: String = "") -> void:
	_path = path


## The setting of this launch: the saved choice, or none.
static func from_launch(path: String = DEFAULT_PATH) -> LabelSetting:
	var setting: LabelSetting = LabelSetting.new(path)
	setting.load_saved()
	return setting


## The pilot's choice, or "" while there is none.
func chosen() -> String:
	return _chosen


## The mode in force: the choice, or the first-launch rule without one.
func mode(first_launch: bool) -> String:
	return effective(_chosen, first_launch)


## `chosen` when it is one of `MODES`; otherwise Always shown until the
## first-launch flight test is done, then Auto.
static func effective(p_chosen: String, first_launch: bool) -> String:
	if MODES.has(p_chosen):
		return p_chosen
	return SHOWN if first_launch else AUTO


## The labels' opacity under `p_mode`, given the opacity the fade would give.
static func alpha(p_mode: String, fade_alpha: float) -> float:
	if p_mode == SHOWN:
		return 1.0
	if p_mode == HIDDEN:
		return 0.0
	return clampf(fade_alpha, 0.0, 1.0)


## The mode the quick switch (the hold on the label button) chooses: labels
## that are shown now get hidden, labels that are not (hidden, or faded under
## Auto) get Always shown, so one hold always brings them back.
static func toggled(alpha_now: float) -> String:
	return HIDDEN if alpha_now >= SHOWN_ALPHA else SHOWN


## Chooses `mode_name` (one of `MODES`) and saves it. An unknown name is
## ignored with one warning; returns whether it was taken.
func choose(mode_name: String) -> bool:
	if not MODES.has(mode_name):
		_warn("mode \"%s\" ignored, expected one of %s" % [mode_name, ", ".join(MODES)])
		return false
	_chosen = mode_name
	_save()
	return true


## Reads the saved choice. A missing file is no choice; an unreadable or wrong
## one is no choice with a warning.
func load_saved() -> void:
	_chosen = ""
	if _path == "" or not FileAccess.file_exists(_path):
		return
	var json: JSON = JSON.new()
	var parsed: bool = json.parse(FileAccess.get_file_as_string(_path)) == OK
	var saved: Variant = json.data if parsed else null
	if saved is Dictionary and (saved as Dictionary).size() == 1 \
			and MODES.has(str((saved as Dictionary).get(FIELD_MODE, ""))):
		_chosen = str((saved as Dictionary)[FIELD_MODE])
	else:
		_warn("%s ignored: expected {\"%s\": %s}" % [_path, FIELD_MODE, " | ".join(MODES)])


func _save() -> void:
	if _path == "":
		return
	var file: FileAccess = FileAccess.open(_path, FileAccess.WRITE)
	if file == null:
		_warn("could not save %s (%s)" % [_path, error_string(FileAccess.get_open_error())])
		return
	file.store_string(JSON.stringify({FIELD_MODE: _chosen}))
	file.close()


func _warn(text: String) -> void:
	var line: String = "%s %s" % [LOG_PREFIX, text]
	warnings.append(line)
	push_warning(line)
