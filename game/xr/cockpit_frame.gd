class_name CockpitFrame
extends CockpitFrameShapes

## The cockpit frame around the eye point, built from a `CockpitSpec` with
## code-built meshes only: no imported models, no collision (CMF-1, NAM-3).
##
## This node's origin is the eye point and -Z is straight ahead. The frame is
## a shell over the forward half of the view at `frame_distance_m`, solid
## outside the window in the interior colour, with one seamless sheet of
## tinted glass inside it. In front of the shell sit a few large shapes that
## make it read as a ship (#607): a dashboard ledge below the window, a canopy
## pillar on each side and a rim above. Every piece lies outside the window.
## Where those shapes sit is worked out in the base, `CockpitFrameShapes`.
## Each part is one `MultiMeshInstance3D`, one draw call on the headset. Since
## #659 the opaque parts are lit and patterned (`CockpitMaterials`) and the
## frame carries its own dim light, so it shows in a dark mine. Since #1306
## the surfaces are physically based (`CockpitFinish`), the glass reflects
## faintly at its edge, and the file's dash pieces (`CockpitDashPiece`) sit on
## the ledge: boxes in one part, knobs in another. Since #1461 the file's
## instruments are a `ConsoleGauges` child, rebuilt with the frame.
##
## The frame reads only its spec. It never reads or writes simulation state
## (ARC-3, MP-2); a preset change rebuilds it and touches nothing else.

## Every part a frame can build. Shapes with zero size are left out.
const PARTS: Array[String] = ["Solid", "Glass", "Ledge", "Pillars", "Rim", "Dash", "Knobs"]
## The parts that are boxes, or fill their unit box; the others are flat.
const BOX_PARTS: Array[String] = ["Ledge", "Pillars", "Rim", "Dash", "Knobs"]
## Sides of a dash knob or dial: enough for the centre dial, the largest
## round piece, to read round at arm's length (#2373).
const KNOB_SIDES: int = 24

## Instance transforms of each built part, by part name. Kept here because a
## headless renderer does not store multimesh transforms for reading back.
var _transforms: Dictionary[String, Array] = {}
## Which ends of each rib's pieces meet the next (#2660), and each piece's
## taper (#2681), for the same reason.
var _joins: Dictionary[String, Array] = {}
## The glass mesh's points, in this node's space, for the same reason.
var _glass_points: PackedVector3Array = []


func _init(p_spec: CockpitSpec = null) -> void:
	name = "CockpitFrame"
	if p_spec != null:
		set_spec(p_spec)


## Replaces the frame with one built from `p_spec`.
func set_spec(p_spec: CockpitSpec) -> void:
	spec = p_spec
	_transforms.clear()
	_joins.clear()
	_glass_points = PackedVector3Array()
	for child: Node in get_children():
		if child is MapHologram:
			continue  # Mounted here by the pilot's choice (#1321), not part of the frame.
		remove_child(child)
		child.free()
	_build()


## The built part named `part_name` (one of `PARTS`), or null when this frame
## has none.
func part(part_name: String) -> MultiMeshInstance3D:
	return get_node_or_null(part_name) as MultiMeshInstance3D


## Number of instances in part `part_name`; 0 when it is missing.
func instance_count(part_name: String) -> int:
	return instance_transforms(part_name).size()


## Where each instance of part `part_name` sits, in this node's space.
func instance_transforms(part_name: String) -> Array[Transform3D]:
	var result: Array[Transform3D] = []
	result.assign(_transforms.get(part_name, []))
	return result


## Which ends of each instance of rib part `part_name` meet the next piece
## (`rib_joins`), and in blue and alpha its taper (`CockpitGeometry.taper`), 0
## for a plain box; empty for a part that is not a rib.
func instance_joins(part_name: String) -> Array[Color]:
	var result: Array[Color] = []
	result.assign(_joins.get(part_name, []))
	return result


## The corners of instance `index` of part `part_name` as drawn, its taper
## included, in this node's space: eight for a box, four for a flat panel.
func instance_corners(part_name: String, index: int) -> Array[Vector3]:
	var joins: Array = _joins.get(part_name, [])
	var join: Color = joins[index] if index < joins.size() else Color(0.0, 0.0, 0.0, 0.0)
	return CockpitGeometry.corners(_transforms[part_name][index], BOX_PARTS.has(part_name),
		Vector2(join.b, join.a))


## The points of the glass mesh in this node's space; empty with no glass.
func glass_points() -> PackedVector3Array:
	return _glass_points


## Unit vector from the eye at `yaw` degrees right and `pitch` degrees up.
static func direction(yaw: float, pitch: float) -> Vector3:
	return CockpitGeometry.direction(yaw, pitch)


func _build() -> void:
	var h: float = spec.window_half_angle_h_deg
	var v: float = spec.window_half_angle_v_deg
	var yaw_breaks: PackedFloat32Array = _shell_breaks(h)
	var pitch_breaks: PackedFloat32Array = _shell_breaks(v)
	var solid: Array[Transform3D] = []
	for i: int in yaw_breaks.size() - 1:
		for j: int in pitch_breaks.size() - 1:
			var a: Vector2 = Vector2(yaw_breaks[i], pitch_breaks[j])
			var b: Vector2 = Vector2(yaw_breaks[i + 1], pitch_breaks[j + 1])
			var middle: Vector2 = (a + b) * 0.5
			if absf(middle.x) < h and absf(middle.y) < v:
				continue
			var panel: Transform3D = CockpitGeometry.cell_piece(a, b, spec.frame_distance_m, 0.0, OVERLAP)
			solid.append(_outside(panel, false, middle))
	_add_part("Solid", _quad(), _surface("Solid", spec.interior_color), solid)
	if spec.glass_opacity() > 0.0:
		_add_glass(CockpitGeometry.breaks(-h, h, CELL_DEG), CockpitGeometry.breaks(-v, v, CELL_DEG))
	_add_rib("Ledge", _ledge(), 1)
	_add_rib("Pillars", _pillars(), 2)
	_add_rib("Rim", _rim(), 1)
	_add_dash("Dash", _box())
	_add_dash("Knobs", _knob())
	if not spec.instruments.is_empty():
		add_child(ConsoleGauges.new(spec.instruments))  # Hull, shield, energy (#1461).
	if not spec.readouts.is_empty():
		add_child(ConsoleReadouts.new(spec.readouts))  # Slots, hold, tally, countdown (#1462).
	if not spec.canopy_bars.is_empty():
		add_child(CanopyBars.new(spec.canopy_bars))  # Shield and energy beside the aim point (#2449).
	if not spec.canopy_weapons.is_empty():
		add_child(CanopyWeapons.new(spec.canopy_weapons))  # The armed weapons beside them (#2450).
	var light: OmniLight3D = CockpitMaterials.light(spec.look)
	if light != null:
		add_child(light)


## The patterned, lit surface of part `part_name` in colour `base` (#659).
func _surface(part_name: String, base: Color) -> ShaderMaterial:
	return CockpitMaterials.surface(part_name, base, spec.look, OVERLAP, spec.finish)


## Part `part_name` of the structure, `ribs` ribs built from `pieces`, each
## piece told which of its ends are seams (#2660) and a pillar's its taper (#2681).
func _add_rib(part_name: String, pieces: Array[Transform3D], ribs: int) -> void:
	if pieces.is_empty():
		return
	var joins: Array[Color] = rib_joins(pieces.size(), ribs)
	for k: int in pieces.size():
		var taper: Vector2 = CockpitGeometry.taper(pieces[k]) if part_name == "Pillars" else Vector2.ZERO
		joins[k] = Color(joins[k].r, joins[k].g, taper.x, taper.y)
	_joins[part_name] = joins
	_add_part(part_name, _box(), _surface(part_name, spec.structure_color), pieces, [], instance_joins(part_name))


## The dash pieces built as part `part_name`, each with its tone and lamp.
func _add_dash(part_name: String, mesh: Mesh) -> void:
	var transforms: Array[Transform3D] = []
	var colors: Array[Color] = []
	var lamps: Array[Color] = []
	for piece: CockpitDashPiece in spec.dash:
		if CockpitDashPiece.SHAPE_PART[piece.shape] != part_name:
			continue
		transforms.append(piece.placed())
		colors.append(Color(piece.tone, piece.tone, piece.tone))
		lamps.append(piece.lamp_color)
	var material: ShaderMaterial = CockpitMaterials.dash(part_name, spec.structure_color, spec.look, spec.finish)
	_add_part(part_name, mesh, material, transforms, colors, lamps)


## `piece` of the shell cell centred on `middle`, turned clear of the window
## edge it borders: a cell beside the window clears the side edge, any other
## clears the top or bottom edge.
func _outside(piece: Transform3D, deep: bool, middle: Vector2) -> Transform3D:
	if absf(middle.x) > spec.window_half_angle_h_deg:
		return CockpitGeometry.keep_out(piece, deep, CockpitGeometry.Edge.YAW, signf(middle.x), spec.window_half_angle_h_deg)
	return CockpitGeometry.keep_out(piece, deep, CockpitGeometry.Edge.PITCH, signf(middle.y), spec.window_half_angle_v_deg)


## Edges of the shell's cells along one axis, degrees from -90 to 90. The
## window's edges at -`half` and `half` are always among them, so every cell
## lies wholly inside or wholly outside the window.
static func _shell_breaks(half: float) -> PackedFloat32Array:
	var result: PackedFloat32Array = [-90.0]
	for span: Vector2 in [Vector2(-90.0, -half), Vector2(-half, half), Vector2(half, 90.0)]:
		if span.y - span.x <= 0.0:
			continue
		var edges: PackedFloat32Array = CockpitGeometry.breaks(span.x, span.y, CELL_DEG)
		result.append_array(edges.slice(1))
	return result


func _add_glass(yaw_breaks: PackedFloat32Array, pitch_breaks: PackedFloat32Array) -> void:
	_glass_points = CockpitGeometry.glass_points(yaw_breaks, pitch_breaks, spec.frame_distance_m)
	var tint: Color = spec.glass_tint
	tint.a = spec.glass_opacity()
	var single: Array[Transform3D] = [Transform3D.IDENTITY]
	var window: Vector2 = Vector2(spec.window_half_angle_h_deg, spec.window_half_angle_v_deg)
	_add_part("Glass", CockpitGeometry.glass_mesh(_glass_points, yaw_breaks.size()),
		CockpitMaterials.glass(tint, window, spec.finish), single)


## Adds part `part_name`; `colors` and `customs`, when given, are each
## instance's colour and custom data, as the dash and the ribs use them.
func _add_part(part_name: String, mesh: Mesh, material: Material, transforms: Array[Transform3D],
		colors: Array[Color] = [], customs: Array[Color] = []) -> void:
	if transforms.is_empty():
		return
	_transforms[part_name] = transforms
	var multimesh: MultiMesh = MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_3D
	multimesh.use_colors = not colors.is_empty()
	multimesh.use_custom_data = not customs.is_empty()
	multimesh.mesh = mesh
	multimesh.instance_count = transforms.size()
	for k: int in transforms.size():
		multimesh.set_instance_transform(k, transforms[k])
		if multimesh.use_colors:
			multimesh.set_instance_color(k, colors[k])
		if multimesh.use_custom_data:
			multimesh.set_instance_custom_data(k, customs[k])
	var node: MultiMeshInstance3D = MultiMeshInstance3D.new()
	node.name = part_name
	node.multimesh = multimesh
	node.material_override = material
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(node)


static func _quad() -> QuadMesh:
	var mesh: QuadMesh = QuadMesh.new()
	mesh.size = Vector2.ONE
	return mesh


static func _box() -> BoxMesh:
	var mesh: BoxMesh = BoxMesh.new()
	mesh.size = Vector3.ONE
	return mesh


static func _knob() -> CylinderMesh:
	var mesh: CylinderMesh = CylinderMesh.new()
	mesh.top_radius = 0.5
	mesh.bottom_radius = 0.5
	mesh.height = 1.0
	mesh.radial_segments = KNOB_SIDES
	mesh.rings = 0
	return mesh
