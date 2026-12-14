class_name PilotMark
extends Label3D

## A word floating over a teammate's ship that says where its pilot is (#2393,
## MP-8, MP-10): "Reconnecting" while the pilot has dropped out of the game and
## may still rejoin, and "Headset off" while the pilot has taken the headset
## off and the ship flies on with no input (#2394, PLT-7). Hidden while the pilot is there. It faces the viewer and
## is drawn over the level, so it reads from any side. The words and size come
## from `data/coop/pilot_marks.json` (ARC-4). It reads a state word only and
## holds no simulation object (MP-2).

const NODE_NAME: String = "PilotMark"
const FILE: String = "res://data/coop/pilot_marks.json"
## The states it shows; "" hides it.
const DROPPED: String = "dropped"
const AWAY: String = "away"
const FALLBACK: Dictionary = {"dropped": "Reconnecting", "away": "Headset off", "height_m": 1.4, "pixel_size": 0.004, "font_size": 48}

var state: String = ""
var _words: Dictionary = FALLBACK


static func create() -> PilotMark:
	var mark: PilotMark = PilotMark.new()
	mark.name = NODE_NAME
	mark._words = load_words()
	mark.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	mark.no_depth_test = true
	mark.fixed_size = false
	mark.pixel_size = float(mark._words["pixel_size"])
	mark.font_size = int(mark._words["font_size"])
	mark.outline_size = 8
	mark.position = Vector3(0.0, float(mark._words["height_m"]), 0.0)
	mark.visible = false
	return mark


## The shipped words and sizes, or `FALLBACK` where the file is missing, broken
## or leaves a key out.
static func load_words(path: String = FILE) -> Dictionary:
	var words: Dictionary = FALLBACK.duplicate()
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(path)) if FileAccess.file_exists(path) else null
	if parsed is Dictionary:
		for key: String in FALLBACK:
			var value: Variant = (parsed as Dictionary).get(key)
			var wanted_text: bool = FALLBACK[key] is String
			if (wanted_text and value is String) or (not wanted_text and (value is float or value is int)):
				words[key] = value
	return words


## Shows the word for `new_state` (DROPPED or AWAY), or hides on "".
func show_state(new_state: String) -> void:
	state = new_state
	visible = new_state != "" and _words.has(new_state)
	if visible:
		text = str(_words[new_state])
