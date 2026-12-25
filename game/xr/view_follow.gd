class_name ViewFollow
extends RefCounted

## Keeps a panel with the pilot's view (owner's request, DEV-8, CMF-8): the
## dev menu and the base's "Update available" sign used to stay where they
## opened or fixed to the base seat, so turning the head left them behind.
## Once the panel is more than `FOLLOW_DEG` round the head from its place
## beside the pilot, or `FOLLOW_M` nearer or further than it, it eases back
## there and settles; until then it stays still, so it never swims with every
## small head move, and a panel whose place is off to the side can be looked
## at (#3037). Only the panel moves: no view, rig or simulation state (CMF-8,
## ARC-3, MP-2).

## How far round the head from its place a panel may sit before it moves back.
const FOLLOW_DEG: float = 35.0
## How much nearer or further than its place it may be: the pilot stepped away.
const FOLLOW_M: float = 0.35
## The share of the way to its place a moving panel covers each frame.
const RATE: float = 0.15
## Close enough to its place to stop there.
const SETTLE_M: float = 0.005

## True while the panel eases back to its place.
var moving: bool = false


## Whether a panel at `at` has been left behind, seen from `eye`, when it
## belongs at `place`.
static func is_left(eye: Vector3, at: Vector3, place: Vector3) -> bool:
	var to: Vector3 = at - eye
	var want: Vector3 = place - eye
	if absf(to.length() - want.length()) > FOLLOW_M:
		return true
	return to.length() > 0.001 and want.length() > 0.001 and rad_to_deg(to.angle_to(want)) > FOLLOW_DEG


## `head` turned about the room's up to look where `head` does across the
## floor, kept upright: the yaw of the view without its pitch or roll.
static func level(head: Transform3D) -> Transform3D:
	var forward: Vector3 = -head.basis.z
	var flat: Vector3 = Vector3(forward.x, 0.0, forward.z)
	if flat.length() < 0.001:
		# Looking straight down the head's top points ahead; straight up, behind.
		var top: Vector3 = head.basis.y if forward.y < 0.0 else -head.basis.y
		flat = Vector3(top.x, 0.0, top.z)
	if flat.length() < 0.001:
		flat = Vector3.FORWARD
	return Transform3D(Basis.looking_at(flat.normalized(), Vector3.UP), head.origin)


## Stops any move under way; the next `step` starts from rest.
func reset() -> void:
	moving = false


## The panel's pose this frame: `current` while it is not left behind, else a
## step of the way to `target`, its place beside the pilot for `head`.
func step(current: Transform3D, target: Transform3D, head: Transform3D) -> Transform3D:
	if not moving and is_left(head.origin, current.origin, target.origin):
		moving = true
	if not moving:
		return current
	var next: Transform3D = current.interpolate_with(target, RATE)
	if next.origin.distance_to(target.origin) < SETTLE_M:
		moving = false
		return target
	return next
