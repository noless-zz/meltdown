class_name DropCompareMark
extends Node3D

## Which gun the cockpit's drop pop-up is about (#2547, SLV-1, LOT-4): a ring
## around that gun, turned to face the pilot, and a thin line from the
## pop-up's edge towards it, both in the pop-up's frame colour. The owner: "it's
## not clear which gun the pop-up is related to [...] maybe have on the cockpit
## it float over the gun". One mark only, so any other gun in range has none.
##
## It lives under `DropCompareView` and is placed in that node's coordinates,
## so it needs no scene tree and moves with the cockpit frame. View only: it
## reads where the drop floats and writes nothing back (ARC-3, MP-2).

const NODE_NAME: String = "Mark"
const RING_SEGMENTS: int = 32

var ring: MeshInstance3D = null
var line: MeshInstance3D = null
## Where the ring is centred and where the line starts, in the parent's
## coordinates; tests read them.
var target: Vector3 = Vector3.ZERO
var start: Vector3 = Vector3.ZERO


func _init(look: DropCompareLook) -> void:
	name = NODE_NAME
	var material: StandardMaterial3D = StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.albedo_color = look.colors["frame_color"]
	var torus: TorusMesh = TorusMesh.new()
	var radius: float = look.numbers["mark_radius_m"]
	torus.outer_radius = radius
	torus.inner_radius = maxf(radius - look.numbers["mark_width_m"], radius * 0.5)
	torus.rings = RING_SEGMENTS
	torus.ring_segments = 6
	ring = _part("Ring", torus, material)
	var box: BoxMesh = BoxMesh.new()
	box.size = Vector3(look.numbers["line_width_m"], look.numbers["line_width_m"], 1.0)
	line = _part("Line", box, material)
	visible = false


## Rings the gun at `p_target`, facing `eye`, and draws the line to it from
## `p_start`, all in the parent's coordinates.
func place(p_target: Vector3, eye: Vector3, p_start: Vector3) -> void:
	target = p_target
	start = p_start
	visible = true
	ring.transform = Transform3D(_basis_with_y(eye - target), target)
	var along: Vector3 = target - start
	var length: float = along.length()
	line.visible = length > 0.0
	if length > 0.0:
		var basis: Basis = _basis_with_y(along)
		# The box's long side is its z; turn it onto the line and stretch it.
		line.transform = Transform3D(Basis(basis.x, basis.z, -basis.y).scaled_local(Vector3(1.0, 1.0, length)),
			start + along * 0.5)


func _part(part_name: String, mesh: Mesh, material: Material) -> MeshInstance3D:
	var part: MeshInstance3D = MeshInstance3D.new()
	part.name = part_name
	part.mesh = mesh
	part.material_override = material
	part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(part)
	return part


## An orthonormal basis whose y axis points along `direction`.
static func _basis_with_y(direction: Vector3) -> Basis:
	var y: Vector3 = direction.normalized() if direction.length() > 0.0 else Vector3.UP
	var helper: Vector3 = Vector3.FORWARD if absf(y.dot(Vector3.UP)) > 0.9 else Vector3.UP
	var x: Vector3 = y.cross(helper).normalized()
	return Basis(x, y, x.cross(y))
