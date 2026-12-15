class_name RobotViewPool
extends Node3D

## The pooled robot nodes `RobotView` draws with, and their per-robot
## materials: one body, eye and thruster material each, so a robot's flash or
## glow never changes another's. A file of its own (#2145) so `robot_view.gd`
## keeps room for the rest of the robot types (CMB-3); `RobotView` extends it,
## so every name here still answers through `RobotView`.

const MESH_PREFIX: String = "Robot"

## Pooled robot nodes, each carrying the pose and its type's merged mesh,
## with this robot's materials on the surfaces (`_node_roles`).
var _nodes: Array[MeshInstance3D] = []
var _node_roles: Array[Array] = []
var _node_ids: Array[String] = []
var _body_materials: Array[ShaderMaterial] = []
var _eye_materials: Array[StandardMaterial3D] = []
var _thruster_materials: Array[StandardMaterial3D] = []
## Per node, the transform last written and the paint last applied (flash,
## brightness, wind-up, eye; then thrust), so a frame writes only what changed
## (#2411). NAN never equals itself, so a fresh or rebuilt node always paints.
var _posed: Array[Transform3D] = []
var _painted: Array[Vector4] = []
var _thrusted: PackedFloat32Array = PackedFloat32Array()


## Number of robot nodes in the pool, shown or hidden.
func node_count() -> int:
	return _nodes.size()


## The pooled robot node at `index`, for tests. Its mesh holds the body and parts.
func node(index: int) -> MeshInstance3D:
	return _nodes[index]


## The material role of each surface of node `index`'s mesh (`RobotPartsMesh.ROLES`).
func surface_roles(index: int) -> Array[String]:
	var roles: Array[String] = []
	roles.assign(_node_roles[index])
	return roles


## The thruster material of the robot node at `index`, for tests.
func thruster_material(index: int) -> StandardMaterial3D:
	return _thruster_materials[index]


## The body material of the robot node at `index`, for tests; see `RobotSkin`.
func body_material(index: int) -> ShaderMaterial:
	return _body_materials[index]


func _add_node() -> void:
	var instance: MeshInstance3D = MeshInstance3D.new()
	instance.name = "%s%d" % [MESH_PREFIX, _nodes.size()]
	instance.visible = false
	instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(instance)
	_nodes.append(instance)
	_node_ids.append("")
	_node_roles.append([])
	_posed.append(instance.transform)
	_painted.append(Vector4(NAN, NAN, NAN, NAN))
	_thrusted.append(NAN)
	var body: ShaderMaterial = RobotSkin.make_material()
	# The pack in use dresses the body's metal, on this material: no new
	# material or draw per robot (#1984, PRF-4).
	Skins.dress(body, Skins.ROBOTS_TARGET)
	_body_materials.append(body)
	var eye: StandardMaterial3D = StandardMaterial3D.new()
	eye.emission_enabled = true
	_eye_materials.append(eye)
	_thruster_materials.append(RobotFinish.make_thruster_material())
