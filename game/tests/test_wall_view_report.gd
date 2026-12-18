extends RefCounted

## What the `wall_centres` check judged (#2586, LGT-1, GFX-1, GFX-2, DEV-6,
## DEV-8). The headset failed both steps far from the simulator's numbers and
## the report could not say why: each picture must name its source, its size
## and the judged rectangle, an outlined copy must be saved beside it, and a
## picture of the mirror's own size and off-axis eye must still be judged on
## the lit spot.

const MAIN_SIZE: Vector2i = Vector2i(1152, 648)
## The mirror is 840 px wide and as tall as the eye's frustum (`AcceptanceEyeMirror.pixel_size`).
const MIRROR_SIZE: Vector2i = Vector2i(840, 912)
## A left eye's off-axis frustum at the near plane, 0.09 by 0.0977 m: the mirror's aspect.
const EYE_LEFT: float = -0.06
const EYE_RIGHT: float = 0.03
const EYE_BOTTOM: float = -0.05
const EYE_TOP: float = 0.0477
const NEAR: float = 0.05
const EYE_OFFSET_M: float = -0.032
const DISTANCE_M: float = 4.0
const DROP_M: float = 0.25
const ANGLE_DEG: float = 32.0
const SHARE: float = 0.3333
const DARK: float = 0.05
const LIT: float = 0.8
const CHECK_SCRIPT: String = "res://acceptance/checks/wall_centres_check.gd"


func _wall() -> Dictionary:
	return {"box": 0, "centre": Vector3.ZERO, "normal": Vector3(0.0, 0.0, 1.0), "along": Vector3.RIGHT,
		"width": 21.0, "height": 16.0, "depth": 30.0}


func _head() -> Transform3D:
	return Transform3D(Basis.IDENTITY, Vector3(0.0, 0.0, DISTANCE_M)).looking_at(Vector3.ZERO, Vector3.UP)


func _grey(size: Vector2i, value: float) -> Image:
	var image: Image = Image.create(size.x, size.y, false, Image.FORMAT_RGBA8)
	image.fill(Color(value, value, value, 1.0))
	return image


## Where the left eye draws a wall point, worked out from the frustum's edges
## directly rather than through `AcceptanceWallView.rect`'s matrix.
func _eye_pixel(point: Vector3) -> Vector2:
	var local: Vector3 = point - Vector3(EYE_OFFSET_M, 0.0, DISTANCE_M)
	var x: float = NEAR * local.x / -local.z
	var y: float = NEAR * local.y / -local.z
	return Vector2((x - EYE_LEFT) / (EYE_RIGHT - EYE_LEFT) * MIRROR_SIZE.x,
		(EYE_TOP - y) / (EYE_TOP - EYE_BOTTOM) * MIRROR_SIZE.y)


func test_the_report_names_source_size_and_judged_rectangle() -> String:
	var image: Image = _grey(MAIN_SIZE, 0.2)
	image.set_meta(AcceptanceEyeImage.META_SOURCE, AcceptanceEyeImage.SOURCE_VIEWPORT)
	var view: Dictionary = {"projection": Projection.create_perspective(70.0, 16.0 / 9.0, 0.05, 100.0), "pose": _head(),
		"drawn_by": AcceptanceWallView.DRAWN_BY_MAIN}
	var area: Rect2i = Rect2i(400, 200, 300, 180)
	var judged: Dictionary = AcceptanceWallViewReport.fields(image, view, area)
	if not str(judged["source"]).begins_with(AcceptanceWallView.DRAWN_BY_MAIN) \
			or not str(judged["source"]).contains(AcceptanceEyeImage.SOURCE_VIEWPORT):
		return "the main viewport's picture reports its source as \"%s\"" % judged["source"]
	if judged["picture_size"] != [MAIN_SIZE.x, MAIN_SIZE.y] or judged["judged_rect"] != [400, 200, 300, 180]:
		return "the report gave size %s and rectangle %s" % [judged["picture_size"], judged["judged_rect"]]
	var said: String = AcceptanceWallViewReport.text(judged)
	for part: String in ["1152 x 648 px", "judged x 400 y 200, 300 x 180 px"]:
		if not said.contains(part):
			return "the step message \"%s\" leaves out \"%s\"" % [said, part]
	var mirrored: Image = _grey(MIRROR_SIZE, 0.2)
	mirrored.set_meta(AcceptanceEyeImage.META_SOURCE, AcceptanceEyeMirror.SOURCE)
	var eye: Dictionary = AcceptanceWallView.eye_pose(_head(), Transform3D.IDENTITY, view["projection"])
	var from_mirror: Dictionary = AcceptanceWallViewReport.fields(mirrored, eye, area)
	if from_mirror["source"] != AcceptanceWallView.DRAWN_BY_MIRROR or from_mirror["projected_with"] != AcceptanceWallView.DRAWN_BY_MIRROR:
		return "the mirror's picture reports source \"%s\", projected with \"%s\"" % [from_mirror["source"], from_mirror["projected_with"]]
	if AcceptanceWallViewReport.fields(_grey(MAIN_SIZE, 0.2), view, area)["source"] != AcceptanceWallViewReport.UNTAGGED:
		return "a picture no source tagged should say so"
	return ""


func test_the_judged_rectangle_is_saved_outlined_beside_the_picture() -> String:
	var name: String = AcceptanceWallViewReport.overlay_name("wall_centres_g2", "headlight")
	if name != "wall_centres_g2_headlight_judged.png":
		return "the outlined copy is named %s" % name
	var image: Image = _grey(MIRROR_SIZE, 0.3)
	var area: Rect2i = Rect2i(300, 350, 200, 150)
	var outlined: Image = AcceptanceWallViewReport.overlay(image, area)
	if outlined.get_size() != image.get_size():
		return "the outlined copy is %s, the picture %s" % [outlined.get_size(), image.get_size()]
	for corner: Vector2i in [area.position, area.end - Vector2i.ONE, Vector2i(area.position.x, area.end.y - 1)]:
		if not outlined.get_pixelv(corner).is_equal_approx(AcceptanceWallViewReport.OUTLINE_COLOUR):
			return "the outline is missing at %s" % corner
	var middle: Vector2i = area.position + area.size / 2
	if not outlined.get_pixelv(middle).is_equal_approx(image.get_pixelv(middle)):
		return "the outline painted over the judged area's middle"
	if not outlined.get_pixel(10, 10).is_equal_approx(image.get_pixel(10, 10)):
		return "the outline changed the picture outside the rectangle"
	if image.get_pixelv(area.position).is_equal_approx(AcceptanceWallViewReport.OUTLINE_COLOUR):
		return "drawing the outline changed the picture itself"
	var source: String = FileAccess.get_file_as_string(CHECK_SCRIPT)
	if not source.contains("AcceptanceWallViewReport.overlay_name(step.id, condition)") or not source.contains("\"judged_shot\""):
		return "the check does not save the outlined copy beside each picture"
	return ""


func test_a_mirror_sized_off_axis_picture_is_judged_on_the_lit_spot() -> String:
	var wall: Dictionary = _wall()
	var spot: Dictionary = AcceptanceWallView.spot_part(wall, SHARE, DISTANCE_M, DROP_M, ANGLE_DEG)
	# Paint the lamp's circle where the left eye sees it, from the frustum's edges.
	var centre: Vector2 = _eye_pixel(Vector3(0.0, -DROP_M, 0.0))
	var radius: float = _eye_pixel(Vector3(DISTANCE_M * tan(deg_to_rad(ANGLE_DEG)), -DROP_M, 0.0)).x - centre.x
	var picture: Image = _grey(MIRROR_SIZE, DARK)
	for y: int in MIRROR_SIZE.y:
		var dy: float = float(y) + 0.5 - centre.y
		if absf(dy) >= radius:
			continue
		var half: float = sqrt(radius * radius - dy * dy)
		var from: int = maxi(0, roundi(centre.x - half))
		picture.fill_rect(Rect2i(from, y, mini(MIRROR_SIZE.x, roundi(centre.x + half)) - from, 1), Color(LIT, LIT, LIT, 1.0))
	picture.set_meta(AcceptanceEyeImage.META_SOURCE, AcceptanceEyeMirror.SOURCE)
	var eye: Projection = Projection.create_frustum(EYE_LEFT, EYE_RIGHT, EYE_BOTTOM, EYE_TOP, NEAR, 100.0)
	var view: Dictionary = AcceptanceWallView.eye_pose(_head(), Transform3D(Basis.IDENTITY, Vector3(EYE_OFFSET_M, 0.0, 0.0)), eye)
	var area: Rect2i = AcceptanceWallView.rect(view, wall, spot, picture.get_size())
	var middle: Vector2 = Vector2(area.position) + Vector2(area.size) * 0.5
	if middle.distance_to(centre) > 3.0:
		return "the judged rectangle %s is centred at %s; the lamp's spot is drawn at %s" % [area, middle, centre]
	var got: Dictionary = AcceptanceWallStats.stats(picture, area)
	if float(got["mean"]) < LIT - 0.02:
		return "the judged rectangle %s has mean %.3f: it reaches past the lit spot (%.2f)" % [area, got["mean"], LIT]
	var judged: Dictionary = AcceptanceWallViewReport.fields(picture, view, area)
	if judged["picture_size"] != [MIRROR_SIZE.x, MIRROR_SIZE.y] or judged["source"] != AcceptanceWallView.DRAWN_BY_MIRROR:
		return "the mirror's picture reports %s" % judged
	return ""
