class_name ConsoleGauges
extends ConsoleGaugeFace

## Hull, shield and energy as lit instruments on the ship's console (#1461,
## #1685, GFX-2, CMF-8, PLT-5, ARC-4). The cockpit frame builds one of these
## from its file's `instruments` list (`CockpitInstrument`) as a child, so the
## instruments are part of the cockpit model: they move only with the frame,
## never with the head, and a preset change rebuilds them with the frame.
##
## Each instrument is a dark bezel with an icon and a short caption at the top
## and its shape below them. The three differ in shape, icon and colour
## (`ConsoleGaugeLook`, `res://xr/console_gauge_look.json`), so one glance
## tells which is which; a low or empty gauge changes the shape itself
## (`ConsoleGaugeShapes`), steadily, with no blinking (CMF-3) and no extra
## text. Everything is unshaded, so it glows at the same brightness in a dark
## mine and adds no light (GFX-4). Six draw calls in all: the bezels, the
## shapes' pieces and the icons in a multimesh each, and one per caption.
##
## View only: `show_gauges` takes this frame's `ShipGauges` snapshot, the same
## one the status panel shows, and nothing here reads or writes the simulation
## (ARC-3, MP-2).

const NODE_NAME: String = "ConsoleGauges"
## The face's colour, behind caption and shape; dark so both stand out from it
## and it stands out from the lighter dash (`test_console_gauges.gd`).
const BEZEL_COLOR: Color = Color(0.03, 0.035, 0.04)
const LABEL_COLOR: Color = Color(0.85, 0.95, 1.0)
## Bezel depth behind the face, metres.
const BEZEL_DEPTH_M: float = 0.008
## The caption's centre as a share of the face's height.
const LABEL_Y_SHARE: float = 0.2
## The icon's side as a share of the face's height, and the gap to its caption.
const ICON_SHARE: float = 0.3
const ICON_GAP_M: float = 0.0015

var instruments: Array[CockpitInstrument] = []
var look: ConsoleGaugeLook = null
## Frames shown since built.
var updates: int = 0
## The value each instrument showed last, by id; 1 before any frame.
var shown: Dictionary[String, float] = {}
## Frames each instrument showed its low or empty state, by id.
var low_frames: Dictionary[String, int] = {}
## Shapes laid out by `show_gauges` since built, for the tests (#2324).
var shape_draws: int = 0

var _bezels: MultiMeshInstance3D = null
var _pieces: MultiMeshInstance3D = null
var _icons: MultiMeshInstance3D = null
## Each instrument's place on the frame, kept here because a headless renderer
## does not store multimesh transforms for reading back; likewise its pieces.
var _places: Array[Transform3D] = []
var _drawn: Array[Array] = []
var _first_piece: Array[int] = []
var _icon_areas: Array[Rect2] = []


func _init(list: Array[CockpitInstrument] = [], gauge_look: ConsoleGaugeLook = null) -> void:
	name = NODE_NAME
	instruments = list
	look = gauge_look if gauge_look != null else ConsoleGaugeLook.load_file()
	_build()


## The gauges child of `frame`, or null when its file declares no instruments
## or there is no frame.
static func of_frame(frame: Node3D) -> ConsoleGauges:
	return frame.get_node_or_null(NODE_NAME) as ConsoleGauges if frame != null else null


## Shows `gauges` on the instruments of `frame`'s console, if it has any.
static func feed(frame: Node3D, gauges: ShipGauges, delta: float) -> void:
	var console: ConsoleGauges = of_frame(frame)
	if console != null and gauges != null:
		console.show_gauges(gauges, delta)


## Draws this frame's `gauges`. Nothing here runs on time, so `_delta` is unused.
## A shape is laid out again only when its value changed: the pieces follow
## the value alone, and their multimesh writes cost every frame (#2324).
func show_gauges(gauges: ShipGauges, _delta: float) -> void:
	updates += 1
	for index: int in instruments.size():
		var instrument: CockpitInstrument = instruments[index]
		var value: float = instrument.fill(gauges.value(instrument.gauge))
		var changed: bool = value != shown.get(instrument.id, -1.0)
		shown[instrument.id] = value
		if style_of(index).state_of(value) != ConsoleGaugeStyle.NORMAL:
			low_frames[instrument.id] = low_frames.get(instrument.id, 0) + 1
		if changed:
			_draw_shape(index, value)
			shape_draws += 1


## The style instrument `index` is drawn in.
func style_of(index: int) -> ConsoleGaugeStyle:
	return look.style_for(instruments[index].gauge)


## The state (`ConsoleGaugeStyle.NORMAL`, `LOW` or `EMPTY`) instrument `id`
## shows now.
func state_shown(id: String) -> String:
	var index: int = instruments.find(instrument_named(id))
	if index < 0:
		return ConsoleGaugeStyle.NORMAL
	return style_of(index).state_of(shown.get(id, 1.0))


## Whether instrument `id` shows its low or empty state now.
func is_low_shown(id: String) -> bool:
	return state_shown(id) != ConsoleGaugeStyle.NORMAL


## The instrument with `id`, or null.
func instrument_named(id: String) -> CockpitInstrument:
	for instrument: CockpitInstrument in instruments:
		if instrument.id == id:
			return instrument
	return null


## Where instrument `index`'s face sits, in the frame's space.
func place(index: int) -> Transform3D:
	return _places[index]


## The pieces instrument `index` is drawn from now (`ConsoleGaugeShapes`).
func drawn(index: int) -> Array[Dictionary]:
	var found: Array[Dictionary] = []
	found.assign(_drawn[index])
	return found


## The box instrument `index`'s icon takes in its face, metres, centred.
func icon_area(index: int) -> Rect2:
	return _icon_areas[index]


func _build() -> void:
	if instruments.is_empty():
		return
	var total: int = 0
	var icon_total: int = 0
	for index: int in instruments.size():
		var instrument: CockpitInstrument = instruments[index]
		_places.append(Transform3D(CockpitGeometry.facing_basis(instrument.yaw_deg, instrument.pitch_deg),
			CockpitGeometry.direction(instrument.yaw_deg, instrument.pitch_deg) * instrument.distance_m))
		_first_piece.append(total)
		total += ConsoleGaugeShapes.count(style_of(index))
		icon_total += style_of(index).icon_parts.size()
		_drawn.append([])
		shown[instrument.id] = 1.0
		low_frames[instrument.id] = 0
	var box: BoxMesh = BoxMesh.new()
	box.size = Vector3.ONE
	_bezels = _multimesh("Bezels", box, false, instruments.size())
	var quad: QuadMesh = QuadMesh.new()
	quad.size = Vector2.ONE
	_pieces = _multimesh("Pieces", quad, true, total)
	_icons = _multimesh("Icons", quad, true, icon_total)
	var icon_at: int = 0
	for index: int in instruments.size():
		var instrument: CockpitInstrument = instruments[index]
		var face: Vector3 = Vector3(instrument.size_m.x, instrument.size_m.y, BEZEL_DEPTH_M)
		_bezels.multimesh.set_instance_transform(index,
			_places[index] * Transform3D(Basis.from_scale(face), Vector3(0.0, 0.0, -BEZEL_DEPTH_M * 0.5)))
		_draw_shape(index, 1.0)
		icon_at = _add_heading(instrument, index, icon_at)


func _draw_shape(index: int, value: float) -> void:
	var found: Array[Dictionary] = ConsoleGaugeShapes.pieces(style_of(index), shape_area(instruments[index]), value)
	_drawn[index] = found
	for k: int in found.size():
		var piece: Dictionary = found[k]
		var at: int = _first_piece[index] + k
		_pieces.multimesh.set_instance_transform(at, _places[index] * _flat(piece["at"], piece["size"], piece["turn"]))
		_pieces.multimesh.set_instance_color(at, piece["color"])


## The icon and the caption side by side, centred together on the face.
## Returns the next free icon instance.
func _add_heading(instrument: CockpitInstrument, index: int, icon_at: int) -> int:
	var style: ConsoleGaugeStyle = style_of(index)
	var side: float = instrument.size_m.y * ICON_SHARE
	var y: float = instrument.size_m.y * LABEL_Y_SHARE
	var text_width: float = 0.0
	if instrument.label != "":
		text_width = ThemeDB.fallback_font.get_string_size(instrument.label, HORIZONTAL_ALIGNMENT_LEFT, -1,
			LABEL_FONT).x * StatusPanel.PIXEL_SIZE
	var group: float = side + (ICON_GAP_M + text_width if text_width > 0.0 else 0.0)
	var icon_x: float = -group * 0.5 + side * 0.5
	_icon_areas.append(Rect2(Vector2(icon_x, y), Vector2(side, side)))
	for k: int in style.icon_parts.size():
		var part: Rect2 = style.icon_parts[k]
		_icons.multimesh.set_instance_transform(icon_at + k, _places[index] * _flat(
			Vector2(icon_x, y) + part.position * side, part.size * side, deg_to_rad(style.icon_turns[k])))
		_icons.multimesh.set_instance_color(icon_at + k, style.color)
	if text_width > 0.0:
		_add_label(instrument, index, Vector2(group * 0.5 - text_width * 0.5, y))
	return icon_at + style.icon_parts.size()


func _multimesh(part_name: String, mesh: Mesh, colored: bool, count: int) -> MultiMeshInstance3D:
	var multimesh: MultiMesh = MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_3D
	multimesh.use_colors = colored
	multimesh.mesh = mesh
	multimesh.instance_count = count
	var node: MultiMeshInstance3D = MultiMeshInstance3D.new()
	node.name = part_name
	node.multimesh = multimesh
	node.material_override = _material(BEZEL_COLOR if not colored else Color.WHITE, colored)
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(node)
	return node


func _add_label(instrument: CockpitInstrument, index: int, at: Vector2) -> void:
	var label: Label3D = Label3D.new()
	label.name = "Label_%s" % instrument.id
	label.text = instrument.label
	label.font_size = LABEL_FONT
	label.pixel_size = StatusPanel.PIXEL_SIZE
	label.outline_size = 0
	label.shaded = false
	label.double_sided = false
	label.modulate = LABEL_COLOR
	label.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	label.transform = _places[index] * Transform3D(Basis.IDENTITY, Vector3(at.x, at.y, FILL_LIFT_M))
	add_child(label)
