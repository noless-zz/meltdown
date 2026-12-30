class_name BasePilot
extends MeshInstance3D

## One teammate in a home base (#3298; MP-10, CRW-2, CMF-8): the drawn head and
## hands glide to each new pose over the time to the next one, from where they are
## drawn, so a pose that comes early or late makes no jump. A pose further off than
## a walk goes in that time is a hop: the pilot fades out where he was and in where
## he is, as one does who comes or goes. Close to the own eye he fades by distance.
##
## The body turns after the head only once that is turned further than
## `body_turn_deg`. The node stands on the floor under the neck, so its box is one
## size. It has no collision and takes no aim, so it stands in nobody's way.
## Presentation only (MP-2, ARC-3).

const PARTS: int = 3  ## The head, the left hand and the right hand.
## Round the node: a pilot's reach with raised arms.
const BOX: AABB = AABB(Vector3(-1.4, -0.3, -1.4), Vector3(2.8, 3.0, 2.8))

## The lobby id of who is drawn, 0 while nobody is.
var id: int = 0
var number: int = 0
## The head, left and right hand as drawn, in the room's space.
var drawn: Array[Transform3D] = []
var body_yaw: float = 0.0
## How far he has come in, 0 to 1, and how much of that the own eye's distance leaves.
var shown: float = 0.0
var near_share: float = 1.0

var _look: BasePilotLook
var _solid: ShaderMaterial
var _fading: ShaderMaterial
## The pose last given, and where the glide to it began.
var _to: Array[Transform3D] = []
var _from: Array[Transform3D] = []
var _gliding: float = 0.0
var _hopping: bool = false


func _init(look: BasePilotLook, p_mesh: Mesh, layer_bit: int) -> void:
	_look = look
	mesh = p_mesh
	layers = layer_bit
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF  # GFX-4: headlight shadows only.
	custom_aabb = BOX
	_solid = BasePilotMesh.material(look, false)
	_fading = BasePilotMesh.material(look, true)
	material_override = _fading
	visible = false


## Draws pilot `p_id`, who has `p_number`, from nothing.
func take(p_id: int, p_number: int) -> void:
	free_up()
	id = p_id
	show_number(p_number)


## The place in the lobby can change when a teammate before him leaves.
func show_number(p_number: int) -> void:
	if p_number == number:
		return
	number = p_number
	BasePilotMesh.paint(_solid, _look, number)
	BasePilotMesh.paint(_fading, _look, number)


## Draws nobody, at once.
func free_up() -> void:
	id = 0
	shown = 0.0
	visible = false
	_hopping = false
	drawn.clear()
	_to.clear()


## One frame of `seconds` with his newest `pose` (`PARTS` places), empty when he is
## gone, seen from `eye` with the floor at `floor_y`, all in the room's space.
func follow(pose: Array[Transform3D], eye: Vector3, floor_y: float, seconds: float) -> void:
	if drawn.is_empty():
		if pose.is_empty():
			free_up()
			return
		_stand(pose)
	elif not pose.is_empty() and pose != _to:
		_hopping = _hopping or pose[0].origin.distance_to(drawn[0].origin) > _look.times["hop_m"]
		_to = pose.duplicate()
		_from = drawn.duplicate()
		_gliding = 0.0
	var leaves: bool = _hopping or pose.is_empty()
	shown = clampf(shown + seconds / _look.times["fade_s"] * (-1.0 if leaves else 1.0), 0.0, 1.0)
	if leaves and shown <= 0.0:
		if pose.is_empty():
			free_up()
			return
		_stand(pose)
	elif not leaves:
		_glide(seconds)
	_draw(eye, floor_y)


func opacity() -> float:
	return shown * near_share if visible else 0.0


## Puts him at `pose` at once, seen by nobody.
func _stand(pose: Array[Transform3D]) -> void:
	_to = pose.duplicate()
	_from = pose.duplicate()
	drawn = pose.duplicate()
	_gliding = _look.times["blend_s"]
	_hopping = false
	body_yaw = BasePilotPose.yaw_of(pose[0].basis)


func _glide(seconds: float) -> void:
	_gliding = minf(_gliding + seconds, _look.times["blend_s"])
	var share: float = _gliding / _look.times["blend_s"]
	for part: int in PARTS:
		drawn[part] = _from[part].interpolate_with(_to[part], share)
	var off: float = wrapf(BasePilotPose.yaw_of(drawn[0].basis) - body_yaw, -PI, PI)
	var free: float = deg_to_rad(_look.times["body_turn_deg"])
	body_yaw = wrapf(body_yaw + off - clampf(off, -free, free), -PI, PI)


func _draw(eye: Vector3, floor_y: float) -> void:
	var bones: Array[Transform3D] = BasePilotPose.bones(_look, drawn[0], drawn[1], drawn[2], body_yaw, floor_y)
	near_share = clampf(inverse_lerp(_look.times["near_gone_m"], _look.times["near_full_m"], _apart(bones, eye)), 0.0, 1.0)
	var seen: float = shown * near_share
	visible = seen > 0.0
	if not visible:
		return
	var neck: Vector3 = bones[BasePilotPose.TORSO].origin
	position = Vector3(neck.x, floor_y, neck.z)
	var rows: PackedVector4Array = PackedVector4Array()
	for bone: Transform3D in bones:
		var at: Vector3 = bone.origin - position
		rows.append(Vector4(bone.basis.x.x, bone.basis.y.x, bone.basis.z.x, at.x))
		rows.append(Vector4(bone.basis.x.y, bone.basis.y.y, bone.basis.z.y, at.y))
		rows.append(Vector4(bone.basis.x.z, bone.basis.y.z, bone.basis.z.z, at.z))
	var worn: ShaderMaterial = _solid if seen >= 1.0 else _fading
	worn.set_shader_parameter("bones", rows)
	if worn == _fading:
		worn.set_shader_parameter("opacity", seen)
	if material_override != worn:
		material_override = worn


## From `eye` to the nearest of the head and the line down the torso.
func _apart(bones: Array[Transform3D], eye: Vector3) -> float:
	var neck: Vector3 = bones[BasePilotPose.TORSO].origin
	var down: Vector3 = Geometry3D.get_closest_point_to_segment(eye, neck, neck + Vector3.DOWN * _look.lengths["torso_m"])
	return minf(eye.distance_to(bones[BasePilotPose.HEAD].origin), eye.distance_to(down))
