class_name BaseWalkFloor
extends RefCounted

## Where the pilot's body may stand at the home base (#1774, part 7 of #1757;
## CMF-8, CRW-2): on the room's walkable floor (`HubRoomFloor`'s areas, which
## end at the walls and pass through the tavern doorway's opening), clear of
## every room piece that reaches into the body's height band, and clear of the
## stations' consoles. All in plan (x, z) of room space.
##
## The body is a circle of `settings.body_radius`: every point of its rim must
## lie on some floor area, so it fits through a doorway two areas share but
## never pokes through a wall. A piece of the room blocks with the plan box
## around it, grown by the radius; a piece wholly under or over the band (a
## floor marking, a beam overhead) never blocks, nor does a "frame" prop (the
## doorway's frame stands outside its opening, which the floor areas already
## end at), nor an id in `settings.walk_through`.

## Points round the body's rim that must stand on the floor.
const RIM_POINTS: int = 8
## Longest single move tested at once, metres; a longer one is split so a thin
## piece is never stepped over.
const MAX_STEP_M: float = 0.05
const SLACK_M: float = 0.0005

var settings: BaseWalkSettings
## Plan rects of the floor areas.
var areas: Array[Rect2] = []
## Plan rects that stop the body's centre: each blocking piece's box grown by the radius.
var blocks: Array[Rect2] = []
## The id of each rect in `blocks`, for a test or a log.
var block_ids: Array[String] = []


func _init(spec: HubRoomSpec, places: HubPlaces, p_settings: BaseWalkSettings) -> void:
	settings = p_settings
	for area: Dictionary in spec.floor_areas:
		areas.append(area["rect"])
	var floor_y: float = -spec.eye_height
	for piece: Dictionary in spec.props + spec.details:
		if piece["shape"] == "frame" or settings.walk_through.has(str(piece["id"])):
			continue
		var box: AABB = _box(piece)
		if box.end.y <= floor_y + settings.body_band.x or box.position.y >= floor_y + settings.body_band.y:
			continue
		_block(Rect2(box.position.x, box.position.z, box.size.x, box.size.z), str(piece["id"]))
	if places != null and settings.console_half > 0.0:
		var half: Vector2 = Vector2.ONE * settings.console_half
		for place: Dictionary in places.places:
			_block(Rect2((place["console"] as Vector2) - half, half * 2.0), "console_%s" % place["station"])


## True when the body centred at `at` stands wholly on the floor and clear of every block.
func can_stand(at: Vector2) -> bool:
	if not _on_floor(at):
		return false
	for i: int in RIM_POINTS:
		if not _on_floor(at + Vector2.from_angle(TAU * i / RIM_POINTS) * settings.body_radius):
			return false
	for block: Rect2 in blocks:
		if block.has_point(at):
			return false
	return true


## Where the body ends when it tries to go from `from` to `to`: along the way
## as far as it may stand, sliding along a wall or prop it meets (the part of
## the move along it is kept). `from` itself is returned when nothing fits.
func slide(from: Vector2, to: Vector2) -> Vector2:
	var steps: int = maxi(1, ceili(from.distance_to(to) / MAX_STEP_M))
	var delta: Vector2 = (to - from) / steps
	var at: Vector2 = from
	for i: int in steps:
		if can_stand(at + delta):
			at += delta
		elif not is_zero_approx(delta.x) and can_stand(at + Vector2(delta.x, 0.0)):
			at += Vector2(delta.x, 0.0)
		elif not is_zero_approx(delta.y) and can_stand(at + Vector2(0.0, delta.y)):
			at += Vector2(0.0, delta.y)
	return at


func _on_floor(point: Vector2) -> bool:
	for area: Rect2 in areas:
		if area.grow(SLACK_M).has_point(point):
			return true
	return false


func _block(rect: Rect2, id: String) -> void:
	blocks.append(rect.grow(settings.body_radius))
	block_ids.append(id)


## The room-space box around `piece` ({"shape", "size", "position", "rotation"}), turned as it stands.
static func _box(piece: Dictionary) -> AABB:
	var size: Vector3 = piece["size"]
	return HubRoomDetails.placed(piece) * AABB(-size * 0.5, size)
