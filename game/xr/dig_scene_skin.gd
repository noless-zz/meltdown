class_name DigSceneSkin
extends RefCounted

## The home base's wall and floor pictures on the rooms the pilot sees between
## flights (#2659, part of #1945; SKN-1, SKN-2, SKN-6): the carrier's hangar the
## dig and the dock share (`DigSceneHangar`) and the end screens' room
## (`EndScreenScene`), so the way to the base looks like the base. Walls and
## roofs take `base_walls`, floors `base_floor`, as the hangar behind the exit
## iris does (#2658), with no slot or texture of their own. Lamps, frames,
## gauges, signs and banners are never handed here and stay the game's.
##
## Each box keeps the plain material it was built with, and that is what it is
## drawn with under `default` or a pack without those pictures, so nothing
## changes there. Beside it stands one of `dig_scene_skin.gdshader`, made with
## the scene and kept dressed by `Skins`; `show` picks between the two. Both
## draw the same box once, so a pack costs no draw call, and nothing is loaded
## while a scene plays (PRF-7). It reads no simulation state (ARC-3).

const SHADER: Shader = preload("res://xr/dig_scene_skin.gdshader")
## The shader's names for the pictures start with this.
const PREFIX: String = "skin"
## The pictures an unshaded surface has a use for.
const KINDS: Array[String] = ["albedo", "emission"]
const TARGETS: Array[String] = [Skins.BASE_WALLS_TARGET, Skins.BASE_FLOOR_TARGET]

var _pieces: Array[MeshInstance3D] = []
var _targets: Array[String] = []
var _plain: Array[Material] = []
var _dressed: Array[ShaderMaterial] = []
## Which targets have a picture as last shown, and at what opacity.
var _worn: Dictionary[String, bool] = {}
var _opacity: float = 1.0


## Takes on `piece`, a box built with its plain material, as a surface of
## `target` in the room whose middle is `middle` in the piece's parent's space.
## A white picture is drawn `light` bright.
func add(piece: MeshInstance3D, target: String, middle: Vector3, light: float) -> void:
	var plain: StandardMaterial3D = piece.material_override as StandardMaterial3D
	var material: ShaderMaterial = ShaderMaterial.new()
	material.shader = SHADER
	material.render_priority = plain.render_priority
	material.set_shader_parameter("own_color", Color(plain.albedo_color, 1.0))
	material.set_shader_parameter("from_middle", piece.position - middle)
	material.set_shader_parameter("light", light)
	material.set_shader_parameter("opacity", _opacity)
	Skins.dress_pictures(material, target, PREFIX, KINDS)
	_pieces.append(piece)
	_targets.append(target)
	_plain.append(plain)
	_dressed.append(material)


## Draws every box in the pack in use, at `opacity`. Called each frame a scene
## shows; it does nothing unless the pack or the opacity changed.
func show(opacity: float = 1.0) -> void:
	var worn: Dictionary[String, bool] = {}
	for target: String in TARGETS:
		worn[target] = has_picture(target)
	if opacity != _opacity:
		_opacity = opacity
		for material: ShaderMaterial in _dressed:
			material.set_shader_parameter("opacity", opacity)
	if worn == _worn:
		return
	_worn = worn
	for i: int in _pieces.size():
		_pieces[i].material_override = _dressed[i] if worn[_targets[i]] else _plain[i]


## Whether the pack in use gives `target` a picture these rooms can show.
static func has_picture(target: String) -> bool:
	return KINDS.any(func(kind: String) -> bool: return Skins.texture("%s.%s" % [target, kind]) != null)


## The colour `piece` has without a pack, whatever it wears now.
static func own_color(piece: MeshInstance3D) -> Color:
	var dressed: ShaderMaterial = piece.material_override as ShaderMaterial
	if dressed != null:
		return dressed.get_shader_parameter("own_color")
	return (piece.material_override as StandardMaterial3D).albedo_color


## The picture's (u, v) in metres at `point`, counted from the room's middle, on
## a face of inward normal `normal`: the home base's rule (`SkinFaceUV`), turned
## so the picture stands upright for the pilot, who faces -Z. The shader's rule
## in GDScript; change both together.
static func uv(point: Vector3, normal: Vector3) -> Vector2:
	var turn: Vector3 = Vector3.ONE if normal.y < -0.5 else Vector3(-1.0, 1.0, -1.0)
	return SkinFaceUV.uv(point * turn, normal * turn)
