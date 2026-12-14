class_name ViewFollow
extends RefCounted

## Keeps a panel with the pilot's view (owner's request, DEV-8, CMF-8): the
## dev menu and the base's "Update available" sign used to stay where they
## opened or fixed to the base seat, so turning the head left them behind.
## Once the panel is more than `FOLLOW_DEG` from where the head looks, it
## eases back in front of the view and settles there; within that cone it
## stays still, so it never swims with every small head move. Only the
## panel moves: no view, rig or simulation state (CMF-8, ARC-3, MP-2).

## How far off the view's centre a panel may sit before it moves back.
const FOLLOW_DEG: float = 35.0
## The share of the way to its place a moving panel covers each frame.
const RATE: float = 0.15
## Close enough to its place to stop there.
const SETTLE_M: float = 0.005

## True while the panel eases back in front of the view.
var moving: bool = false


## The angle between where `head` looks and the point `at`, in degrees.
static func off_view_deg(head: Transform3D, at: Vector3) -> float:
	var to: Vector3 = at - head.origin
	if to.length() < 0.001:
		return 0.0
	return rad_to_deg((-head.basis.z).angle_to(to))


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


## The panel's pose this frame: `current` while it sits within the view
## from `head`, else a step of the way to `target`, its place in front.
func step(current: Transform3D, target: Transform3D, head: Transform3D) -> Transform3D:
	if not moving and off_view_deg(head, current.origin) > FOLLOW_DEG:
		moving = true
	if not moving:
		return current
	var next: Transform3D = current.interpolate_with(target, RATE)
	if next.origin.distance_to(target.origin) < SETTLE_M:
		moving = false
		return target
	return next
