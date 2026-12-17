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
## Each read-out is a dark plate with pictures on it and its caption small
## under them (#1686, playtest #1653): a weapon slot shows its weapon's icon
## and a fire mark, a secondary its rounds left; the hold its part's icon;
## carried each kind's icon with a count; miners an icon with a count
## (`ConsoleFace`, `ConsoleFaceView`). The countdown is the only value drawn as
## text, and only while a meltdown runs, in the panel's warning red under its
## last 30 seconds. The Alarm read-out (#2540) names the alarm's step in
## words, and for a moment after each alarm chime what the chime means; it is
## hidden in a level with no alarm. Text sizes are angles, so every preset shows the same size
## at its own distance; no drawn line is longer than the look's `text_limit`.
## A cue (#1597) draws the read-out's numbers and caption in the cue colour.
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
## Glyphs are rasterised at this size and scaled by `pixel_size`.
const FONT_SIZE: int = 32
## An empty slot or hold draws its value at this share of its colour.
const IDLE_SHARE: float = 0.55
## The value's text height for the countdown and the numbers beside icons.

var readouts: Array[CockpitReadout] = []
## Sizes, icons and limits of the pictures (#1686).
var look: ConsoleReadoutLook
## Frames shown since built.
var updates: int = 0
## What each read-out stands for now, by id, in words: the weapon's or part's
## name, the carried line, a cue's words; "" for a hidden countdown. The
## plate draws it as pictures (`faces`); the words are for checks and tests.
var shown: Dictionary[String, String] = {}
## What each read-out draws now, by id.
var faces: Dictionary[String, ConsoleFace] = {}
## Frames `show_values` drew anew since built, for the tests (#2324).
var redraws: int = 0

var _plates: MultiMeshInstance3D = null
var _places: Array[Transform3D] = []
var _labels: Array[Label3D] = []
var _faces: Array[ConsoleFaceView] = []
## Each read-out's plate: 1 hidden, 0 shown, -1 not yet set.
var _hidden: Array[int] = []
## The values last drawn; a frame that reads the same draws nothing (#2324).
var _last_values: ConsoleReadoutValues = null


func _init(list: Array[CockpitReadout] = [], p_look: ConsoleReadoutLook = null) -> void:
	name = NODE_NAME
	readouts = list
	look = p_look if p_look != null else ConsoleReadoutLook.shared()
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
	# Most frames read as the last one did; building every face again cost the
	# headset each frame for nothing (#2324). The look and the list are fixed.
	# The same object again may have been changed in place, so it draws.
	if values != null and values != _last_values and values.same_as(_last_values):
		return
	_last_values = values
	redraws += 1
	for index: int in readouts.size():
		var readout: CockpitReadout = readouts[index]
		var text: String = values.text_for(readout)
		var hidden: bool = CockpitReadout.HIDE_EMPTY.has(readout.shows) and text == ""
		_set_hidden(index, hidden)
		shown[readout.id] = text
		var face: ConsoleFace = ConsoleFace.of(readout, values, look)
		faces[readout.id] = face
		var colors: Array[Color] = []
		for item: Dictionary in face.items:
			colors.append(_count_color(readout, values, item))
		_faces[index].show_face(face, colors, look, maxf(readout.size_m.x - 2.0 * MARGIN_M, 0.001))
		_labels[index].modulate = values.cue_color if values.is_cued(readout) else LABEL_COLOR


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
	return _faces[index].visible


## The pictures of read-out `index`.
func face_view(index: int) -> ConsoleFaceView:
	return _faces[index]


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
		_labels.append(_text("Label_%s" % readout.id, readout, look.numbers["caption_y_share"], LABEL_DEG, LABEL_COLOR))
		_labels[index].text = readout.label
		var face: ConsoleFaceView = ConsoleFaceView.new(readout.distance_m)
		face.name = "Face_%s" % readout.id
		face.transform = _places[index] * Transform3D(Basis.IDENTITY,
			Vector3(0.0, readout.size_m.y * look.numbers["row_y_share"], TEXT_LIFT_M))
		add_child(face)
		_faces.append(face)
		shown[readout.id] = ""
		_set_hidden(index, CockpitReadout.HIDE_EMPTY.has(readout.shows))
	show_values(ConsoleReadoutValues.new())
	updates = 0
	redraws = 0


func _set_hidden(index: int, hidden: bool) -> void:
	var state: int = 1 if hidden else 0
	if index < _hidden.size() and _hidden[index] == state:
		return  # The plate is already so; a multimesh write each frame costs on the headset (#2237).
	while _hidden.size() <= index:
		_hidden.append(-1)
	_hidden[index] = state
	var readout: CockpitReadout = readouts[index]
	# A zero-size plate draws nothing and keeps the one multimesh.
	var size: Vector3 = Vector3.ZERO if hidden else Vector3(readout.size_m.x, readout.size_m.y, PLATE_DEPTH_M)
	_plates.multimesh.set_instance_transform(index,
		_places[index] * Transform3D(Basis.from_scale(size), Vector3(0.0, 0.0, -PLATE_DEPTH_M * 0.5)))
	_labels[index].visible = not hidden
	_faces[index].visible = not hidden


## The colour of `item`'s number on `readout`: the cue's while a cue is up,
## the warning red late in a meltdown or at the alarm's last step (#2540), the empty colour for a secondary out
## of rounds, dimmer for an empty one, else the read-out's own.
func _count_color(readout: CockpitReadout, values: ConsoleReadoutValues, item: Dictionary) -> Color:
	if values.is_cued(readout):
		return values.cue_color
	if readout.shows == CockpitReadout.COUNTDOWN and values.countdown >= 0.0 \
			and values.countdown < StatusPanel.MELTDOWN_WARNING_SECONDS:
		return StatusPanel.HULL_WARNING_COLOR
	if readout.shows == CockpitReadout.ALARM and values.alarm_steps > 0 and values.alarm_step >= values.alarm_steps:
		return StatusPanel.HULL_WARNING_COLOR
	if item["empty"]:
		return look.empty_rounds_color
	if item["dim"]:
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
