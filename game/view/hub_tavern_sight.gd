class_name HubTavernSight
extends RefCounted

## What can be seen of the home base's tavern from a point of the base (#2939;
## CRW-5, CMF-8): everything from inside it, and from the main room only what
## the line passes through the doorway to. The pilot of preset 1 only ever
## stands outside, at the doorway, so a story he asks for is seen through it.
## Tables, the bar, pillars and barrels stop a pointing ray (`blocked`).
## Room space, in metres from the seated eye. Presentation only (ARC-3, MP-2).

## How far a sign keeps from the tavern's walls, ceiling and floor.
const WALL_CLEAR_M: float = 0.05

## The tavern's inside.
var inside: AABB = AABB()

var _opening: Dictionary = {}
## The plan axis along the doorway's wall: 0 for x, 1 for z.
var _along: int = 0
## The two faces of the doorway's frame, across the wall.
var _faces: Array[float] = []
var _floor_y: float = 0.0
var _blocks: Array[AABB] = []


## The tavern `side` (one of `spec.side_rooms`) of `spec`'s room.
func _init(spec: HubRoomSpec, side: Dictionary) -> void:
	var rect: Rect2 = side["rect"]
	_floor_y = -spec.eye_height
	inside = AABB(Vector3(rect.position.x, _floor_y, rect.position.y), Vector3(rect.size.x, (side["size"] as Vector3).y, rect.size.y))
	_opening = side["opening"]
	_along = HubRoomSide.along_axis(_opening["wall"])
	var plane: float = HubRoomSide.wall_plane(spec, _opening["wall"])
	var half: float = HubRoomParts.WALL_THICKNESS_M * 0.5
	for piece: Dictionary in spec.props + spec.details:
		if str(piece["id"]) == str(side["doorway"]):
			half = maxf(half, (piece["size"] as Vector3).z * 0.5)
			continue
		var size: Vector3 = piece["size"]
		var box: AABB = HubRoomDetails.placed(piece) * AABB(-size * 0.5, size)
		if inside.intersects(box):
			_blocks.append(box)
	_faces = [plane - half, plane + half]


## Whether the line from `from` to `to`, one of them in the tavern, passes no
## wall. The opening counts as `slack` wider on each side.
func clear(from: Vector3, to: Vector3, slack: float = 0.0) -> bool:
	for face: float in _faces:
		var a: float = (from.x if _along == 1 else from.z) - face
		var b: float = (to.x if _along == 1 else to.z) - face
		if a * b >= 0.0:
			continue
		var at: Vector3 = from.lerp(to, a / (a - b))
		var along: float = at.z if _along == 1 else at.x
		if along < float(_opening["from"]) - slack or along > float(_opening["to"]) + slack \
				or at.y > _floor_y + float(_opening["height"]):
			return false
	return true


## Whether a piece of the tavern stands between `from` and `to`.
func blocked(from: Vector3, to: Vector3) -> bool:
	for box: AABB in _blocks:
		if box.intersects_segment(from, to):
			return true
	return false


## Whether the whole of a flat sign (`placed`, its half size in metres) is in
## the tavern and seen from `eye`.
func shows(eye: Vector3, placed: Transform3D, half: Vector2) -> bool:
	var room: AABB = inside.grow(-WALL_CLEAR_M)
	for corner: Vector2 in [Vector2(-1.0, -1.0), Vector2(1.0, -1.0), Vector2(-1.0, 1.0), Vector2(1.0, 1.0)]:
		var at: Vector3 = placed * Vector3(corner.x * half.x, corner.y * half.y, 0.0)
		if not room.has_point(at) or not clear(eye, at):
			return false
	return true
