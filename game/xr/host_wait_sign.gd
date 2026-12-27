class_name HostWaitSign
extends Node3D

## The small line a co-op pilot reads while nothing comes from the host
## (#2930, MP-8) or the level waits for its players (#3010). It is fixed in the
## cockpit above the line of sight, clear of the targets and of the meltdown's
## large countdown (#3107), so the head turns past it, and it never touches the
## camera (CMF-3, CMF-8). No preset hides or changes it. It shows what it
## is told; the words and the times are `HostSilence`'s and `CoopStartSign`'s, the look is
## `res://xr/host_wait_sign.json` (ARC-4).

const NODE_NAME: String = "HostWaitSign"
const LOOK_FILE: String = "res://xr/host_wait_sign.json"
## Used whole when the file is rejected, so the sign still shows.
const FALLBACK: Dictionary = {"position_m": [0.0, 0.15, -0.55], "pixel_size": 0.0004,
	"font_size": 36.0, "color": [1.0, 0.8, 0.45]}
## Inside the ship's 1 m collision sphere, so no wall comes between.
const MAX_DISTANCE_M: float = 0.9
## Over the cockpit, and under the away overlay and the fades, which cover it.
const RENDER_PRIORITY: int = StatusPanel.RENDER_PRIORITY_TOP + 1

var _label: Label3D = Label3D.new()
## The sign's place from the cockpit's eye point.
var _local: Transform3D = Transform3D.IDENTITY


func _init(look_file: String = LOOK_FILE) -> void:
	name = NODE_NAME
	var look: Dictionary = parse_look(FileAccess.get_file_as_string(look_file))
	if look.is_empty():
		push_warning("%s is not a sign's look; using the built-in one" % look_file)
		look = FALLBACK
	_local = Transform3D(Basis.IDENTITY, _vector(look["position_m"]))
	var color: Vector3 = _vector(look["color"])
	_label.pixel_size = look["pixel_size"]
	_label.font_size = int(look["font_size"])
	_label.modulate = Color(color.x, color.y, color.z)
	_label.outline_modulate = Color(0.0, 0.0, 0.0, 0.85)
	_label.outline_size = 8
	_label.outline_render_priority = RENDER_PRIORITY - 1
	_label.render_priority = RENDER_PRIORITY
	_label.no_depth_test = true
	_label.shaded = false
	_label.double_sided = false
	_label.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_label)
	visible = false


## Shows `words` at `cockpit`, the eye point in the rig's space; "" hides the sign.
func show_words(words: String, cockpit: Transform3D) -> void:
	visible = not words.is_empty()
	if not visible:
		return
	if _label.text != words:
		_label.text = words
	transform = cockpit * _local


func text() -> String:
	return _label.text


## The look in `json_text`, or an empty dictionary when it is not one.
static func parse_look(json_text: String) -> Dictionary:
	var json: JSON = JSON.new()
	if json.parse(json_text) != OK or typeof(json.data) != TYPE_DICTIONARY:
		return {}
	var look: Dictionary = json.data
	if look.size() != FALLBACK.size() or not look.has_all(FALLBACK.keys()):
		return {}
	for key: String in ["position_m", "color"]:
		if typeof(look[key]) != TYPE_ARRAY or (look[key] as Array).size() != 3 \
				or not (look[key] as Array).all(func(part: Variant) -> bool: return typeof(part) == TYPE_FLOAT):
			return {}
	for key: String in ["pixel_size", "font_size"]:
		if typeof(look[key]) != TYPE_FLOAT or float(look[key]) <= 0.0:
			return {}
	var at: Vector3 = _vector(look["position_m"])
	return look if at.z < 0.0 and at.length() <= MAX_DISTANCE_M else {}


static func _vector(parts: Array) -> Vector3:
	return Vector3(parts[0], parts[1], parts[2])
