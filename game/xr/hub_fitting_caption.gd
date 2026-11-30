class_name HubFittingCaption
extends Node3D

## The words beside the selected slot on the Fitting Bay's filled picture
## (#1555, CRW-2): the part's name and, under it, one line of its numbers, on a
## plate in the screen's colour so they read at the screens' contrast wherever
## the plate lands on the ship. The plate has an edge in the colour of the
## selected slot's ring, so the two read as one thing even where the nearest
## free place is a little way off. Letters are the screens' row size
## (`row_font_size`), so they keep #1359's limits and the existing
## `hub_screens` measurement covers them. Made once; a new caption changes the
## words and moves the plate, nothing is made again.

const NODE_NAME: String = "Caption"
## In front of every icon part (`HubIcon.LAYER_STEP_M` apart from 0.0025 m).
const EDGE_Z_M: float = 0.0085
const PLATE_Z_M: float = 0.009
const EDGE_M: float = 0.0015
const TEXT_Z_M: float = 0.010
const LINES: int = 2

var _screen: Dictionary
var _plate: MeshInstance3D
var _edge: MeshInstance3D
var _labels: Array[Label3D] = []


func _init(screen: Dictionary, layers: int) -> void:
	name = NODE_NAME
	_screen = screen
	visible = false
	_edge = _flat("Edge", screen["frame_color"], layers)
	_plate = _flat("Plate", screen["screen_color"], layers)
	for i: int in LINES:
		var label: Label3D = Label3D.new()
		label.name = "Line%d" % i
		label.pixel_size = float(screen["pixel_size"])
		label.font_size = int(screen["row_font_size"])
		label.outline_size = 0
		label.shaded = false
		label.double_sided = false
		label.modulate = screen["title_color"] if i == 0 else screen["text_color"]
		label.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		label.layers = layers
		add_child(label)
		_labels.append(label)


## The plate's size for `lines` (at most `LINES`) with `pad` metres round them.
func size_of(lines: Array[String], pad: float) -> Vector2:
	var widest: float = 0.0
	for line: String in lines:
		widest = maxf(widest, ThemeDB.fallback_font.get_string_size(line, HORIZONTAL_ALIGNMENT_LEFT, -1,
			int(_screen["row_font_size"])).x * float(_screen["pixel_size"]))
	return Vector2(widest, line_m() * mini(lines.size(), LINES)) + Vector2.ONE * pad * 2.0


## Shows `lines` on a plate of `size` metres with its middle at `middle`.
func show_lines(lines: Array[String], middle: Vector2, size: Vector2) -> void:
	visible = true
	position = Vector3(middle.x, middle.y, 0.0)
	_plate.position = Vector3(0.0, 0.0, PLATE_Z_M)
	_plate.scale = Vector3(size.x - EDGE_M * 2.0, size.y - EDGE_M * 2.0, 1.0)
	_edge.position = Vector3(0.0, 0.0, EDGE_Z_M)
	_edge.scale = Vector3(size.x, size.y, 1.0)
	var count: int = mini(lines.size(), LINES)
	for i: int in LINES:
		_labels[i].visible = i < count
		if i >= count:
			continue
		if _labels[i].text != lines[i]:
			_labels[i].text = lines[i]  # Label3D rebuilds its glyphs on every assignment.
		_labels[i].position = Vector3(0.0, (float(count - 1) * 0.5 - float(i)) * line_m(), TEXT_Z_M)


## The lines shown, top first.
func lines() -> Array[String]:
	var shown: Array[String] = []
	for label: Label3D in _labels:
		if visible and label.visible:
			shown.append(label.text)
	return shown


## The plate with its edge on the face: its rectangle in the view's metres.
func plate() -> Rect2:
	var size: Vector2 = Vector2(_edge.scale.x, _edge.scale.y)
	return Rect2(Vector2(position.x, position.y) - size * 0.5, size)


## One line of the caption's font, in metres.
func line_m() -> float:
	return ThemeDB.fallback_font.get_height(int(_screen["row_font_size"])) * float(_screen["pixel_size"])


## A capital letter's height in the caption, in metres.
func cap_m() -> float:
	return HubScreenMeasure.cap_height_m(float(_screen["row_font_size"]), float(_screen["pixel_size"]),
		float(_screen["cap_height_ratio"]))


## A one metre square in `color`, unshaded like the screen's face; scaled to each caption.
func _flat(part_name: String, color: Color, layers: int) -> MeshInstance3D:
	var made: StandardMaterial3D = StandardMaterial3D.new()
	made.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	made.albedo_color = color
	var instance: MeshInstance3D = MeshInstance3D.new()
	instance.name = part_name
	instance.mesh = QuadMesh.new()
	instance.material_override = made
	instance.layers = layers
	instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(instance)
	return instance
