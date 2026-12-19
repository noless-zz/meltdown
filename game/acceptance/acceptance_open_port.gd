class_name AcceptanceOpenPort
extends RefCounted

## Looks whether the hangar's port is a clear opening on the rock (#2723, RUN-1,
## RUN-3, CMF-8, DEV-6), for the `dig_scene` and `dock_scene` checks and the unit
## tests. The panel under the port once stood over its bottom half and no check
## saw it: each piece was in its place, and two scenes with the same flaw agreed.
##
## It measures the pieces as built by `DigSceneHangar`, in the hangar's space,
## against the port's size in the dig's look. It reads nodes and changes nothing.

const TOLERANCE_M: float = 0.001
## The pieces that belong in the opening; every other one must stay out of it.
const BEHIND: Array[String] = ["Seam", "Rock"]
const WALL: String = "Front"
const ROCK: String = "Rock"


## "" when no piece of `pieces` stands in the port's opening and the front
## wall fills everything round it, or a line naming what is wrong.
static func walls(pieces: Array[MeshInstance3D], look: Dictionary) -> String:
	var port: Rect2 = opening(look)
	var front: Array[Rect2] = []
	for each: MeshInstance3D in pieces:
		var kind: String = DigSceneHangar.kind_of(each)
		if BEHIND.has(kind):
			continue
		var face: Rect2 = _face(each)
		if face.size.x <= 0.0 or face.size.y <= 0.0:
			return "a %s box is %s m in size" % [kind, face.size.snappedf(0.01)]
		var over: Rect2 = face.intersection(port)
		if minf(over.size.x, over.size.y) > TOLERANCE_M:
			return "a %s box covers the port from %.2f to %.2f m up and %.2f to %.2f m across" % [
				kind, over.position.y, over.end.y, over.position.x, over.end.x]
		if kind == WALL:
			front.append(face)
	return _gap(front, port, look)


## "" when the rock strips of `pieces`, as the pilot sees them through the port,
## reach from its bottom to its top with none missing between, or why not.
static func rock(pieces: Array[MeshInstance3D], look: Dictionary) -> String:
	var port: Rect2 = opening(look)
	var spacing: float = float(look["rock_spacing_m"])
	var spans: Array[Vector2] = []
	for each: MeshInstance3D in pieces:
		if DigSceneHangar.kind_of(each) != ROCK:
			continue
		# The rock lies behind the port, so through it the pilot sees a taller stretch.
		var nearer: float = float(look["port_distance_m"]) / -each.position.z
		var face: Rect2 = _face(each)
		if face.position.x * nearer > port.position.x or face.end.x * nearer < port.end.x:
			return "a rock strip is narrower than the port"
		spans.append(Vector2(face.position.y, face.end.y) * nearer)
	spans.sort()
	if spans.is_empty() or spans[0].x > port.position.y:
		return "no rock reaches the bottom of the port"
	if spans[-1].y < port.end.y:
		return "no rock reaches the top of the port"
	for i: int in range(1, spans.size()):
		if spans[i].x - spans[i - 1].x > spacing + TOLERANCE_M:
			return "a rock strip is missing above %.2f m" % spans[i - 1].y
	return ""


## The port's opening, seen from the hangar.
static func opening(look: Dictionary) -> Rect2:
	var half: Vector2 = Vector2(float(look["port_half_width_m"]), float(look["port_half_height_m"]))
	return Rect2(-half, half * 2.0)


## Where `front` leaves a hole beside `port`. The boxes' own edges cut the wall
## into cells that are each wholly covered or wholly bare, so none is missed.
static func _gap(front: Array[Rect2], port: Rect2, look: Dictionary) -> String:
	var half: float = float(look["hangar_half_width_m"])
	var floor_y: float = float(look["floor_y_m"])
	var wall: Rect2 = Rect2(-half, floor_y, half * 2.0, float(look["roof_y_m"]) - floor_y)
	var across: Array[float] = []
	var up: Array[float] = []
	for each: Rect2 in front + ([port, wall] as Array[Rect2]):
		across.append_array([each.position.x, each.end.x])
		up.append_array([each.position.y, each.end.y])
	across.sort()
	up.sort()
	for i: int in across.size() - 1:
		for j: int in up.size() - 1:
			var cell: Rect2 = Rect2(across[i], up[j], across[i + 1] - across[i], up[j + 1] - up[j])
			var middle: Vector2 = cell.get_center()
			if minf(cell.size.x, cell.size.y) <= TOLERANCE_M or not wall.has_point(middle) or port.has_point(middle):
				continue
			if not front.any(func(box: Rect2) -> bool: return box.has_point(middle)):
				return "the front wall has a hole at %s m" % middle.snappedf(0.01)
	return ""


static func _face(piece: MeshInstance3D) -> Rect2:
	var size: Vector3 = (piece.mesh as BoxMesh).size
	return Rect2(piece.position.x - size.x * 0.5, piece.position.y - size.y * 0.5, size.x, size.y)
