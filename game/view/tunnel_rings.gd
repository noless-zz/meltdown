class_name TunnelRings
extends RefCounted

## The glowing rings across the tunnels of one built level (#2368, LGT-1,
## GFX-4, PRF-4), placed by the look's `tunnel_rings` (`TunnelRingRules`). All
## rings of a level are one mesh with one surface, so they cost one draw call
## and no light. They are unshaded and fade into the fog with the walls, and
## after the reactor dies they take the guide strips' alert colour and pulse
## (`MeltdownWalls`). A hidden box's rings are drawn with the rest, but the
## walls of the boxes in view are in front of them.
##
## A ring is a Dictionary: "box", "axis" (the tunnel's run), "at" (the ring's
## middle along it) and "pieces", eight strips: one on each wall and one over
## each corner's bevel, each {"normal", "corners"} as `LevelBevels` has them.
## Presentation only: it reads the union and never writes it (MP-2).

const NODE_NAME: String = "TunnelRings"
const SHADER: Shader = preload("res://view/tunnel_ring.gdshader")
## How far a ring stands off the wall: clear of the guide strips, which it crosses.
const LIFT_M: float = 2.0 * GuideLightPlacement.LIFT_M

## Set when the look's rules were rejected; empty otherwise.
var error: String = ""
## Every ring, box by box and along each tunnel, so the same union always gives
## the same list.
var rings: Array[Dictionary] = []
## The rings' material, or null when there is no ring.
var material: ShaderMaterial = null


## The rings `look` gives `union`. No section draws nothing and is no error; a
## bad section names the field and also draws nothing.
static func for_look(union: BoxUnion, look: Dictionary) -> TunnelRings:
	var made: TunnelRings = TunnelRings.new()
	if not look.has(TunnelRingRules.KEY):
		return made
	var rules: Dictionary = TunnelRingRules.parse(look[TunnelRingRules.KEY])
	if rules.has("error"):
		made.error = rules["error"]
		return made
	made.rings = place(union, rules, float(look["edge_width_m"]))
	if not made.rings.is_empty():
		made.material = ShaderMaterial.new()
		made.material.shader = SHADER
		made.material.set_shader_parameter("ring_color", rules[TunnelRingRules.COLOR_KEY])
		made.material.set_shader_parameter("ring_energy", float(rules["energy"]))
		made.material.set_shader_parameter("fog_color", look["fog_color"])
		made.material.set_shader_parameter("fog_density", float(look["fog_density"]))
	return made


## Every ring of `union` by `rules`; `bevel_m` is how far the corners are cut.
static func place(union: BoxUnion, rules: Dictionary, bevel_m: float) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	for index: int in union.boxes.size():
		var box: BoxBounds = union.boxes[index]
		var run: int = run_axis(box, rules)
		if run < 0:
			continue
		var blocked: Array[Vector2] = _openings_along(union, index, run)
		var keep: float = float(rules["clear_m"]) + float(rules["width_m"]) * 0.5
		for at: float in positions(box.min_corner[run], box.max_corner[run], rules):
			var clear: bool = true
			for stretch: Vector2 in blocked:
				clear = clear and (at <= stretch.x - keep or at >= stretch.y + keep)
			if clear:
				result.append({"box": index, "axis": run, "at": at,
					"pieces": _pieces(box, run, at, float(rules["width_m"]), bevel_m)})
	return result


## The axis `box` runs along when it is a tunnel by `rules`, or -1.
static func run_axis(box: BoxBounds, rules: Dictionary) -> int:
	var size: Vector3 = box.max_corner - box.min_corner
	var sides: Array[float] = [size.x, size.y, size.z]
	sides.sort()
	if sides[1] > float(rules["up_to_width_m"]) or sides[2] < sides[1] * float(rules["min_stretch"]):
		return -1
	return size.max_axis_index()


## Where rings stand between `low` and `high`: evenly spaced and centred.
static func positions(low: float, high: float, rules: Dictionary) -> Array[float]:
	var result: Array[float] = []
	var room: float = high - low - 2.0 * float(rules["end_margin_m"])
	if room < 0.0:
		return result
	var spacing: float = float(rules["spacing_m"])
	var gaps: int = floori(room / spacing + LevelFaces.EPSILON_M)
	for step: int in gaps + 1:
		result.append((low + high) * 0.5 + (float(step) - gaps * 0.5) * spacing)
	return result


## One mesh of every ring in `material`, or null when there is none.
func node() -> MeshInstance3D:
	if rings.is_empty():
		return null
	var vertices: PackedVector3Array = PackedVector3Array()
	var normals: PackedVector3Array = PackedVector3Array()
	for ring: Dictionary in rings:
		for piece: Dictionary in ring["pieces"]:
			for corner: Vector3 in LevelBevels.triangles(piece):
				vertices.append(corner)
				normals.append(piece["normal"])
	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_NORMAL] = normals
	var mesh: ArrayMesh = ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	mesh.surface_set_material(0, material)
	var instance: MeshInstance3D = MeshInstance3D.new()
	instance.name = NODE_NAME
	instance.mesh = mesh
	instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return instance


## The stretches along `run` that openings in the four walls around it take up.
static func _openings_along(union: BoxUnion, index: int, run: int) -> Array[Vector2]:
	var result: Array[Vector2] = []
	var box: BoxBounds = union.boxes[index]
	for axis: int in [(run + 1) % 3, (run + 2) % 3]:
		# A hole's rectangle lies on the next two axes after `axis`.
		var component: int = 0 if (axis + 1) % 3 == run else 1
		for plane: float in [box.min_corner[axis], box.max_corner[axis]]:
			for hole: Rect2 in LevelFaces.face_cells(union, index, axis, plane)["holes"]:
				result.append(Vector2(hole.position[component], hole.end[component]))
	return result


## The eight strips of a ring `width` across at `at`: round the box's cross
## section, cut at the corners as its bevels are, `LIFT_M` in from them.
static func _pieces(box: BoxBounds, run: int, at: float, width: float, bevel_m: float) -> Array[Dictionary]:
	var u: int = (run + 1) % 3
	var v: int = (run + 2) % 3
	var size: Vector3 = box.max_corner - box.min_corner
	var cut: float = minf(bevel_m, LevelBevels.MAX_SHARE * minf(size[u], size[v]))
	var low: Vector2 = Vector2(box.min_corner[u], box.min_corner[v])
	var high: Vector2 = Vector2(box.max_corner[u], box.max_corner[v])
	var outline: Array[Vector2] = [
		Vector2(low.x + cut, low.y), Vector2(high.x - cut, low.y),
		Vector2(high.x, low.y + cut), Vector2(high.x, high.y - cut),
		Vector2(high.x - cut, high.y), Vector2(low.x + cut, high.y),
		Vector2(low.x, high.y - cut), Vector2(low.x, low.y + cut),
	]
	var result: Array[Dictionary] = []
	for index: int in outline.size():
		var from: Vector2 = outline[index]
		var to: Vector2 = outline[(index + 1) % outline.size()]
		if from.distance_to(to) < LevelFaces.EPSILON_M:
			continue
		# The outline runs counter-clockwise, so its inside is to the left.
		var inward: Vector2 = Vector2(from.y - to.y, to.x - from.x).normalized()
		var normal: Vector3 = Vector3.ZERO
		normal[u] = inward.x
		normal[v] = inward.y
		var corners: Array[Vector3] = []
		for end: Array in [[from, -0.5], [to, -0.5], [to, 0.5], [from, 0.5]]:
			var corner: Vector3 = Vector3.ZERO
			corner[run] = at + float(end[1]) * width
			corner[u] = (end[0] as Vector2).x
			corner[v] = (end[0] as Vector2).y
			corners.append(corner + normal * LIFT_M)
		result.append({"normal": normal, "corners": corners})
	return result
