class_name ChecklistBoardPlace
extends RefCounted

## Where the checklist board stands once the pilot has placed or pinned it
## (#2229, DEV-6, CMF-8, ARC-3), with no nodes. The owner asked to "move
## around and pin to my location so i can check off and interact": he holds
## grip on the board's top bar and drags it, and it stays where he lets go,
## upright and facing him, between `near_m` and `far_m` from his head (the
## board file's limits, ARC-4).
##
## Poses are in the rig's space, where the board hangs. At the home base the
## walk and the hops move the room around the rig (`HubHop.hang`), so:
##
## - pinned, the board keeps its pose in the rig's space, which is the
##   pilot's: it comes along at the same offset as he walks or hops; in the
##   cockpit the rig's space is the cockpit's, so it stays fixed there;
## - unpinned at the base, it keeps its pose in the room's space and stays
##   where it was put while he walks away;
## - unpinned in the cockpit there is no room, so it stays in the cockpit.
##
## It lives for the session, so a closed and reopened board comes back where
## it was. It only computes poses for the board; it moves no view and writes
## no simulation or comfort state (CMF-8, MP-2, ARC-3).

## A drag closer to the head than this to the board's middle counts as level.
const LEVEL_EPSILON: float = 0.0001

var near_m: float
var far_m: float
## Whether the pilot has dragged or pinned the board this session.
var placed: bool = false
## Whether the board keeps its offset from the pilot.
var pinned: bool = false

## The board's pose in the rig's space, or in the room's when `_in_room`.
var _pose: Transform3D = Transform3D.IDENTITY
var _in_room: bool = false
## While a drag lasts: how far along the aim the grabbed point is, and where
## on the board's face it is (board space, z 0).
var _dragging: bool = false
var _grab_along: float = 0.0
var _grab_on_face: Vector3 = Vector3.ZERO


func _init(p_near_m: float, p_far_m: float) -> void:
	near_m = p_near_m
	far_m = maxf(p_near_m, p_far_m)


## True when `pose_in_rig` has a place for the board: it was placed, and an
## unpinned place in a room is used only while the room is there.
func has_pose(at_base: bool) -> bool:
	return placed and (not _in_room or at_base)


## The board's pose in the rig's space, `room` being the room's transform
## under the rig (used only at the base for an unpinned board).
func pose_in_rig(room: Transform3D) -> Transform3D:
	return room * _pose if _in_room else _pose


## Keeps the board at `pose` (rig space): in the room's space when unpinned
## at the base, else in the rig's.
func place_at(pose: Transform3D, room: Transform3D, at_base: bool) -> void:
	placed = true
	_in_room = at_base and not pinned
	_pose = room.affine_inverse() * pose if _in_room else pose


## Pins or unpins the board where it stands now, `pose` (rig space).
func set_pinned(on: bool, pose: Transform3D, room: Transform3D, at_base: bool) -> void:
	pinned = on
	place_at(pose, room, at_base)


func dragging() -> bool:
	return _dragging


## Starts a drag: the aim (rig space) holds the board, at `board` (rig space),
## by the point `hit` (rig space) on its face.
func grab(aim: Transform3D, board: Transform3D, hit: Vector3) -> void:
	_dragging = true
	_grab_along = maxf(aim.origin.distance_to(hit), near_m)
	var on_face: Vector3 = board.affine_inverse() * hit
	_grab_on_face = Vector3(on_face.x, on_face.y, 0.0)


## The board's pose while dragged by `aim`, with the head at `head` (both rig
## space): the grabbed point stays on the aim, the board stands upright and
## faces the head, and its middle stays between `near_m` and `far_m` from it.
func drag(aim: Transform3D, head: Transform3D) -> Transform3D:
	var held: Vector3 = aim.origin + (-aim.basis.z).normalized() * _grab_along
	var facing: Basis = facing_from(head.origin, held, head)
	return within_limits(Transform3D(facing, held - facing * _grab_on_face), head)


## Ends a drag and keeps the board at `pose` (rig space).
func drop(pose: Transform3D, room: Transform3D, at_base: bool) -> void:
	_dragging = false
	place_at(pose, room, at_base)


## Leaves a drag without placing, as when the board closes mid-drag.
func cancel() -> void:
	_dragging = false


## `pose` moved along the line from the head so its middle is between
## `near_m` and `far_m`, turned to face the head again.
func within_limits(pose: Transform3D, head: Transform3D) -> Transform3D:
	var out: Vector3 = pose.origin - head.origin
	var length: float = out.length()
	var direction: Vector3 = out / length if length > LEVEL_EPSILON else -head.basis.z.normalized()
	var centre: Vector3 = head.origin + direction * clampf(length, near_m, far_m)
	return Transform3D(facing_from(head.origin, centre, head), centre)


## An upright basis at `at` whose face (+z) looks back at `eye` across the
## floor; straight above or below the eye it keeps the head's heading.
static func facing_from(eye: Vector3, at: Vector3, head: Transform3D) -> Basis:
	var away: Vector3 = at - eye
	away.y = 0.0
	if away.length() < LEVEL_EPSILON:
		away = -head.basis.z
		away.y = 0.0
	if away.length() < LEVEL_EPSILON:
		away = Vector3.FORWARD
	return Basis.looking_at(away.normalized(), Vector3.UP)
