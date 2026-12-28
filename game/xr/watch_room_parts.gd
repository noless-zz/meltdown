class_name WatchRoomParts
extends RefCounted

## Makes and fades the boxes and words of the control room (#3197, CMF-3,
## GFX-6). They draw as the end screens' room does (`EndScreenScene`): unshaded,
## over the fade quad, without the depth test, on alpha materials, so one
## opacity brings the whole room up out of the dark.
##
## Without the depth test the sort alone decides what covers what. The screen
## fills so much of the view that a turned head can put its middle farther off
## than a wall's, so every part has a `Layer` whose `sorting_offset` outweighs
## the room's size. The layers all sort behind an offset of 0, so the pilot's
## own hands (`HandsOverFade`) stay in front.

const RENDER_PRIORITY: int = Material.RENDER_PRIORITY_MAX
## Back to front. The floor and roof run on under the walls and the end walls
## behind the side walls, so no crack shows the mine where they meet.
enum Layer { FLOOR, ENDS, SIDES, PROPS, BOARDS, FACES, FILLS, WORDS }
## Farther apart than any two parts of a room can be from the eye (`WatchRoomLook`).
const LAYER_STEP_M: float = 20.0

## The parent everything is added to.
var root: Node3D
var boxes: Array[MeshInstance3D] = []
var labels: Array[Label3D] = []

var _materials: Array[StandardMaterial3D] = []
var _opacity: float = 1.0


func _init(p_root: Node3D) -> void:
	root = p_root


## One still box named `part_name` with a material of its own.
func box(part_name: String, size: Vector3, at: Vector3, color: Color, layer: Layer) -> MeshInstance3D:
	var mesh: BoxMesh = BoxMesh.new()
	mesh.size = size
	return _drawn(part_name, mesh, at, color, layer)


## A flat face towards the pilot, its picture the right way up and not mirrored.
func face(part_name: String, size: Vector2, at: Vector3, color: Color, layer: Layer) -> MeshInstance3D:
	var mesh: QuadMesh = QuadMesh.new()
	mesh.size = size
	return _drawn(part_name, mesh, at, color, layer)


func label(label_name: String, at: Vector3, font_size: float, pixel_size: float, color: Color,
		align: HorizontalAlignment) -> Label3D:
	var made: Label3D = Label3D.new()
	made.name = label_name
	made.position = at
	made.pixel_size = pixel_size
	made.font_size = roundi(font_size)
	made.outline_size = 0
	made.shaded = false
	made.double_sided = false
	made.horizontal_alignment = align
	made.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	made.modulate = Color(color, _opacity)
	made.no_depth_test = true
	made.render_priority = RENDER_PRIORITY
	_add(made, Layer.WORDS)
	labels.append(made)
	return made


## Sets every part to `opacity`; does nothing while it stays the same.
func fade(opacity: float) -> void:
	if opacity == _opacity:
		return
	_opacity = opacity
	for material: StandardMaterial3D in _materials:
		material.albedo_color.a = opacity
	for each: Label3D in labels:
		each.modulate.a = opacity


func opacity() -> float:
	return _opacity


## Writes `text` on `on`, hidden when empty. Label3D lays its glyphs out anew on
## every assignment, so the same words are not written twice.
static func write(on: Label3D, text: String) -> void:
	on.visible = text != ""
	if on.text != text:
		on.text = text


func _drawn(part_name: String, mesh: Mesh, at: Vector3, color: Color, layer: Layer) -> MeshInstance3D:
	var material: StandardMaterial3D = StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.no_depth_test = true
	material.render_priority = RENDER_PRIORITY
	material.albedo_color = Color(color, _opacity)
	_materials.append(material)
	var made: MeshInstance3D = MeshInstance3D.new()
	# Numbered, so a second part of the same name keeps a readable one.
	made.name = "%s%d" % [part_name, boxes.size()]
	made.mesh = mesh
	made.material_override = material
	made.position = at
	_add(made, layer)
	boxes.append(made)
	return made


func _add(made: GeometryInstance3D, layer: Layer) -> void:
	made.sorting_offset = -LAYER_STEP_M * (Layer.size() - layer)
	made.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(made)
