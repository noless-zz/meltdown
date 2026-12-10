class_name HubCraftSheets
extends RefCounted

## The crafting moment's flat sheets and easing (#1402, #1568, CRF-3), split
## from `HubCraftMoment` to keep that file short before element effects
## (LOT-3) grow the moment (#2071). These helpers hold no state: they make
## the plate's and glows' meshes and materials once, and scale a node's parts.
## Presentation only; they read and write no simulation state (MP-2).

## Under this an icon or frame is hidden rather than scaled to nothing.
const TINY: float = 0.001


## Shows `part` at `size` of its rest size, hidden when it is about nothing.
static func set_scale(part: Node3D, size: float) -> void:
	if part == null:
		return
	part.visible = size > TINY
	if part.visible:
		part.scale = Vector3.ONE * size


static func eased(share: float) -> float:
	return smoothstep(0.0, 1.0, clampf(share, 0.0, 1.0))


static func square_mesh(side: float) -> Mesh:
	var quad: QuadMesh = QuadMesh.new()
	quad.size = Vector2(side, side)
	return quad


static func disc_mesh(across: float) -> Mesh:
	var disc: CylinderMesh = CylinderMesh.new()
	disc.top_radius = across * 0.5
	disc.bottom_radius = across * 0.5
	disc.height = HubIcon.THICK_M
	disc.radial_segments = HubIcon.SEGMENTS
	disc.rings = 1
	return disc


## A see-through unshaded material, so a sheet's opacity can change alone.
static func flat_material(color: Color) -> StandardMaterial3D:
	var material: StandardMaterial3D = StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.albedo_color = Color(color, 0.0)
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	return material


## A hidden sheet of `mesh` (one metre across, scaled to size) in `material`,
## drawn on `layers`; the caller adds it to the tree.
static func flat_mesh(part_name: String, mesh: Mesh, material: StandardMaterial3D, layers: int) -> MeshInstance3D:
	var instance: MeshInstance3D = MeshInstance3D.new()
	instance.name = part_name
	instance.mesh = mesh
	instance.material_override = material
	instance.layers = layers
	instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	instance.visible = false
	if mesh is CylinderMesh:
		instance.rotation.x = PI * 0.5  # A cylinder stands on Y; laid on Z it faces the pilot.
	return instance
