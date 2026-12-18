class_name AcceptanceWallView
extends RefCounted

## Where the `wall_centres` check's pictures were drawn from, and which part of
## each picture it judges (#2238, LGT-1, GFX-1, GFX-2, DEV-6).
##
## On the headset the picture comes from the left-eye mirror (#1935): a camera
## at the left eye with that eye's off-axis frustum. The judged area used to be
## projected with the main camera's own projection at the head's pose, so on
## the headset it landed left of and above the part of the wall the step meant,
## and the headlight's spot sat off its middle (the owner's pictures of 16 Dec).
## The area is now projected with whatever drew the picture (`drawn_with`).
##
## The headlight picture is judged on the spot itself: the wall's middle share
## clipped to the square inside the lamp's cone where it meets the wall. The
## room's middle third (7 x 5.3 m at 4 m) is wider than the spot, so most of it
## was wall the lamp does not reach, and the step judged that dark rim as the
## face's form under the lamp. The edge-light picture still judges the middle
## share, which is what the strips must light.
##
## The comfort vignette (CMF-1) is a quad drawn in clip space under the camera,
## so it darkens every picture's rim whenever the ship was turning when the
## replay ended. `hide_vignettes` hides its renderer instances for the draw
## only; the node, its strength and the preset are left as they are (CMF-6).
##
## Only the view is read; nothing here touches the session (ARC-1, MP-2).

const VIGNETTE_NODE: String = "Vignette"
## What a view's projection and pose came from, said in the report (#2586).
const DRAWN_BY_MIRROR: String = "left-eye mirror"
const DRAWN_BY_MAIN: String = "main camera"


## {"projection", "pose", "drawn_by"} (pose in the same space as `pose`) that
## drew `image`: the eye mirror's when the picture was read from it, else
## `camera`'s own.
static func drawn_with(camera: Camera3D, pose: Transform3D, image: Image) -> Dictionary:
	var mirror: AcceptanceEyeMirror = AcceptanceEyeImage.mirror
	if image != null and AcceptanceEyeImage.source_of(image) == AcceptanceEyeMirror.SOURCE \
			and mirror != null and is_instance_valid(mirror):
		var eye: Dictionary = mirror.eye_view(camera)
		if not eye.is_empty():
			return eye_pose(pose, eye["eye_in_camera"], eye["projection"])
	return {"projection": camera.get_camera_projection(), "pose": pose, "drawn_by": DRAWN_BY_MAIN}


## The view of an eye at `eye_in_camera` from a camera posed at `pose`.
static func eye_pose(pose: Transform3D, eye_in_camera: Transform3D, projection: Projection) -> Dictionary:
	return {"projection": projection, "pose": pose * eye_in_camera, "drawn_by": DRAWN_BY_MIRROR}


## The part of `wall` judged in the edge-light picture, in metres from the
## wall's centre: {"left", "right", "low", "high"}.
static func middle_part(wall: Dictionary, share: float) -> Dictionary:
	var half_width: float = float(wall["width"]) * share * 0.5
	var half_height: float = float(wall["height"]) * share * 0.5
	return {"left": -half_width, "right": half_width, "low": -half_height, "high": half_height}


## The part judged in the headlight picture: `middle_part` clipped to the
## square inside the cone of a lamp `drop_m` below the eye, `distance_m` from
## the wall, aimed straight at it with a cone of `angle_deg` (half angle).
static func spot_part(wall: Dictionary, share: float, distance_m: float, drop_m: float, angle_deg: float) -> Dictionary:
	var middle: Dictionary = middle_part(wall, share)
	var half: float = distance_m * tan(deg_to_rad(clampf(angle_deg, 1.0, 89.0))) / sqrt(2.0)
	return {"left": maxf(float(middle["left"]), -half), "right": minf(float(middle["right"]), half),
		"low": maxf(float(middle["low"]), -drop_m - half), "high": minf(float(middle["high"]), -drop_m + half)}


## `part` of `wall` (both in the level's space, as `middle_part` gives it) as a
## rectangle of a picture of `size` drawn by `view` (`drawn_with`).
static func rect(view: Dictionary, wall: Dictionary, part: Dictionary, size: Vector2i) -> Rect2i:
	var projection: Projection = view["projection"]
	var to_eye: Transform3D = (view["pose"] as Transform3D).affine_inverse()
	var low: Vector2 = Vector2(INF, INF)
	var high: Vector2 = Vector2(-INF, -INF)
	for u: String in ["left", "right"]:
		for v: String in ["low", "high"]:
			var corner: Vector3 = wall["centre"] + wall["along"] * float(part[u]) + Vector3.UP * float(part[v])
			var point: Vector3 = to_eye * corner
			var clip: Vector4 = projection * Vector4(point.x, point.y, point.z, 1.0)
			var ndc: Vector2 = Vector2(clip.x, clip.y) / maxf(clip.w, 1e-4)
			var pixel: Vector2 = Vector2((ndc.x + 1.0) * 0.5 * size.x, (1.0 - ndc.y) * 0.5 * size.y)
			low = low.min(pixel)
			high = high.max(pixel)
	var found: Rect2i = Rect2i(Vector2i(low.floor()), Vector2i((high - low).ceil())).intersection(Rect2i(Vector2i.ZERO, size))
	return found if found.size.x > 0 and found.size.y > 0 else Rect2i(size / 3, size / 3)


## Every comfort vignette under `root`.
static func vignettes(root: Node) -> Array[MeshInstance3D]:
	var found: Array[MeshInstance3D] = []
	if root == null:
		return found
	for node: Node in root.find_children(VIGNETTE_NODE, "MeshInstance3D", true, false):
		found.append(node as MeshInstance3D)
	return found


## Hides (`hidden`) or shows again as their nodes say each vignette's renderer
## instance; no node, strength or preset changes.
static func hide_vignettes(quads: Array[MeshInstance3D], hidden: bool) -> void:
	for quad: MeshInstance3D in quads:
		if is_instance_valid(quad):
			RenderingServer.instance_set_visible(quad.get_instance(), false if hidden else quad.is_visible_in_tree())
