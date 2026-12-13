class_name ViewCone
extends RefCounted

## Where the eye looks, as a cone, so a view can skip per-frame work for what
## lies well outside it (#2237, PRF-2, PRF-8): the stress scene's view update
## was 9.65 ms mean on the headset, and repainting robots behind the pilot was
## part of it. The engine already culls what it draws; this only spares the
## script work done for things nobody can see this frame.
##
## The cone is deliberately wider than any eye's field of view: the Quest 3
## sees about 55 degrees off centre on its widest side, and both eyes share one
## cone from the camera, so `HALF_ANGLE_DEG` leaves a wide margin and nothing
## that one eye could see is ever outside it. Something that enters the cone
## is drawn in full on that same frame. View only: it reads poses and writes
## nothing (ARC-3, MP-2).

const HALF_ANGLE_DEG: float = 80.0

## The eye, in the space of the view that uses the cone.
var eye: Vector3 = Vector3.ZERO
## Where the eye looks, unit length, in the same space.
var forward: Vector3 = Vector3.FORWARD
var half_angle: float = deg_to_rad(HALF_ANGLE_DEG)


func _init(p_eye: Vector3 = Vector3.ZERO, p_forward: Vector3 = Vector3.FORWARD) -> void:
	eye = p_eye
	forward = p_forward.normalized() if p_forward.length_squared() > 1e-12 else Vector3.FORWARD


## The cone of a camera whose transform in the view's space is `camera`: it
## looks along its own -Z.
static func of_camera(camera: Transform3D) -> ViewCone:
	return ViewCone.new(camera.origin, -camera.basis.z)


## Whether any part of a sphere of `radius` at `point` may lie inside the cone.
## A null cone holds everything.
static func holds(cone: ViewCone, point: Vector3, radius: float) -> bool:
	if cone == null:
		return true
	var offset: Vector3 = point - cone.eye
	var distance: float = offset.length()
	if distance <= radius or distance < 1e-6:
		return true
	var off_axis: float = acos(clampf(offset.dot(cone.forward) / distance, -1.0, 1.0))
	return off_axis <= cone.half_angle + asin(clampf(radius / distance, 0.0, 1.0))
