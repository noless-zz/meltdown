class_name HubStorySign
extends Node3D

## The small sign beside a miner in the home base's tavern with his story on it
## (#2939; CRW-5, CMF-8): one line-wrapped label on a dark plate, turned to the
## pilot, with a line to the miner whose words they are, its letters the same angle at any distance (`HubStoryLook.text_deg`).
## The base has this one, so only one story shows at a time. It is drawn over
## the crowd, which would hide half the words in a full hall; `HubStoryPlace`
## keeps it off the walls. A child of the room; it never touches the camera.

const NODE_NAME: String = "StorySign"
## Under every panel and menu of the base.
const PLATE_PRIORITY: int = 1
const TEXT_PRIORITY: int = 2
## The label's metres per font pixel before the sign is scaled to its distance.
const PIXEL_M: float = 0.001
## The line to the miner: its width in font sizes, and how much of the way to
## the middle of his chest it goes, so that it ends at his arm.
const POINTER_EM: float = 0.12
const POINTER_REACH: float = 0.7

var look: HubStoryLook = null
## The plate's size in the sign's own metres.
var size_m: Vector2 = Vector2.ZERO

var _label: Label3D = Label3D.new()
var _plate: MeshInstance3D = MeshInstance3D.new()
var _pointer: MeshInstance3D = MeshInstance3D.new()


func _init(p_look: HubStoryLook, layer_bit: int) -> void:
	name = NODE_NAME
	look = p_look
	visible = false
	_flat(_plate, "Plate", look.plate_color, layer_bit)
	_flat(_pointer, "Pointer", look.text_color, layer_bit)
	_label.name = "Words"
	_label.font = ThemeDB.fallback_font
	_label.font_size = int(look.font_size)
	_label.pixel_size = PIXEL_M
	_label.width = look.wrap_em * look.font_size
	_label.autowrap_mode = TextServer.AUTOWRAP_WORD
	_label.modulate = look.text_color
	_label.outline_size = 0
	_label.shaded = false
	_label.double_sided = false
	_label.no_depth_test = true
	_label.render_priority = TEXT_PRIORITY
	_label.layers = layer_bit
	_label.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_label)


## Writes `words` and sizes the plate to them; the sign shows once it is hung.
func say(words: String) -> void:
	if words == _label.text:
		return  # Label3D rebuilds its letters on every assignment.
	_label.text = words
	var drawn: Vector2 = _label.font.get_multiline_string_size(words, HORIZONTAL_ALIGNMENT_CENTER, _label.width,
		_label.font_size, -1, TextServer.BREAK_MANDATORY | TextServer.BREAK_WORD_BOUND)
	size_m = (drawn + Vector2.ONE * 2.0 * look.margin_em * look.font_size) * PIXEL_M
	_plate.scale = Vector3(size_m.x, size_m.y, 1.0)


## The sign's scale at one metre, at which its capitals cover `text_deg`.
func scale_at_a_metre() -> float:
	return 2.0 * tan(deg_to_rad(look.text_deg) * 0.5) / (look.font_size * PIXEL_M * look.cap_height_ratio)


## Half the plate's size in metres when it hangs one metre from the eye.
func half_at_a_metre() -> Vector2:
	return size_m * 0.5 * scale_at_a_metre()


## Shows the sign at `placed` (its parent's space), sized to be read from
## `eye`, its line towards the miner's `chest`.
func hang(placed: Transform3D, eye: Vector3, chest: Vector3) -> void:
	transform = placed.scaled_local(Vector3.ONE * scale_at_a_metre() * eye.distance_to(placed.origin))
	visible = true
	# Where the pilot sees his chest on the sign's own plane.
	var to_sign: Transform3D = transform.affine_inverse()
	var from: Vector3 = to_sign * eye
	var along: Vector3 = to_sign * chest - from
	var seen: Vector3 = from - along * from.z / minf(along.z, -0.001)
	_point_to(Vector2(seen.x, seen.y))


## Draws the line from the plate's edge towards `target` on the sign's plane;
## none when the plate already hangs over him.
func _point_to(target: Vector2) -> void:
	var half: Vector2 = size_m * 0.5
	var edge: float = minf(half.x / maxf(absf(target.x), 0.001), half.y / maxf(absf(target.y), 0.001))
	_pointer.visible = edge < POINTER_REACH
	if not _pointer.visible:
		return
	var start: Vector2 = target * edge
	var end: Vector2 = target * POINTER_REACH
	var middle: Vector2 = (start + end) * 0.5
	_pointer.transform = Transform3D(Basis(Vector3.BACK, (end - start).angle()).scaled_local(
		Vector3(start.distance_to(end), POINTER_EM * look.font_size * PIXEL_M, 1.0)), Vector3(middle.x, middle.y, 0.0))


## The words on the sign while it shows, or "".
func words() -> String:
	return _label.text if visible else ""


func label() -> Label3D:
	return _label


## Makes `part` a one metre square of `color`, unshaded and over the crowd.
func _flat(part: MeshInstance3D, part_name: String, color: Color, layer_bit: int) -> void:
	var paint: StandardMaterial3D = StandardMaterial3D.new()
	paint.albedo_color = color
	paint.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	paint.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA  # Drawn after the crowd, in priority order.
	paint.no_depth_test = true
	paint.render_priority = PLATE_PRIORITY
	part.name = part_name
	part.mesh = QuadMesh.new()
	part.material_override = paint
	part.layers = layer_bit
	part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(part)
