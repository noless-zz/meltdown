class_name MapShapes
extends RefCounted

## The map hologram's shared geometry: the fit from level space into the
## hologram, the glow-only material, the exit cube and the reactor marker.
## Split out of `MapHologram` (#519) so the node stays under the size limit as it gains
## marker kinds.


## Level space -> hologram space: the uniform scale and centring that
## `MapWireframe.fit_to_cube(points, edge_m)` applies to `points`.
static func fit_transform(points: PackedVector3Array, edge_m: float) -> Transform3D:
	if points.is_empty():
		return Transform3D.IDENTITY
	var low: Vector3 = points[0]
	var high: Vector3 = points[0]
	for point: Vector3 in points:
		low = low.min(point)
		high = high.max(point)
	var centre: Vector3 = (low + high) * 0.5
	var longest: float = (high - low)[(high - low).max_axis_index()]
	var scale: float = edge_m / longest if longest > MapWireframe.EPSILON_M else 1.0
	return Transform3D(Basis.from_scale(Vector3.ONE * scale), -centre * scale)


## A black, non-reflective material that only glows, so the map reads the same
## in a lit room or a dark tunnel.
static func glow(color: Color, energy: float) -> StandardMaterial3D:
	var material: StandardMaterial3D = StandardMaterial3D.new()
	material.albedo_color = Color.BLACK
	material.metallic_specular = 0.0
	material.roughness = 1.0
	material.emission_enabled = true
	material.emission = color
	material.emission_energy_multiplier = energy
	return material


## Render priority of the reactor marker: above the see-through exit cube's 0, so
## where the two overlap the reactor is drawn last, over the cube (#913).
const REACTOR_PRIORITY: int = 1


## The exit marker: a cube of edge `2 * exit_radius_m`, as before #913, but
## see-through with opacity `exit_alpha` and unshaded, so the lines and the
## tunnel beside it show through and it never writes depth over them.
static func exit_cube(look: Dictionary) -> BoxMesh:
	var cube: BoxMesh = BoxMesh.new()
	cube.size = Vector3.ONE * float(look["exit_radius_m"]) * 2.0
	var material: StandardMaterial3D = StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	var color: Color = look["exit_color"]
	material.albedo_color = Color(color.r, color.g, color.b, float(look["exit_alpha"]))
	cube.material = material
	return cube


## Height of the reactor marker as a multiple of the look's `reactor_radius_m`:
## the diamond is half as wide as it is tall, so at three radii it is about as
## wide as the old ball and taller, which shows its points (#1219).
const REACTOR_HEIGHT_PER_RADIUS: float = 3.0


## The reactor marker in the look's `reactor_shape`: `reactor_color`, or
## `reactor_dead_color` once it is destroyed. It ignores depth and draws after
## the exit cube, so the exit never hides it however close the two sit (#913).
static func reactor_marker(look: Dictionary, destroyed: bool, energy: float) -> ArrayMesh:
	var color: Color = look["reactor_dead_color"] if destroyed else look["reactor_color"]
	var material: StandardMaterial3D = glow(color, energy)
	material.no_depth_test = true
	material.render_priority = REACTOR_PRIORITY
	var height: float = float(look["reactor_radius_m"]) * REACTOR_HEIGHT_PER_RADIUS
	return MapMarkerShapes.mesh(look["reactor_shape"], height, material)


## Surface names of the outline mesh: the explored lines and, with a Surveyor
## in the crew, the revealed ones (#1393).
const EXPLORED_SURFACE: String = "explored"
const REVEALED_SURFACE: String = "revealed"


## The explored outline `points` (segment pairs, level space) fitted into a cube
## of `edge_m` as one glowing line mesh in the look's line colour; null when there
## is nothing explored or revealed (moved here from `MapHologram.build`, #1120).
## `revealed` (#1393) are the outlines of boxes not flown yet, drawn as a second
## surface in the look's see-through `unexplored_color`. Both are fitted
## together, so a revealed level keeps its size as the pilot explores it.
static func outline(points: PackedVector3Array, edge_m: float, look: Dictionary,
		revealed: PackedVector3Array = PackedVector3Array()) -> ArrayMesh:
	if points.is_empty() and revealed.is_empty():
		return null
	var fitted: PackedVector3Array = MapWireframe.fit_to_cube(points + revealed, edge_m)
	var mesh: ArrayMesh = ArrayMesh.new()
	if not points.is_empty():
		_add_lines(mesh, fitted.slice(0, points.size()), EXPLORED_SURFACE,
			glow(look["line_color"], float(look["line_energy"])))
	if not revealed.is_empty():
		_add_lines(mesh, fitted.slice(points.size()), REVEALED_SURFACE, dim(look))
	return mesh


## Surface of the lines still drawing in (#1997, `MapDrawIn`), in the explored lines' look.
const DRAWING_SURFACE: String = "drawing"


## As `outline`, but fitted by `fit` (level -> hologram, from every line the map
## will hold), so the map keeps its size while some lines are still to come, and
## with the partly drawn lines `drawing` as a third surface (#1997).
static func outline_fitted(fit: Transform3D, points: PackedVector3Array, look: Dictionary,
		revealed: PackedVector3Array, drawing: PackedVector3Array) -> ArrayMesh:
	var mesh: ArrayMesh = ArrayMesh.new()
	var explored: Material = glow(look["line_color"], float(look["line_energy"]))
	if not points.is_empty():
		_add_lines(mesh, fit * points, EXPLORED_SURFACE, explored)
	if not revealed.is_empty():
		_add_lines(mesh, fit * revealed, REVEALED_SURFACE, dim(look))
	if not drawing.is_empty():
		_add_lines(mesh, fit * drawing, DRAWING_SURFACE, explored)
	return mesh


## Puts the partly drawn lines `drawing` (level space, fitted by `fit`) into
## `mesh` from `outline_fitted` in place of its last ones, leaving its other
## surfaces as they are, so a draw-in's frame only redoes the lines still
## growing (#2032). They share the explored lines' material, as there.
static func set_drawing(mesh: ArrayMesh, fit: Transform3D, drawing: PackedVector3Array, look: Dictionary) -> void:
	var old: int = mesh.surface_find_by_name(DRAWING_SURFACE)
	if old >= 0:
		mesh.surface_remove(old)
	if drawing.is_empty():
		return
	var explored: int = mesh.surface_find_by_name(EXPLORED_SURFACE)
	var material: Material = mesh.surface_get_material(explored) if explored >= 0 \
		else glow(look["line_color"], float(look["line_energy"]))
	_add_lines(mesh, fit * drawing, DRAWING_SURFACE, material)


## Segments in the surface `surface` of `mesh` (0 when it has none), so a
## test or check can count explored and revealed lines apart.
static func segments_in(mesh: ArrayMesh, surface: String) -> int:
	if mesh == null:
		return 0
	var index: int = mesh.surface_find_by_name(surface)
	return 0 if index < 0 else mesh.surface_get_array_len(index) / 2


## The revealed lines' material: unshaded and see-through in the look's
## `unexplored_color` at `unexplored_alpha`, never writing depth, so the
## explored lines it shares edges with stay bright (#1393).
static func dim(look: Dictionary) -> StandardMaterial3D:
	var material: StandardMaterial3D = StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	var color: Color = look["unexplored_color"]
	material.albedo_color = Color(color.r, color.g, color.b, float(look["unexplored_alpha"]))
	return material


static func _add_lines(mesh: ArrayMesh, points: PackedVector3Array, surface: String, material: Material) -> void:
	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = points
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_LINES, arrays)
	var index: int = mesh.get_surface_count() - 1
	mesh.surface_set_name(index, surface)
	mesh.surface_set_material(index, material)
