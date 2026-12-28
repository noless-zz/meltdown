class_name WatchCameraRoom
extends RefCounted

## The solid things of one level that a watching camera must stay out of and
## see past (#3195, GEN-5, RUN-4): walls, the lips around openings, fallen
## debris and the intact reactor. Reads them and writes nothing (MP-2).
##
## The camera is asked for as a small ball, not a point, so that its picture
## never cuts into a wall beside it. Walls are therefore asked with every box
## shrunk by the ball's radius and everything else grown by it: a line that is
## clear for the ball's middle is then clear for the whole ball.

var clearance: float = 0.0

var _open: BoxUnion = null
var _lips: LevelLips = null
var _debris: MeltdownDebris = null
var _reactor: ReactorState = null


## `debris` and `reactor` are kept, not copied, so what falls or is destroyed
## later counts from then on. Each argument may be null for none.
func _init(walls: BoxUnion, lips: LevelLips = null, debris: MeltdownDebris = null,
		reactor: ReactorState = null, p_clearance: float = 0.25) -> void:
	clearance = p_clearance
	_open = _shrunk(walls, clearance)
	_lips = lips
	_debris = debris
	_reactor = reactor


## How far along `from`..`to`, as a fraction 0..1, the camera can stand with
## nothing solid between it and `from`.
func reach(from: Vector3, to: Vector3) -> float:
	var exit: float = LineOfSight.exit_fraction(_open, from, to)
	var nearest: float = exit if exit >= 0.0 else 1.0
	if _reactor != null:
		nearest = _nearer(nearest, _reactor.segment_entry(from, to, clearance))
	if _debris != null:
		for index: int in _debris.size():
			if _debris.is_solid(index):
				nearest = _nearer(nearest, _debris_entry(index, from, to))
	if _lips != null:
		var grown: Vector3 = Vector3.ONE * clearance
		for index: int in _lips.near(from.min(to) - grown, from.max(to) + grown):
			nearest = _nearer(nearest, DebrisShapes.box_entry(from, to, _lips.centre(index),
					_lips.half_size(index) + grown))
	return nearest


func _debris_entry(index: int, from: Vector3, to: Vector3) -> float:
	var at: Vector3 = _debris.position(index)
	if _debris.is_box(index):
		return DebrisShapes.box_entry(from, to, at, _debris.box_size(index) * 0.5 + Vector3.ONE * clearance)
	return DebrisShapes.sphere_entry(from, to, at, _debris.radius(index) + clearance)


static func _nearer(nearest: float, entry: float) -> float:
	return entry if entry >= 0.0 and entry < nearest else nearest


## `walls` with every box `by` smaller on each side; a box too narrow for that
## has no room for the camera and is left out. Null stays null, open space.
static func _shrunk(walls: BoxUnion, by: float) -> BoxUnion:
	if walls == null:
		return null
	var boxes: Array[BoxBounds] = []
	for box: BoxBounds in walls.boxes:
		var low: Vector3 = box.min_corner + Vector3.ONE * by
		var high: Vector3 = box.max_corner - Vector3.ONE * by
		if low.x < high.x and low.y < high.y and low.z < high.z:
			boxes.append(BoxBounds.new(low, high))
	return BoxUnion.new(boxes)
