class_name WatchCamera
extends RefCounted

## Where the camera that watches a teammate stands and looks (#3195, MP-10):
## behind the ship, in its seat or ahead of it (`WatchCameraLook`). The place is
## for a picture on a screen; the watcher's own view never moves (CMF-8).
##
## Works only from the poses, the room and the time it is handed; it holds no
## session and writes no state (MP-2).
##
## The camera hangs on a line from the ship and slides in along it when
## something solid is in the way (`WatchCameraRoom.reach`). As the line starts
## at the ship's own place each time, a ship that jumps takes the camera along
## and never drags it through rock, and as the camera's direction does not
## depend on how far in it is, the ship keeps its place in the picture.

## Nearer to straight up or down than this (the nose's height as a unit vector),
## the nose gives no usable horizon and the camera keeps the one it has.
const STEEP: float = 0.985

var look: Dictionary = {}

## The frame a level view hangs in: the ship's nose, smoothed, without its roll.
var _frame: Quaternion = Quaternion.IDENTITY
## How far from the ship the camera stands, metres.
var _distance: float = 0.0
var _ship: int = -1
var _view: String = ""


func _init(p_look: Dictionary = {}) -> void:
	look = WatchCameraLook.load_file() if p_look.is_empty() else p_look


## The camera's pose `delta` seconds after the last call, watching ship `ship`,
## drawn at `pose`, in `view` (one of `WatchCameraLook.VIEWS`). It cuts on the
## first call and when `ship` or `view` changes; else it follows.
func follow(room: WatchCameraRoom, ship: int, pose: Transform3D, view: String, delta: float) -> Transform3D:
	var cut: bool = ship != _ship or view != _view
	_ship = ship
	_view = view
	var place: Dictionary = look[WatchCameraLook.VIEWS_KEY][view]
	var ship_turn: Quaternion = pose.basis.get_rotation_quaternion()
	if not place[WatchCameraLook.LEVEL_KEY]:
		_frame = ship_turn
	elif cut:
		_frame = _levelled(ship_turn, ship_turn)
	else:
		_frame = _turned(_frame, _levelled(ship_turn, _frame), delta)
	var offset: Vector3 = _frame * (place[WatchCameraLook.OFFSET_KEY] as Vector3)
	var full: float = offset.length()
	var room_m: float = full * room.reach(pose.origin, pose.origin + offset) if full > 0.0 else 0.0
	# In at once, or it would be in rock; back out slowly, or it would flicker
	# in and out past every pillar and door.
	_distance = room_m if cut else minf(room_m, _distance + float(look["back_out_m_per_s"]) * delta)
	var aim: Basis = Basis(_frame) * Basis.from_euler(Vector3(
			deg_to_rad(place["pitch_deg"]), deg_to_rad(place["yaw_deg"]), 0.0))
	return Transform3D(aim, pose.origin + offset.normalized() * _distance)


## How far the camera stands from the ship, metres. The one drawing the picture
## may hide a ship the camera has been pushed into.
func distance() -> float:
	return _distance


## `ship_turn`'s nose with the horizon level, or with the horizon of `kept`
## when the nose points so steeply that there is none.
static func _levelled(ship_turn: Quaternion, kept: Quaternion) -> Quaternion:
	var nose: Vector3 = ship_turn * Vector3.FORWARD
	if absf(nose.y) < STEEP:
		return Basis.looking_at(nose, Vector3.UP).get_rotation_quaternion()
	var up: Vector3 = kept * Vector3.UP
	if absf(up.dot(nose)) > STEEP:
		# A level camera under a ship now pointing straight up or down: its up
		# lies along the nose, so tip it over by the way it looks.
		up = kept * (Vector3.BACK if nose.y > 0.0 else Vector3.FORWARD)
	return Basis.looking_at(nose, up).get_rotation_quaternion()


## `from` turned toward `to` for `delta` seconds: eased, never over the rate.
func _turned(from: Quaternion, to: Quaternion, delta: float) -> Quaternion:
	var angle: float = from.angle_to(to)
	if angle < 1e-5:
		return to
	var ease_s: float = look["turn_ease_s"]
	var share: float = 1.0 if ease_s <= 0.0 else 1.0 - exp(-delta / ease_s)
	var most: float = deg_to_rad(look["turn_deg_per_s"]) * delta
	return from.slerp(to, minf(share, most / angle)).normalized()
