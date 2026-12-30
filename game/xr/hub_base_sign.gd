class_name HubBaseSign
extends Label3D

## The sign a pilot reads as he comes through the dock hatch (#3294; COOP-7,
## CRW-2, CMF-8): whose base this is, or why he is home again. It hangs in the
## room facing the hatch, in the look of the stations' signs, and is away while
## it has nothing to say. Its place is data (`HubDock`'s file):
##
##     {"at_m": [x, y, z] in room space, "pixel_size": as `Label3D` has it,
##      "width_m": where its words wrap}
##
## Presentation only (ARC-3, MP-2).

const NODE_NAME: String = "BaseSign"
const KEYS: Array[String] = ["at_m", "pixel_size", "width_m"]


## What is wrong with `raw`, naming the field, or "".
static func problem(raw: Variant) -> String:
	if typeof(raw) != TYPE_DICTIONARY or (raw as Dictionary).keys() != KEYS:
		return "\"base_sign\" must have %s" % ", ".join(KEYS)
	if not HubRoomValues.is_vector(raw["at_m"], 3, -60.0, 60.0):
		return "base_sign.at_m must be [x, y, z]"
	var sizes: Vector2 = HubStationSignLift.PIXEL_SIZE_RANGE
	if not typeof(raw["pixel_size"]) in [TYPE_FLOAT, TYPE_INT] or float(raw["pixel_size"]) < sizes.x \
			or float(raw["pixel_size"]) > sizes.y:
		return "base_sign.pixel_size must be a number within %s..%s" % [sizes.x, sizes.y]
	if not typeof(raw["width_m"]) in [TYPE_FLOAT, TYPE_INT] or float(raw["width_m"]) <= 0.0:
		return "base_sign.width_m must be a number over 0"
	return ""


## `look` is one `problem` finds nothing wrong with. A label faces +z, where the
## hatch's wall is.
func _init(look: Dictionary) -> void:
	name = NODE_NAME
	position = Vector3(float(look["at_m"][0]), float(look["at_m"][1]), float(look["at_m"][2]))
	pixel_size = float(look["pixel_size"])
	width = float(look["width_m"]) / pixel_size
	autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	font_size = HubRoomParts.LABEL_FONT_SIZE
	modulate = HubRoomParts.LABEL_COLOR
	shaded = false
	layers = HubRoom.LAYER_BIT
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	visible = false


func say(words: String) -> void:
	if words != text:
		text = words  # Label3D rebuilds its glyphs on every assignment.
	visible = words != ""
