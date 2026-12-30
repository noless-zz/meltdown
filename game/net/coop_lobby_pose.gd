class_name CoopLobbyPose
extends RefCounted

## How one pilot stands in a home base (#3296, COOP-7, MP-10): the place and turn
## of the head and both hands, in the room's space (metres, its origin at the
## seated eye). Only for drawing a teammate there; nothing of it is simulated (MP-2).

const HEAD: int = 0
const LEFT: int = 1
const RIGHT: int = 2
const PARTS: int = 3
## The base with its tavern hall, and an arm's length more: a hand may reach
## through a wall. `test_coop_lobby_pose` holds it to `data/hub/room.json`, which
## the drawing layer reads and this one may not.
const ROOM: AABB = AABB(Vector3(-28.6, -2.2, -15.8), Vector3(33.1, 9.0, 28.0))
## Less than this is a headset's own trembling and not worth a message.
const STILL_M: float = 0.005
const STILL_RAD: float = 0.02

var places: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO, Vector3.ZERO]
var turns: Array[Quaternion] = [Quaternion.IDENTITY, Quaternion.IDENTITY, Quaternion.IDENTITY]


## The pose of these three, or null when one is not finite, not a turn or outside the room.
static func of(head: Transform3D, left: Transform3D, right: Transform3D) -> CoopLobbyPose:
	var pose: CoopLobbyPose = CoopLobbyPose.new()
	var parts: Array[Transform3D] = [head, left, right]
	for part: int in PARTS:
		if not parts[part].is_finite() or is_zero_approx(parts[part].basis.determinant()):
			return null
		pose.places[part] = parts[part].origin
		pose.turns[part] = parts[part].basis.get_rotation_quaternion()
	return pose if pose.is_inside() else null


## Where `part` (`HEAD`, `LEFT` or `RIGHT`) is, for the view.
func at(part: int) -> Transform3D:
	return Transform3D(Basis(turns[part]), places[part])


func is_inside() -> bool:
	return places.all(func(place: Vector3) -> bool: return ROOM.has_point(place))


## Whether anything moved or turned since `other` by more than a still pilot does.
func differs(other: CoopLobbyPose) -> bool:
	for part: int in PARTS:
		if places[part].distance_to(other.places[part]) > STILL_M or turns[part].angle_to(other.turns[part]) > STILL_RAD:
			return true
	return false
