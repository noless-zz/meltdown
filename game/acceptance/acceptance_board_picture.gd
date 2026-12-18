class_name AcceptanceBoardPicture
extends RefCounted

## Whether a flat board in the scene really shows in a picture of it (#2652,
## DEV-6, CRW-2): points spread over a part of the board's face are looked up
## in the picture where that part is drawn, and the part fails when they are
## all one flat colour. A check that only reads the scene's nodes passes while
## its picture shows a black shape, as `log_billboard` did.
##
## Looking up points of the face, not a rectangle of the picture, keeps the
## wall around a board seen at an angle out of the judgement. What is flat is
## `view_not_flat`'s measure with its numbers (`view_flat.json`, ARC-4).
##
## Only the picture is read; nothing here touches the session (ARC-1).

## Points along each side of the judged part.
const GRID: int = 64
## The least share of a part's points that must lie in the picture to judge it.
const LEAST_SEEN: float = 0.25


## The colours of `image` at points spread over `part` (metres on the face,
## x along it and y up) of a board's face at `face` (its +z towards the
## reader), as drawn by `view` (`AcceptanceWallView.drawn_with`, in the same
## space as `face`). Points outside the picture or behind the eye are left out.
static func colours(image: Image, view: Dictionary, face: Transform3D, part: Rect2) -> PackedColorArray:
	var found: PackedColorArray = PackedColorArray()
	var projection: Projection = view["projection"]
	var to_eye: Transform3D = (view["pose"] as Transform3D).affine_inverse() * face
	for row: int in GRID:
		for column: int in GRID:
			var on_face: Vector2 = part.position + part.size * (Vector2(column, row) + Vector2(0.5, 0.5)) / float(GRID)
			var point: Vector3 = to_eye * Vector3(on_face.x, on_face.y, 0.0)
			var clip: Vector4 = projection * Vector4(point.x, point.y, point.z, 1.0)
			if clip.w <= 0.0:
				continue
			var pixel: Vector2i = Vector2i(Vector2((clip.x / clip.w + 1.0) * 0.5 * image.get_width(),
				(1.0 - clip.y / clip.w) * 0.5 * image.get_height()).floor())
			if Rect2i(Vector2i.ZERO, image.get_size()).has_point(pixel):
				found.append(image.get_pixelv(pixel))
	return found


## {"seen" (the share of the part's points in the picture), "stddev",
## "colours", "flat"} for `found` (`colours`), by `limits`' numbers. With under
## `LEAST_SEEN` of the part in the picture only "seen" is given.
static func measure(found: PackedColorArray, limits: AcceptanceViewFlatCheck) -> Dictionary:
	var share: float = float(found.size()) / float(GRID * GRID)
	var measured: Dictionary = {"seen": snappedf(share, 0.01)}
	if share < LEAST_SEEN:
		return measured
	var side: int = int(sqrt(float(found.size())))
	var packed: Image = Image.create(side, side, false, Image.FORMAT_RGB8)
	for i: int in side * side:
		packed.set_pixel(i % side, i / side, found[i])
	measured.merge(AcceptanceViewFlatCheck.measure(packed, side, limits.colour_levels))
	measured["flat"] = float(measured["stddev"]) < limits.flat_stddev_below \
		and int(measured["colours"]) < limits.flat_colours_below
	return measured


## What is wrong with the part called `what` measured as `measured`, or "".
static func problem(what: String, measured: Dictionary) -> String:
	if not measured.has("flat"):
		return "only %d%% of %s is in the picture" % [roundi(float(measured["seen"]) * 100.0), what]
	if bool(measured["flat"]):
		return "%s is one flat colour in the picture (luminance spread %.4f, %d colours)" % [what,
			measured["stddev"], measured["colours"]]
	return ""
