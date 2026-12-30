class_name PilotMark
extends Label3D

## A word floating over a teammate's ship that says where its pilot is (#2393,
## MP-8, MP-10): "Reconnecting" while the pilot has dropped out of the game and
## may still rejoin, and "Headset off" while the pilot has taken the headset
## off and the ship flies on with no input (#2394, PLT-7). Hidden while the pilot is there. While the pilot
## talks a loudspeaker stands to the left of the word, or alone (#3272, MP-9). It faces the viewer and
## is drawn over the level, so it reads from any side. The words and size come
## from `data/coop/pilot_marks.json` (ARC-4). It reads a state word only and
## holds no simulation object (MP-2).

const NODE_NAME: String = "PilotMark"
const FILE: String = "res://data/coop/pilot_marks.json"
## The states it shows; "" hides it.
const DROPPED: String = "dropped"
const AWAY: String = "away"
## How the pilot's voice reaches this one, for `show_talking`; "" for not talking.
const HEARD: String = "heard"
const TOO_FAR: String = "too_far"
const FALLBACK: Dictionary = {"dropped": "Reconnecting", "away": "Headset off", "height_m": 1.4, "pixel_size": 0.004,
	"font_size": 48, "talk_icon_m": 0.3, "talk_gap_m": 0.08, "heard_color": "8cd9ff", "too_far_color": "9ea6b3"}

var state: String = ""
## `HEARD`, `TOO_FAR` or "".
var talking: String = ""
var speaker: MeshInstance3D = MeshInstance3D.new()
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
	mark._add_speaker()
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
	if new_state == state:
		return
	state = new_state
	text = str(_words[new_state]) if new_state != "" and _words.has(new_state) else ""
	_show_speaker()


## Shows the loudspeaker for `how` (HEARD or TOO_FAR), or takes it away on "".
func show_talking(how: String) -> void:
	if how == talking:
		return
	talking = how
	_show_speaker()


## The node turns to the viewer as the word does, and a turned node has no left of its
## own, so the mesh itself is built beside the word. That is only as either changes.
func _show_speaker() -> void:
	speaker.visible = talking != ""
	visible = text != "" or speaker.visible
	if not speaker.visible:
		return
	var tall: float = float(_words["talk_icon_m"])
	speaker.mesh = SpeakerIcon.mesh(tall, talking == HEARD, Vector2(-_word_half_m(tall), 0.0))
	(speaker.material_override as StandardMaterial3D).albedo_color = Color.from_string(
		str(_words[talking + "_color"]), Color.WHITE)


## From the word's middle to the loudspeaker's; 0 without a word.
func _word_half_m(tall: float) -> float:
	if text == "":
		return 0.0
	var letters: Font = font if font != null else ThemeDB.fallback_font
	var wide: float = letters.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x * pixel_size
	return wide * 0.5 + float(_words["talk_gap_m"]) + tall * 0.5


func _add_speaker() -> void:
	var material: StandardMaterial3D = StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	material.no_depth_test = true
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	speaker.name = "Speaker"
	speaker.material_override = material
	speaker.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	speaker.extra_cull_margin = 2.0  # Its box does not turn to the viewer with it.
	speaker.visible = false
	add_child(speaker)
