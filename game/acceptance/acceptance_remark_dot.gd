class_name AcceptanceRemarkDot
extends RefCounted

## Whether the red dot of a recording remark (`RemarkMark`) shows in a picture
## (#2901, DEV-7, DEV-6, decision record 0005). The dot's node was visible at
## the base all along while the base's camera left its layer out, so only the
## picture says whether the pilot sees it.
##
## Pixels in the dot's colour are counted in a square around the place the dot
## is drawn at and held against the dot's own area: too few and it is not
## there or covered, far too many and something else there is red. The square
## is wider than the dot because in an XR session the head may turn a little
## between the picture and the pose it is judged with.
##
## Only the view is read; nothing here touches the session (ARC-1, MP-2).

## Drawn frames the dot shows before its picture, as `AcceptanceDrawnBase` waits.
const SETTLE_FRAMES: int = AcceptanceDrawnBase.SETTLE_FRAMES
## Half the searched square's side, in radii of the dot.
const SEARCH_RADII: float = 3.0
## The dot's share of its own area that must be red, and the most that can be the dot.
const LEAST_SHARE: float = 0.5
const MOST_SHARE: float = 2.0
## How far each colour channel may be from the dot's own.
const COLOUR_WITHIN: float = 0.2
## Keys of what `take` returns.
const SHOT: String = "shot"
const PROBLEM: String = "problem"
const UNJUDGED: String = "unjudged"
const SHARE: String = "share"


## Judges and saves as `file` the frame last drawn, in which `mark` showed:
## {"shot" (its path, or why there is none), "problem" (or ""), "unjudged"
## (why no picture could be read, or ""), "share" (only with a picture)}.
static func take(mark: RemarkMark, screenshots: AcceptanceScreenshots, file: String) -> Dictionary:
	if not AcceptanceFrameHook.draws_here():
		return _unread("headless display: nothing is drawn")
	var camera: Camera3D = mark.get_viewport().get_camera_3d() if mark != null and mark.is_inside_tree() else null
	if camera == null:
		return _unread("no camera draws the mark")
	var got: Variant = screenshots.picture()["got"]
	if not got is Image:
		return _unread(str(got))
	var image: Image = got
	var share: float = red_share(image, AcceptanceWallView.drawn_with(camera, camera.global_transform, image),
		mark.global_position)
	return {SHOT: AcceptanceBoardShot._save(file, image), PROBLEM: problem(share), UNJUDGED: "", SHARE: snappedf(share, 0.01)}


## The red pixels around `at` in `image`, drawn by `view`, over the dot's own
## area in pixels; -1 when the dot's place is outside the picture.
static func red_share(image: Image, view: Dictionary, at: Vector3) -> float:
	var projection: Projection = view["projection"]
	var point: Vector3 = (view["pose"] as Transform3D).affine_inverse() * at
	var clip: Vector4 = projection * Vector4(point.x, point.y, point.z, 1.0)
	if clip.w <= 0.0:
		return -1.0
	var size: Vector2 = Vector2(image.get_size())
	var centre: Vector2 = Vector2(clip.x / clip.w + 1.0, 1.0 - clip.y / clip.w) * 0.5 * size
	if not Rect2(Vector2.ZERO, size).has_point(centre):
		return -1.0
	var radius: float = RemarkMark.RADIUS_M * projection.y.y / clip.w * 0.5 * size.y
	var half: Vector2 = Vector2.ONE * radius * SEARCH_RADII
	var searched: Rect2i = Rect2i(Rect2(centre - half, half * 2.0)).intersection(Rect2i(Vector2i.ZERO, image.get_size()))
	var red: int = 0
	for y: int in range(searched.position.y, searched.end.y):
		for x: int in range(searched.position.x, searched.end.x):
			red += 1 if is_red(image.get_pixel(x, y)) else 0
	return float(red) / (PI * radius * radius)


static func is_red(seen: Color) -> bool:
	return absf(seen.r - RemarkMark.COLOUR.r) <= COLOUR_WITHIN and absf(seen.g - RemarkMark.COLOUR.g) <= COLOUR_WITHIN \
		and absf(seen.b - RemarkMark.COLOUR.b) <= COLOUR_WITHIN


## What is wrong with a dot whose place is red by `share` (`red_share`), or "".
static func problem(share: float) -> String:
	if share < 0.0:
		return "the recording dot's place is outside the picture"
	if share < LEAST_SHARE:
		return "the recording dot is not drawn: %d%% of its area is red where it should be, %d%% is the least" % [
			roundi(share * 100.0), roundi(LEAST_SHARE * 100.0)]
	if share > MOST_SHARE:
		return "the recording dot cannot be told from the red around it: %.1f times its area is red" % share
	return ""


static func _unread(reason: String) -> Dictionary:
	return {SHOT: "skipped: %s" % reason, PROBLEM: "", UNJUDGED: reason}
