class_name HubRoomShell
extends RefCounted

## The floor, ceiling and walls of the home base and its side rooms (#1767,
## CRW-2, PRF-4), and its "frame" props. A main wall with no doorway is one
## box as before (`HubRoomParts.shell`). A wall with a doorway is the boxes
## around the opening, merged with the walls of the side room behind it into
## one mesh under the same name, with the side room's shared side where it
## runs past or above the main wall (#2535); the side rooms' floors and ceilings are
## `SIDE_FLOOR` and `SIDE_CEILING`. Merged pieces carry their own sizes for
## the worn surface (`HubRoomDetails.merged`), and the merged walls and floor
## take the skin pack like the main room's (SKN-1). So a side room costs two
## draw calls, whatever its walls.

const WALL_NODES: Dictionary[String, String] = {"left": "WallLeft", "right": "WallRight", "front": "WallFront",
	"back": "WallBack"}
const OPPOSITE: Dictionary[String, String] = {"left": "right", "right": "left", "front": "back", "back": "front"}
const SIDE_FLOOR: String = "SideFloor"
const SIDE_CEILING: String = "SideCeiling"


## Every shell mesh of `spec`, on `layers`. `looks` are the room's materials by name.
static func build(spec: HubRoomSpec, looks: Dictionary, layers: int) -> Array[MeshInstance3D]:
	var built: Array[MeshInstance3D] = []
	var pieces: Dictionary[String, Array] = wall_pieces(spec)
	for part: MeshInstance3D in HubRoomParts.shell(spec, HubRoomParts.shell_looks(spec, looks), layers):
		var wall: String = WALL_NODES.find_key(String(part.name)) if WALL_NODES.values().has(String(part.name)) else ""
		if wall == "" or not pieces.has(wall):
			built.append(part)
			continue
		part.free()
		built.append(_merged(WALL_NODES[wall], pieces[wall], _look(spec, "walls", Skins.BASE_WALLS_TARGET), layers))
	if not spec.side_rooms.is_empty():
		var floors: Array[Dictionary] = []
		var ceilings: Array[Dictionary] = []
		for room: Dictionary in spec.side_rooms:
			var outer: Rect2 = _outer(room)
			var floor_y: float = -spec.eye_height
			var top: float = floor_y + (room["size"] as Vector3).y
			floors.append(_piece(outer, floor_y - HubRoomParts.WALL_THICKNESS_M, floor_y))
			ceilings.append(_piece(outer, top, top + HubRoomParts.WALL_THICKNESS_M))
		built.append(_merged(SIDE_FLOOR, floors, _look(spec, "floor", Skins.BASE_FLOOR_TARGET), layers))
		built.append(_merged(SIDE_CEILING, ceilings, _look(spec, "ceiling", ""), layers))
	return built


## The boxes of each main wall that has a doorway in it, by `HubRoomSide.WALLS`
## name: the wall around its openings and the walls of the side rooms behind
## it. Each {"shape": "box", "size", "position", "rotation"} in room space.
static func wall_pieces(spec: HubRoomSpec) -> Dictionary[String, Array]:
	var t: float = HubRoomParts.WALL_THICKNESS_M
	var floor_y: float = -spec.eye_height
	var main: Rect2 = HubRoomSide.main_rect(spec)
	var by_wall: Dictionary[String, Array] = {}
	for room: Dictionary in spec.side_rooms:
		var wall: String = room["wall"]
		if not by_wall.has(wall):
			by_wall[wall] = _around_openings(spec, wall, main)
		var outer: Rect2 = _outer(room)
		var top: float = floor_y + (room["size"] as Vector3).y + t
		for side: String in HubRoomSide.WALLS:
			if side != OPPOSITE[wall]:
				by_wall[wall].append(_piece(_strip(outer, side, t), floor_y - t, top))
		by_wall[wall].append_array(_shared_beyond(spec, wall, outer, top))
	return by_wall


## The side room's shared side where the main `wall` does not close it (#2535):
## past the main wall's ends, and above the main room's height for a taller room.
static func _shared_beyond(spec: HubRoomSpec, wall: String, outer: Rect2, top: float) -> Array[Dictionary]:
	var t: float = HubRoomParts.WALL_THICKNESS_M
	var axis: int = HubRoomSide.along_axis(wall)
	var plane: float = HubRoomSide.wall_plane(spec, wall)
	var main: Rect2 = HubRoomSide.main_rect(spec)
	var floor_y: float = -spec.eye_height
	var main_from: float = main.position[axis] - t
	var main_to: float = main.end[axis] + t
	var main_top: float = floor_y + spec.size.y + t
	var pieces: Array[Dictionary] = []
	if outer.position[axis] < main_from:
		pieces.append(_wall_box(axis, plane, outer.position[axis], main_from, floor_y - t, top))
	if outer.end[axis] > main_to:
		pieces.append(_wall_box(axis, plane, main_to, outer.end[axis], floor_y - t, top))
	var from: float = maxf(outer.position[axis], main_from)
	var to: float = minf(outer.end[axis], main_to)
	if top > main_top and to > from:
		pieces.append(_wall_box(axis, plane, from, to, main_top, top))
	return pieces


## A "frame" prop: two posts and a head of `HubRoomSide.FRAME_BAR_M`, merged
## into one mesh placed as the prop. `look` is the merged-surface material.
static func frame(prop: Dictionary, look: Material, layers: int) -> MeshInstance3D:
	var size: Vector3 = prop["size"]
	var bar: float = HubRoomSide.FRAME_BAR_M
	var post: Vector3 = Vector3(bar, size.y, size.z)
	var pieces: Array[Dictionary] = [
		{"shape": "box", "size": post, "position": Vector3(-(size.x - bar) * 0.5, 0.0, 0.0), "rotation": Vector3.ZERO},
		{"shape": "box", "size": post, "position": Vector3((size.x - bar) * 0.5, 0.0, 0.0), "rotation": Vector3.ZERO},
		{"shape": "box", "size": Vector3(size.x - bar * 2.0, bar, size.z), "position": Vector3(0.0, (size.y - bar) * 0.5, 0.0),
			"rotation": Vector3.ZERO},
	]
	var instance: MeshInstance3D = _merged("Prop_%s" % prop["id"], pieces, look, layers)
	instance.transform = HubRoomDetails.placed(prop)
	return instance


## The main `wall` as boxes around every opening in it, full height between them.
static func _around_openings(spec: HubRoomSpec, wall: String, main: Rect2) -> Array[Dictionary]:
	var t: float = HubRoomParts.WALL_THICKNESS_M
	var axis: int = HubRoomSide.along_axis(wall)
	var floor_y: float = -spec.eye_height
	var top: float = floor_y + spec.size.y + t
	var openings: Array[Dictionary] = []
	for room: Dictionary in spec.side_rooms:
		if room["wall"] == wall:
			openings.append(room["opening"])
	openings.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return float(a["from"]) < float(b["from"]))
	var pieces: Array[Dictionary] = []
	var plane: float = HubRoomSide.wall_plane(spec, wall)
	var cursor: float = main.position[axis] - t
	for opening: Dictionary in openings:
		pieces.append(_wall_box(axis, plane, cursor, opening["from"], floor_y - t, top))
		pieces.append(_wall_box(axis, plane, opening["from"], opening["to"], floor_y + float(opening["height"]), top))
		cursor = opening["to"]
	pieces.append(_wall_box(axis, plane, cursor, main.end[axis] + t, floor_y - t, top))
	return pieces


static func _wall_box(axis: int, plane: float, from: float, to: float, low: float, high: float) -> Dictionary:
	var t: float = HubRoomParts.WALL_THICKNESS_M
	var rect: Rect2 = Rect2(plane - t * 0.5, from, t, to - from) if axis == 1 else Rect2(from, plane - t * 0.5, to - from, t)
	return _piece(rect, low, high)


## A side room's inside grown by the wall thickness on every side but the one it shares.
static func _outer(room: Dictionary) -> Rect2:
	var t: float = HubRoomParts.WALL_THICKNESS_M
	var grown: Rect2 = (room["rect"] as Rect2).grow(t)
	return grown.grow_side(_side_index(OPPOSITE[room["wall"]]), -t)


## The strip `t` deep along `side` of `rect`.
static func _strip(rect: Rect2, side: String, t: float) -> Rect2:
	match side:
		"left":
			return Rect2(rect.position.x, rect.position.y, t, rect.size.y)
		"right":
			return Rect2(rect.end.x - t, rect.position.y, t, rect.size.y)
		"front":
			return Rect2(rect.position.x, rect.position.y, rect.size.x, t)
	return Rect2(rect.position.x, rect.end.y - t, rect.size.x, t)


## Rect2's side for a wall name: x is left and right, plan y (room z) front and back.
static func _side_index(side: String) -> int:
	return {"left": SIDE_LEFT, "right": SIDE_RIGHT, "front": SIDE_TOP, "back": SIDE_BOTTOM}[side]


## A box over plan `rect` from height `low` to `high`.
static func _piece(rect: Rect2, low: float, high: float) -> Dictionary:
	var centre: Vector2 = rect.get_center()
	return {"shape": "box", "size": Vector3(rect.size.x, high - low, rect.size.y),
		"position": Vector3(centre.x, (low + high) * 0.5, centre.y), "rotation": Vector3.ZERO}


static func _merged(node_name: String, pieces: Array, look: Material, layers: int) -> MeshInstance3D:
	var instance: MeshInstance3D = MeshInstance3D.new()
	instance.name = node_name
	instance.mesh = HubRoomDetails.merged(pieces)
	instance.material_override = look
	instance.layers = layers
	instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF  # GFX-4: headlight shadows only.
	return instance


## The merged-surface material of `surface`, dressed in the skin pack's `target` ("" for none).
static func _look(spec: HubRoomSpec, surface: String, target: String) -> Material:
	var made: Material = HubRoomParts.material(spec.materials[spec.surfaces[surface]], true)
	if target != "":
		Skins.dress(made, target)
	return made
