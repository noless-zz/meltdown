class_name XrRigMounts
extends XROrigin3D

## The parts the player rig hangs under its origin and only places each
## frame: the ship's headlight and the aim ray, with the node names and eye
## height they need. Split from `xr_rig.gd` (#2148) so the rig stays under the
## 300-line limit (DEV-1) as the hold screen and co-op add to what it wires
## up. `xr_rig.gd` extends this class, so every name here is still reached
## through the rig and no caller changes.
##
## The ship's headlight hangs under the rig origin (#609, `Headlight`). It is
## fixed to the ship, not the head, so it sits where the cockpit frame sits:
## at the recentred head point, which is the ship's centre with the ship's
## axes. The main scene places the frame there every frame before the rig
## runs, so the rig only copies that placement.

## Logs what the runtime offers for controller models (#145).
const REPORT_NAME: String = "RenderModelReport"
const CAMERA_NAME: String = "Camera"
## The authored eye height, used for the headlight before any cockpit frame
## exists (a rig built on its own, as the tests do).
const DEFAULT_EYE_HEIGHT_M: float = 1.6


## The ship's headlight, or null before `build`.
func headlight() -> Headlight:
	return get_node_or_null(Headlight.NODE_NAME) as Headlight


## The ship's centre and axes in the rig's space: the cockpit frame's
## placement when the rig has one, otherwise the authored eye point facing -Z.
func ship_frame() -> Transform3D:
	for child: Node in get_children():
		if child is CockpitFrame:
			return (child as CockpitFrame).transform
	return Transform3D(Basis.IDENTITY, Vector3(0.0, DEFAULT_EYE_HEIGHT_M, 0.0))


## Puts the headlight on the ship for this frame, its tilt eased over `delta`
## seconds towards the travel `HeadlightFollow` handed it (#1778). View only:
## reads the frame the main scene placed, writes nothing but the light's own
## transform and tilt.
func place_headlight(delta: float = 0.0) -> void:
	var lamp: Headlight = headlight()
	if lamp != null:
		lamp.ease_tilt(delta)
		lamp.place(ship_frame())


## The aim ray, or null before `build`.
func aim_ray() -> AimRay:
	return get_node_or_null(AimRay.NODE_NAME) as AimRay


## Draws the aim ray from the right controller, the one the hub and the shaft
## choice select with, while it is tracked and pointing selects or the dev menu
## is open (#1451, #1508); in flight it hides.
func point_ray() -> void:
	var ray: AimRay = aim_ray()
	if ray != null:
		var held: Dictionary = AimHand.pose_on(self)  # The left controller in left-handed mode (#1470).
		ray.follow(self, held["aim"], bool(held["tracked"]))


## The node that logs the runtime's render models, or null before `build`.
func render_model_report() -> RenderModelReport:
	return get_node_or_null(REPORT_NAME) as RenderModelReport
