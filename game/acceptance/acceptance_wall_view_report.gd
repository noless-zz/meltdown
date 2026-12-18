class_name AcceptanceWallViewReport
extends RefCounted

## What the `wall_centres` check judged in each picture (#2586, LGT-1, GFX-1,
## GFX-2, DEV-6, DEV-8). On the 17 Dec `nightly` the headset failed both steps
## with numbers far from the simulator's, and nothing in the report said which
## source drew the picture, how large it was, or which rectangle of it was
## judged. Each picture now reports those, and a copy with the judged rectangle
## outlined is saved beside it, so a device run's pictures (#2533) show whether
## the rectangle sat on the lit wall.
##
## Only pictures are read and written; nothing here touches the session (ARC-1).

## Added to a picture's file name for its outlined copy.
const OVERLAY_SUFFIX: String = "_judged"
## Outline width in pixels, and a colour no wall is lit in, so it reads at a glance.
const OUTLINE_PX: int = 3
const OUTLINE_COLOUR: Color = Color(1.0, 0.0, 1.0, 1.0)
const UNTAGGED: String = "untagged picture"


## Which source the picture was read from, in short: the left-eye mirror, or the
## main camera with the main viewport source named.
static func source_label(image: Image) -> String:
	var source: String = AcceptanceEyeImage.source_of(image)
	if source == "":
		return UNTAGGED
	if source == AcceptanceEyeMirror.SOURCE:
		return AcceptanceWallView.DRAWN_BY_MIRROR
	return "%s (%s)" % [AcceptanceWallView.DRAWN_BY_MAIN, source]


## {"source", "projected_with", "picture_size" [w, h], "judged_rect" [x, y, w, h]}
## for `image`, judged on `area` as projected with `view` (`AcceptanceWallView.drawn_with`).
static func fields(image: Image, view: Dictionary, area: Rect2i) -> Dictionary:
	return {"source": source_label(image), "projected_with": str(view.get("drawn_by", AcceptanceWallView.DRAWN_BY_MAIN)),
		"picture_size": [image.get_width(), image.get_height()],
		"judged_rect": [area.position.x, area.position.y, area.size.x, area.size.y]}


## The fields in a step message: "left-eye mirror, 840 x 912 px, judged x 300 y 400, 200 x 180 px".
## The projection is named too when it is not the picture's own source.
static func text(judged: Dictionary) -> String:
	var size: Array = judged["picture_size"]
	var rect: Array = judged["judged_rect"]
	var source: String = str(judged["source"])
	var projected: String = str(judged["projected_with"])
	var by: String = "" if source.begins_with(projected) else ", projected with the %s" % projected
	return "%s%s, %d x %d px, judged x %d y %d, %d x %d px" % [source, by, size[0], size[1], rect[0], rect[1], rect[2], rect[3]]


## "<step>_<condition>_judged.png": beside the picture, and named on its step
## by the device run's picture copy (the step id is its longest prefix, #2533).
static func overlay_name(step_id: String, condition: String) -> String:
	return "%s_%s%s.png" % [step_id, condition, OVERLAY_SUFFIX]


## A copy of `image`, the same size, with `area` outlined inside its edge.
static func overlay(image: Image, area: Rect2i) -> Image:
	var copy: Image = image.duplicate() as Image
	if copy.is_compressed():
		copy.decompress()
	copy.convert(Image.FORMAT_RGBA8)
	var inside: Rect2i = area.intersection(Rect2i(Vector2i.ZERO, copy.get_size()))
	if inside.size.x <= 0 or inside.size.y <= 0:
		return copy
	var band: int = mini(OUTLINE_PX, mini(inside.size.x, inside.size.y))
	var end: Vector2i = inside.end
	copy.fill_rect(Rect2i(inside.position, Vector2i(inside.size.x, band)), OUTLINE_COLOUR)
	copy.fill_rect(Rect2i(Vector2i(inside.position.x, end.y - band), Vector2i(inside.size.x, band)), OUTLINE_COLOUR)
	copy.fill_rect(Rect2i(inside.position, Vector2i(band, inside.size.y)), OUTLINE_COLOUR)
	copy.fill_rect(Rect2i(Vector2i(end.x - band, inside.position.y), Vector2i(band, inside.size.y)), OUTLINE_COLOUR)
	return copy
