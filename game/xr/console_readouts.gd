class_name ConsoleReadouts
extends Node3D

## The rest of what the floating status panel showed, on the ship's console
## (#1462, GFX-2, CMF-8, PLT-5, SLV-1, CMB-1, ARC-4): the weapon slots, the
## held part, the carried count, the miners and the meltdown countdown. The
## cockpit frame builds one of these from its file's `readouts` list
## (`CockpitReadout`) as a child, beside `ConsoleGauges`, so the read-outs are
## part of the cockpit model: they move only with the frame, never with the
## head, and a preset change rebuilds them with the frame.
##
## Each read-out is a dark plate with its label small at the top and its value
## below. Text sizes are angles, so every preset shows the same size at its
## own distance. A value too wide for its plate is drawn smaller, down to
## `MIN_VALUE_DEG`, and one still too wide there is cut short with an ellipsis,
## so it never runs over a neighbour (#1684). An empty slot or hold is dimmer
## than a filled one. The
## countdown shows only while a meltdown runs, in the panel's warning red
## under its last 30 seconds. All unshaded: one draw call for the plates and
## one per text.
##
## View only: `show_values` takes this frame's `ConsoleReadoutValues` and
## nothing here reads or writes the simulation (ARC-3, MP-2).

const NODE_NAME: String = "ConsoleReadouts"
## The plates share the gauges' bezel colour, so the console reads as one.
const PLATE_COLOR: Color = ConsoleGauges.BEZEL_COLOR
const LABEL_COLOR: Color = Color(0.6, 0.68, 0.74)
const PLATE_DEPTH_M: float = ConsoleGauges.BEZEL_DEPTH_M
const MARGIN_M: float = 0.003
const TEXT_LIFT_M: float = 0.002
## Text heights seen from the eye, degrees. Both at least the status panel's
## text (about 1.33 degrees, `test_console_readouts.gd`).
const LABEL_DEG: float = 1.4
const VALUE_DEG: float = 1.7
## A long value shrinks to fit its plate, never below this.
const MIN_VALUE_DEG: float = 1.0
## Centres of the label and the value as shares of the plate's height, so
## each one's line, descenders and all, stays on the plate (#1684).
const LABEL_Y_SHARE: float = 0.22
const VALUE_Y_SHARE: float = -0.16
## Ends a value cut short to fit its plate; `CUT_MARK_PLAIN` where the font
## has no ellipsis glyph.
const CUT_MARK: String = "\u2026"
const CUT_MARK_PLAIN: String = "..."
## Glyphs are rasterised at this size and scaled by `pixel_size`.
const FONT_SIZE: int = 32
## An empty slot or hold draws its value at this share of its colour.
const IDLE_SHARE: float = 0.55

var readouts: Array[CockpitReadout] = []
## Frames shown since built.
var updates: int = 0
## The text each read-out shows now, by id; "" for a hidden countdown. A value
## cut short on its plate is still its whole text here.
var shown: Dictionary[String, String] = {}

var _plates: MultiMeshInstance3D = null
var _places: Array[Transform3D] = []
var _labels: Array[Label3D] = []
var _values: Array[Label3D] = []
## The whole text each value label was last fitted for.
var _fitted: Array[String] = []


func _init(list: Array[CockpitReadout] = []) -> void:
	name = NODE_NAME
	readouts = list
	_build()


## The read-outs child of `frame`, or null.
static func of_frame(frame: Node3D) -> ConsoleReadouts:
	return frame.get_node_or_null(NODE_NAME) as ConsoleReadouts if frame != null else null


## Shows `values` on the read-outs of `frame`'s console, if it has any.
static func feed(frame: Node3D, values: ConsoleReadoutValues) -> void:
	var console: ConsoleReadouts = of_frame(frame)
	if console != null and values != null:
		console.show_values(values)


func show_values(values: ConsoleReadoutValues) -> void:
	updates += 1
	for index: int in readouts.size():
		var readout: CockpitReadout = readouts[index]
		var text: String = values.text_for(readout)
		var hidden: bool = readout.shows == CockpitReadout.COUNTDOWN and text == ""
		_set_hidden(index, hidden)
		shown[readout.id] = text
		var value: Label3D = _values[index]
		if _fitted[index] != text:
			_fitted[index] = text
			_fit(value, readout, text)
		value.modulate = _value_color(readout, values)


## The read-out with `id`, or null.
func readout_named(id: String) -> CockpitReadout:
	for readout: CockpitReadout in readouts:
		if readout.id == id:
			return readout
	return null


## The first read-out showing `shows` (and `slot`, for a weapon kind), or null.
func readout_showing(shows: String, slot: int = 0) -> CockpitReadout:
	for readout: CockpitReadout in readouts:
		if readout.shows == shows and readout.slot == slot:
			return readout
	return null


## Where read-out `index`'s plate sits, in the frame's space.
func place(index: int) -> Transform3D:
	return _places[index]


func is_drawn(index: int) -> bool:
	return _values[index].visible


func value_label(index: int) -> Label3D:
	return _values[index]


func caption_label(index: int) -> Label3D:
	return _labels[index]


## Angular height, degrees, of `label`'s text seen from the eye at `distance_m`.
static func text_angle_deg(label: Label3D, distance_m: float) -> float:
	return rad_to_deg(2.0 * atan(float(label.font_size) * label.pixel_size * 0.5 / distance_m))


## The pixel size that draws text `angle_deg` tall at `distance_m`.
static func pixel_size_for(angle_deg: float, distance_m: float) -> float:
	return 2.0 * distance_m * tan(deg_to_rad(angle_deg) * 0.5) / float(FONT_SIZE)


func _build() -> void:
	if readouts.is_empty():
		return
	var multimesh: MultiMesh = MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_3D
	var box: BoxMesh = BoxMesh.new()
	box.size = Vector3.ONE
	multimesh.mesh = box
	multimesh.instance_count = readouts.size()
	_plates = MultiMeshInstance3D.new()
	_plates.name = "Plates"
	_plates.multimesh = multimesh
	_plates.material_override = _material()
	_plates.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_plates)
	for index: int in readouts.size():
		var readout: CockpitReadout = readouts[index]
		_places.append(Transform3D(CockpitGeometry.facing_basis(readout.yaw_deg, readout.pitch_deg),
			CockpitGeometry.direction(readout.yaw_deg, readout.pitch_deg) * readout.distance_m))
		_labels.append(_text("Label_%s" % readout.id, readout, LABEL_Y_SHARE, LABEL_DEG, LABEL_COLOR))
		_labels[index].text = readout.label
		_values.append(_text("Value_%s" % readout.id, readout, VALUE_Y_SHARE, VALUE_DEG, readout.color))
		_fitted.append("")
		shown[readout.id] = ""
		_set_hidden(index, readout.shows == CockpitReadout.COUNTDOWN)
	show_values(ConsoleReadoutValues.new())
	updates = 0


func _set_hidden(index: int, hidden: bool) -> void:
	var readout: CockpitReadout = readouts[index]
	# A zero-size plate draws nothing and keeps the one multimesh.
	var size: Vector3 = Vector3.ZERO if hidden else Vector3(readout.size_m.x, readout.size_m.y, PLATE_DEPTH_M)
	_plates.multimesh.set_instance_transform(index,
		_places[index] * Transform3D(Basis.from_scale(size), Vector3(0.0, 0.0, -PLATE_DEPTH_M * 0.5)))
	_labels[index].visible = not hidden
	_values[index].visible = not hidden


## Draws `text` on `label` at `VALUE_DEG`, or smaller down to `MIN_VALUE_DEG`
## when that is too wide for the plate, and cut short with an ellipsis when it
## is too wide even there.
static func _fit(label: Label3D, readout: CockpitReadout, text: String) -> void:
	var full: float = pixel_size_for(VALUE_DEG, readout.distance_m)
	var font: Font = label.font if label.font != null else ThemeDB.fallback_font
	var width_px: float = _width_px(font, text, label.font_size)
	var room_m: float = maxf(readout.size_m.x - 2.0 * MARGIN_M, 0.001)
	var fitted: float = full if width_px <= 0.0 else minf(full, room_m / width_px)
	label.pixel_size = maxf(fitted, pixel_size_for(MIN_VALUE_DEG, readout.distance_m))
	label.text = cut_to_fit(text, font, label.font_size, room_m / label.pixel_size)


## `text`, or as much of it as fits `room_px` wide with an ellipsis after it.
static func cut_to_fit(text: String, font: Font, font_size: int, room_px: float) -> String:
	if _width_px(font, text, font_size) <= room_px:
		return text
	var mark: String = CUT_MARK if font.has_char(CUT_MARK.unicode_at(0)) else CUT_MARK_PLAIN
	for keep: int in range(text.length() - 1, 0, -1):
		var cut: String = text.left(keep).strip_edges(false, true).trim_suffix(",") + mark
		if _width_px(font, cut, font_size) <= room_px:
			return cut
	return mark


static func _width_px(font: Font, text: String, font_size: int) -> float:
	return font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x


static func _value_color(readout: CockpitReadout, values: ConsoleReadoutValues) -> Color:
	if values.is_cued(readout):
		return values.cue_color
	if readout.shows == CockpitReadout.COUNTDOWN and values.countdown >= 0.0 \
			and values.countdown < StatusPanel.MELTDOWN_WARNING_SECONDS:
		return StatusPanel.HULL_WARNING_COLOR
	if values.is_idle(readout):
		return Color(readout.color.r * IDLE_SHARE, readout.color.g * IDLE_SHARE, readout.color.b * IDLE_SHARE)
	return readout.color


func _text(node_name: String, readout: CockpitReadout, y_share: float, angle_deg: float, color: Color) -> Label3D:
	var label: Label3D = Label3D.new()
	label.name = node_name
	label.font_size = FONT_SIZE
	label.pixel_size = pixel_size_for(angle_deg, readout.distance_m)
	label.outline_size = 0
	label.shaded = false
	label.double_sided = false
	label.modulate = color
	label.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	label.transform = _places[_places.size() - 1] * Transform3D(Basis.IDENTITY,
		Vector3(0.0, readout.size_m.y * y_share, TEXT_LIFT_M))
	add_child(label)
	return label


static func _material() -> StandardMaterial3D:
	var material: StandardMaterial3D = StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.albedo_color = PLATE_COLOR
	return material
