class_name BaseWalkFloor
extends RefCounted

## Where the pilot's body may stand at the home base (#1774, part 7 of #1757;
## CMF-8, CRW-2): on the room's walkable floor (`HubRoomFloor`'s areas, which
## end at the walls and pass through the tavern doorway's opening), clear of
## every drawn thing that reaches into the body's height band
## (`BaseWalkBlocks`: the room's pieces, the ship on its cradle and the
## stations' consoles). All in plan (x, z) of room space.
##
## The body is a circle of `settings.body_radius`: every point of its rim must
## lie on some floor area, so it fits through a doorway two areas share but
## never pokes through a wall. A piece wholly under or over the band (a floor
## marking, a beam overhead) never blocks, nor does a "frame" prop (the
## doorway's frame stands outside its opening, which the floor areas already
## end at), nor an id in `settings.walk_through`. Since #2538 the floor areas
## cover the whole of each room, so only something drawn stops the walk.

## Points round the body's rim that must stand on the floor, on its edge and
## again half way in: with the rim alone a body centred on a wall's line
## could find all eight points on the floors either side of a thin wall
## (#2538), and no wall is thinner than the gap between two of these.
const RIM_POINTS: int = 8
const RIM_RINGS: Array[float] = [1.0, 0.5]
## Longest single move tested at once, metres; a longer one is split so a thin
## piece is never stepped over.
const MAX_STEP_M: float = 0.05
const SLACK_M: float = 0.0005

var settings: BaseWalkSettings
## Plan rects of the floor areas.
var areas: Array[Rect2] = []
## What stops the body, each as drawn.
var blocks: BaseWalkBlocks
## The id of each block, for a test or a log.
var block_ids: Array[String] = []


func _init(spec: HubRoomSpec, places: HubPlaces, p_settings: BaseWalkSettings) -> void:
	settings = p_settings
	blocks = BaseWalkBlocks.new(settings.body_radius)
	for area: Dictionary in spec.floor_areas:
		areas.append(area["rect"])
	var floor_y: float = -spec.eye_height
	var band: Vector2 = Vector2(floor_y + settings.body_band.x, floor_y + settings.body_band.y)
	for piece: Dictionary in spec.props + spec.details:
		if piece["shape"] == "frame" or settings.walk_through.has(str(piece["id"])):
			continue
		blocks.add_piece(piece, band)
	if not spec.ship.is_empty():
		blocks.add_ship(spec.ship, ShipLook.load_file().look, band)
	if places != null and settings.console_half > 0.0:
		for place: Dictionary in places.places:
			if place["on_wall"]:
				continue  # No console stands there (#2753).
			blocks.add_square("console_%s" % place["station"], place["console"], settings.console_half)
	block_ids = blocks.ids()


## True when the body centred at `at` stands wholly on the floor and clear of every block.
func can_stand(at: Vector2) -> bool:
	if not _on_floor(at):
		return false
	for ring: float in RIM_RINGS:
		for i: int in RIM_POINTS:
			if not _on_floor(at + Vector2.from_angle(TAU * i / RIM_POINTS) * settings.body_radius * ring):
				return false
	return blocks.refusing(at) < 0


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

