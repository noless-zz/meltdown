class_name VoiceSign
extends Node3D

## The small microphone a co-op pilot sees while their voice goes out (#3271, MP-9),
## low and to the right of the view, across from the red remark dot (`RemarkMark`).
## Bars beside it move with the voice; a stroke through it and a few words say that
## nothing goes out, or that the microphone hears nothing. Like the dot it hangs under
## the camera, moves nothing else (CMF-8), reads the same on every preset, and is drawn
## in the mine, the control room and the base's room and over every screen there.
## What it says is `VoiceSignState`'s, how it looks `VoiceSignLook`'s. View only (ARC-3).

const NODE_NAME: String = "VoiceSign"
const LAYERS: int = RemarkMark.LAYERS
const RENDER_PRIORITY: int = RemarkMark.RENDER_PRIORITY
## Over the screens, as the dot is, and under the dot itself.
const SORTING_OFFSET: float = RemarkMark.SORTING_OFFSET - 100.0
## The microphone's parts as shares of its height: x, y of the middle, width, height.
const HEAD: Rect2 = Rect2(0.0, 0.18, 0.36, 0.64)
const STEM: Rect2 = Rect2(0.0, -0.34, 0.08, 0.2)
const FOOT: Rect2 = Rect2(0.0, -0.46, 0.4, 0.08)
const CRADLE_RADIUS: float = 0.3
const CRADLE_WIDTH: float = 0.07
const STROKE_WIDTH: float = 0.1
const ARC_STEPS: int = 10
## The bars' heights when full, as shares of the microphone's.
const BARS: Array[float] = [0.5, 1.0, 0.7]
const BAR_WIDTH: float = 0.12
const BAR_STEP: float = 0.2

var look: VoiceSignLook
var microphone: MeshInstance3D = null
var stroke: MeshInstance3D = null
var bars: MeshInstance3D = null
var label: Label3D = Label3D.new()

var _material: StandardMaterial3D = StandardMaterial3D.new()


func _init(p_look: VoiceSignLook) -> void:
	look = p_look
	name = NODE_NAME
	position = look.position
	visible = false
	_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_material.no_depth_test = true  # Never hidden behind the cockpit.
	_material.cull_mode = BaseMaterial3D.CULL_DISABLED
	_material.render_priority = RENDER_PRIORITY
	var tall: float = look.number("microphone_height_m")
	microphone = _part(_microphone_mesh(tall))
	stroke = _part(_stroke_mesh(tall))
	bars = _part(_bars_mesh(tall))
	bars.position = Vector3(look.number("level_offset_m"), -tall * 0.5, 0.0)
	_add_label()


## A hidden sign under `camera`, or null without one.
static func hang_under(camera: Node3D, p_look: VoiceSignLook) -> VoiceSign:
	if camera == null:
		return null
	var sign: VoiceSign = VoiceSign.new(p_look)
	camera.add_child(sign)
	return sign


## Shows `told`, or hides the sign.
func show_state(told: VoiceSignState) -> void:
	visible = told.state != VoiceSignState.HIDDEN
	if not visible:
		return
	var color: Color = look.color(told.state)
	if _material.albedo_color != color:
		_material.albedo_color = color
		label.modulate = color
	stroke.visible = told.state == VoiceSignState.NOT_SENDING
	bars.visible = not stroke.visible
	bars.scale.y = lerpf(look.number("level_least"), 1.0, told.level)
	var words: String = str(look.words.get(told.words, ""))
	if label.text != words:
		label.text = words
	label.visible = words != ""
	label.position.x = look.number("words_offset_m" if bars.visible else "level_offset_m")


func _part(mesh: Mesh) -> MeshInstance3D:
	var part: MeshInstance3D = MeshInstance3D.new()
	part.mesh = mesh
	part.material_override = _material
	_draw_last(part)
	return part


func _add_label() -> void:
	label.font_size = int(look.number("font_size"))
	label.pixel_size = look.number("pixel_size")
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	label.outline_modulate = Color(0.0, 0.0, 0.0, 0.85)
	label.outline_size = 8
	label.outline_render_priority = RENDER_PRIORITY - 1
	label.render_priority = RENDER_PRIORITY
	label.no_depth_test = true
	label.shaded = false
	_draw_last(label)


func _draw_last(part: GeometryInstance3D) -> void:
	part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	part.layers = LAYERS
	part.sorting_offset = SORTING_OFFSET
	add_child(part)


## The head as a rounded bar, in a cradle on a stem and a foot.
static func _microphone_mesh(tall: float) -> Mesh:
	var tool: SurfaceTool = SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	var round_by: float = HEAD.size.x * 0.5
	var straight: float = HEAD.size.y * 0.5 - round_by
	_box(tool, tall, Rect2(HEAD.position, Vector2(HEAD.size.x, straight * 2.0)))
	for step: int in ARC_STEPS:
		var from: Vector2 = Vector2.from_angle(PI * step / ARC_STEPS) * round_by
		var to: Vector2 = Vector2.from_angle(PI * (step + 1) / ARC_STEPS) * round_by
		var top: Vector2 = HEAD.position + Vector2(0.0, straight)
		_triangle(tool, tall, top, top + from, top + to)
		var bottom: Vector2 = HEAD.position - Vector2(0.0, straight)
		_triangle(tool, tall, bottom, bottom - from, bottom - to)
		var middle: Vector2 = bottom + Vector2(0.0, CRADLE_WIDTH)
		var inner: float = (CRADLE_RADIUS - CRADLE_WIDTH) / round_by
		var outer: float = CRADLE_RADIUS / round_by
		_triangle(tool, tall, middle - from * inner, middle - from * outer, middle - to * outer)
		_triangle(tool, tall, middle - from * inner, middle - to * outer, middle - to * inner)
	_box(tool, tall, STEM)
	_box(tool, tall, FOOT)
	return tool.commit()


## From corner to corner of the microphone.
static func _stroke_mesh(tall: float) -> Mesh:
	var tool: SurfaceTool = SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	var from: Vector2 = Vector2(-0.42, -0.42)
	var to: Vector2 = Vector2(0.42, 0.5)
	var side: Vector2 = (to - from).orthogonal().normalized() * STROKE_WIDTH * 0.5
	_triangle(tool, tall, from - side, from + side, to + side)
	_triangle(tool, tall, from - side, to + side, to - side)
	return tool.commit()


## Bars that stand on the origin, so a scale in height keeps their feet still.
static func _bars_mesh(tall: float) -> Mesh:
	var tool: SurfaceTool = SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	for index: int in BARS.size():
		_box(tool, tall, Rect2(Vector2(index * BAR_STEP, BARS[index] * 0.5), Vector2(BAR_WIDTH, BARS[index])))
	return tool.commit()


## A box of `size` around `position`, both shares of `tall`.
static func _box(tool: SurfaceTool, tall: float, box: Rect2) -> void:
	var half: Vector2 = box.size * 0.5
	var across: Vector2 = Vector2(half.x, -half.y)
	_triangle(tool, tall, box.position - half, box.position + across, box.position + half)
	_triangle(tool, tall, box.position - half, box.position + half, box.position - across)


static func _triangle(tool: SurfaceTool, tall: float, a: Vector2, b: Vector2, c: Vector2) -> void:
	for point: Vector2 in [a, b, c]:
		tool.add_vertex(Vector3(point.x, point.y, 0.0) * tall)
