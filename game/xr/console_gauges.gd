class_name ConsoleGauges
extends Node3D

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
## Gap round the shape inside the bezel, metres.
const MARGIN_M: float = 0.006
## The shape's area: its height and centre as shares of the face's height. Its
## top stays where the old bar's was, so the caption's line clears it on the
## nearest cockpit, whose captions look largest (#1684).
const SHAPE_HEIGHT_SHARE: float = 0.34
const SHAPE_Y_SHARE: float = -0.29
## The caption's centre as a share of the face's height.
const LABEL_Y_SHARE: float = 0.2
## The icon's side as a share of the face's height, and the gap to its caption.
const ICON_SHARE: float = 0.3
const ICON_GAP_M: float = 0.0015
## Caption text in the status panel's own size (`StatusPanel.SMALL_FONT`).
const LABEL_FONT: int = 32
## Pieces and icons sit this far in front of the face, metres, so neither
## fights the bezel for depth.
const FILL_LIFT_M: float = 0.002

var instruments: Array[CockpitInstrument] = []
var look: ConsoleGaugeLook = null
## Frames shown since built.
var updates: int = 0
## The value each instrument showed last, by id; 1 before any frame.
var shown: Dictionary[String, float] = {}
## Frames each instrument showed its low or empty state, by id.
var low_frames: Dictionary[String, int] = {}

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
func show_gauges(gauges: ShipGauges, _delta: float) -> void:
	updates += 1
	for index: int in instruments.size():
		var instrument: CockpitInstrument = instruments[index]
		var value: float = instrument.fill(gauges.value(instrument.gauge))
		shown[instrument.id] = value
		if state_shown(instrument.id) != ConsoleGaugeStyle.NORMAL:
			low_frames[instrument.id] = low_frames.get(instrument.id, 0) + 1
		_draw_shape(index, value)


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


## The box an instrument's shape is drawn in, in its face, metres, from its
## lower left corner.
static func shape_area(instrument: CockpitInstrument) -> Rect2:
	var size: Vector2 = Vector2(maxf(instrument.size_m.x - 2.0 * MARGIN_M, 0.001),
		instrument.size_m.y * SHAPE_HEIGHT_SHARE)
	return Rect2(Vector2(-size.x * 0.5, instrument.size_m.y * SHAPE_Y_SHARE - size.y * 0.5), size)


## Angular height, degrees, of a caption's text on `instrument` seen from the eye.
static func label_angle_deg(instrument: CockpitInstrument) -> float:
	var height: float = float(LABEL_FONT) * StatusPanel.PIXEL_SIZE
	return rad_to_deg(2.0 * atan(height * 0.5 / instrument.distance_m))


## WCAG contrast ratio of two colours, 1..21, from their relative luminance.
static func contrast(a: Color, b: Color) -> float:
	var la: float = _luminance(a)
	var lb: float = _luminance(b)
	return (maxf(la, lb) + 0.05) / (minf(la, lb) + 0.05)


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


## A unit quad scaled to `size`, turned `turn` radians anticlockwise and set
## at `at` in the face, lifted off it.
static func _flat(at: Vector2, size: Vector2, turn: float) -> Transform3D:
	var stretch: Vector3 = Vector3(maxf(size.x, 0.0001), maxf(size.y, 0.0001), 1.0)
	return Transform3D(Basis(Vector3.BACK, turn) * Basis.from_scale(stretch), Vector3(at.x, at.y, FILL_LIFT_M))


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


static func _material(albedo: Color, vertex_colors: bool) -> StandardMaterial3D:
	var material: StandardMaterial3D = StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.albedo_color = albedo
	material.vertex_color_use_as_albedo = vertex_colors
	material.vertex_color_is_srgb = vertex_colors  # Instance colours are given like albedo.
	return material


static func _luminance(color: Color) -> float:
	var linear: Color = color.srgb_to_linear()
	return 0.2126 * linear.r + 0.7152 * linear.g + 0.0722 * linear.b
