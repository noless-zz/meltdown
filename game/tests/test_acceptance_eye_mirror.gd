extends RefCounted

## The left-eye mirror (#1935): which steps get it, its frustum reproduces the
## eye's off-axis projection, it is tried after the main viewport's sources and
## alone once they were blank, its cost is said with the picture, and nothing
## starts it where nothing is drawn.


static func _step(checks: Array[String]) -> AcceptanceStep:
	var step: AcceptanceStep = AcceptanceStep.new()
	step.checks = checks
	return step


func test_only_picture_reading_steps_get_the_mirror() -> String:
	for check: String in AcceptanceEyeMirror.PICTURE_CHECKS:
		if not AcceptanceEyeMirror.wanted(_step([check] as Array[String])):
			return "%s does not get the mirror" % check
	for check: String in ["final_hash", "frame_budget", "no_script_errors"]:
		if AcceptanceEyeMirror.wanted(_step([check] as Array[String])):
			return "%s gets the mirror" % check
	if AcceptanceEyeMirror.wanted(null):
		return "no step gets the mirror"
	return ""


## The issue names these steps; each must read through the mirror.
func test_the_issue_steps_are_listed() -> String:
	for check: String in ["view_not_flat", "view_not_magnified", "guide_lights_drawn", "wall_centres", "wall_calm"]:
		if not AcceptanceEyeMirror.PICTURE_CHECKS.has(check):
			return "%s is not a picture check" % check
	return ""


## A Quest-like eye: wider on the outside than the inside, lower than high.
func test_the_frustum_draws_the_eye_projection() -> String:
	var near: float = 0.05
	var eye: Projection = Projection.create_frustum(-0.052, 0.040, -0.055, 0.045, near, 1000.0)
	var frustum: Dictionary = AcceptanceEyeMirror.frustum_of(eye, near)
	var pixels: Vector2i = AcceptanceEyeMirror.pixel_size(float(frustum["width"]), float(frustum["height"]))
	var aspect: float = float(pixels.x) / float(pixels.y)
	# What a Camera3D in frustum mode, keeping height, builds from those values.
	var drawn: Projection = Projection.create_frustum_aspect(float(frustum["size"]), aspect, frustum["offset"],
		near, 1000.0, false)
	for column: int in 4:
		for row: int in 4:
			if absf(eye[column][row] - drawn[column][row]) > 0.01:
				return "column %d row %d: eye %.4f, mirror %.4f" % [column, row, eye[column][row], drawn[column][row]]
	if pixels.x != AcceptanceEyeMirror.WIDTH_PX or pixels.y != roundi(AcceptanceEyeMirror.WIDTH_PX * 0.100 / 0.092):
		return "pixel size %s" % pixels
	return ""


func test_nothing_starts_where_there_is_no_xr_view() -> String:
	if AcceptanceEyeMirror.unavailable_reason(null, null) == "":
		return "no viewport gave a mirror"
	var flat: SubViewport = SubViewport.new()
	var got: Variant = AcceptanceEyeMirror.start(flat, null)
	flat.free()
	if not got is String or not str(got).contains("not an XR view"):
		return "a flat view gave %s" % [got]
	AcceptanceEyeImage.begin_step(_step(["view_not_flat"] as Array[String]))
	var started: bool = AcceptanceEyeImage.mirror != null
	AcceptanceEyeImage.end_step()
	if started:
		return "a headless run started a mirror"
	return ""


func test_the_mirror_is_tried_last_and_alone_once_the_main_view_was_blank() -> String:
	var root: SubViewport = SubViewport.new()
	var mirror: AcceptanceEyeMirror = AcceptanceEyeMirror.new()
	var all: Array[Dictionary] = AcceptanceEyeImage.live_sources(root, mirror, false)
	var alone: Array[Dictionary] = AcceptanceEyeImage.live_sources(root, mirror, true)
	var without: Array[Dictionary] = AcceptanceEyeImage.live_sources(root, null, true)
	var problem: String = ""
	if all.size() < 2 or str(all[-1]["name"]) != AcceptanceEyeMirror.SOURCE or str(all[0]["name"]) != AcceptanceEyeImage.SOURCE_VIEWPORT:
		problem = "with the mirror: %s" % [all.map(func(s: Dictionary) -> String: return s["name"])]
	elif alone.size() != 1 or str(alone[0]["name"]) != AcceptanceEyeMirror.SOURCE:
		problem = "after a blank main view: %s" % [alone.map(func(s: Dictionary) -> String: return s["name"])]
	elif without.is_empty() or str(without[0]["name"]) != AcceptanceEyeImage.SOURCE_VIEWPORT:
		problem = "without a mirror the main view is not read"
	var first: Variant = AcceptanceEyeImage.first_picture(alone)
	if problem == "" and (not first is String or not str(first).contains("the mirror has drawn no frame yet")):
		problem = "an undrawn mirror gave %s" % [first]
	mirror.free()
	root.free()
	return problem


func test_a_mirror_picture_says_its_source_and_cost() -> String:
	var image: Image = Image.create(4, 4, false, Image.FORMAT_RGBA8)
	image.fill(Color(0.2, 0.3, 0.4, 1.0))
	image.set_meta(AcceptanceEyeImage.META_SOURCE, AcceptanceEyeMirror.SOURCE)
	image.set_meta(AcceptanceEyeMirror.META_COST, AcceptanceEyeMirror.cost(1.234, 0.5, 3.0))
	var text: String = AcceptanceEyeImage.read_from(image)
	if text != "read from %s; its draw 1.23 ms GPU, 0.50 ms CPU, read back in 3.00 ms" % AcceptanceEyeMirror.SOURCE:
		return "said '%s'" % text
	var plain: Image = Image.create(4, 4, false, Image.FORMAT_RGBA8)
	if AcceptanceEyeImage.read_from(plain) != "":
		return "an untagged image named a source"
	return ""
