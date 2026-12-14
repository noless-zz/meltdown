class_name ExitIrisBlade
extends RefCounted

## One curved blade of the exit's pressure iris (`ExitIris`, #2230, RUN-3,
## GFX-1, PRF-2, ARC-4): its outline in the iris's plane and the mesh drawn
## from it. Separate from `ExitIris` because the shape is pure geometry the
## tests and the cost check read without a scene, and it keeps the iris's file
## about placing and timing the blades.
##
## A blade is a crescent band between two arcs about one centre, a pin at the
## corner of its leading (inner) edge. In the blade's own space the pin is the
## origin, the blade runs along +X, the leading edge curves towards +Y about
## (0, curve radius) and the body lies on the -Y side, `width` deep. When the
## iris is open the leading edge lies along the ring's rim, so the blades stand
## round the opening, not across it; turned in about their pins, the leading
## edges meet as a round opening, and shut they overlap over the whole ring.
##
## The leading edge is drawn with its chords outside the arc (each segment is
## tangent to it), so no straight piece of the drawn blade comes inside the
## arc it stands for: open, the blades leave the whole ring clear. The blade is
## `thickness` deep along Z, centred on Z = 0, unscaled and in metres, so a
## skin pack's picture lands on it at the slot's size (`ExitSkin`, #1989).


## The blade's outline, pin at the origin, for a ring of `radius` and `look`
## (`exit_iris.json`): the leading edge from the pin to the tip, then the outer
## edge back from the tip to the root.
static func outline(radius: float, look: Dictionary) -> PackedVector2Array:
	var length: float = radius * float(look["blade_length_ratio"])
	var width: float = radius * float(look["blade_width_ratio"])
	var curve: float = radius * float(look["blade_curve_ratio"])
	var segments: int = int(look["blade_segments"])
	var span: float = length / curve
	var step: float = span / float(segments)
	var tangent: float = curve / cos(step / 2.0)
	var points: PackedVector2Array = [Vector2.ZERO]
	for k: int in segments:
		points.append(_on_arc(tangent, curve, step * (float(k) + 0.5)))
	points.append(_on_arc(curve, curve, span))
	for k: int in range(segments, -1, -1):
		points.append(_on_arc(curve + width, curve, step * float(k)))
	return points


## Triangles one blade draws for `look`: both broad faces and every edge.
static func triangle_count(look: Dictionary) -> int:
	var corners: int = 2 * int(look["blade_segments"]) + 3
	return 2 * (corners - 2) + 2 * corners


## The blade's mesh: `points` (an `outline`) as a slab `thickness` deep, broad
## faces towards -Z (the mine side) and +Z, with flat normals, in `material`.
static func mesh(points: PackedVector2Array, thickness: float, material: Material) -> ArrayMesh:
	var tool: SurfaceTool = SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	var front: float = -thickness / 2.0
	var back: float = thickness / 2.0
	var fan: PackedInt32Array = Geometry2D.triangulate_polygon(points)
	for i: int in range(0, fan.size(), 3):
		var a: Vector2 = points[fan[i]]
		var b: Vector2 = points[fan[i + 1]]
		var c: Vector2 = points[fan[i + 2]]
		_triangle(tool, Vector3(a.x, a.y, front), Vector3(b.x, b.y, front), Vector3(c.x, c.y, front), Vector3.FORWARD)
		_triangle(tool, Vector3(a.x, a.y, back), Vector3(c.x, c.y, back), Vector3(b.x, b.y, back), Vector3.BACK)
	# Which side of each edge is outside follows from the way the outline turns.
	var turn: float = signf(_twice_area(points))
	for i: int in points.size():
		var p: Vector2 = points[i]
		var q: Vector2 = points[(i + 1) % points.size()]
		var out: Vector2 = Vector2(q.y - p.y, p.x - q.x).normalized() * turn
		var normal: Vector3 = Vector3(out.x, out.y, 0.0)
		_triangle(tool, Vector3(p.x, p.y, front), Vector3(q.x, q.y, front), Vector3(q.x, q.y, back), normal)
		_triangle(tool, Vector3(p.x, p.y, front), Vector3(q.x, q.y, back), Vector3(p.x, p.y, back), normal)
	tool.set_material(material)
	return tool.commit()


## Twice the signed area of `points`: positive when they turn counter-clockwise
## (X right, Y up).
static func _twice_area(points: PackedVector2Array) -> float:
	var sum: float = 0.0
	for i: int in points.size():
		var q: Vector2 = points[(i + 1) % points.size()]
		sum += points[i].x * q.y - q.x * points[i].y
	return sum


static func _on_arc(distance: float, curve: float, angle: float) -> Vector2:
	return Vector2(distance * sin(angle), curve - distance * cos(angle))


## Adds one triangle wound so that it faces along `normal`: Godot draws the
## side from which the corners turn clockwise.
static func _triangle(tool: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, normal: Vector3) -> void:
	if (b - a).cross(c - a).dot(normal) > 0.0:
		var swap: Vector3 = b
		b = c
		c = swap
	for corner: Vector3 in [a, b, c]:
		tool.set_normal(normal)
		tool.add_vertex(corner)
