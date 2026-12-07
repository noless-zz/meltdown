extends RefCounted

## The shared eye-image path (#1847): a source that gives no picture (a
## texture nothing wrote, an empty image) is "no picture to sample", never a
## flat view or a measured 0; a real flat picture is still flat; a textured one
## passes; and `view_not_flat` checks the frame's draw calls before calling a
## view flat. With no picture at all the step is skipped as a human check,
## never passed (#1935), and a judged picture names its source.

const ImageHelpers := preload("res://tests/test_acceptance_view_flat_check.gd")
const SIZE: int = 32


static func _never_written() -> Image:
	return Image.create(SIZE, SIZE, false, Image.FORMAT_RGBA8)


static func _source(name: String, got: Variant) -> Dictionary:
	return {"name": name, "read": func() -> Variant: return got}


func test_a_texture_nothing_wrote_is_no_picture() -> String:
	var got: Variant = AcceptanceEyeImage.first_picture([_source("stand-in", _never_written())] as Array[Dictionary])
	if not got is String or not str(got).begins_with("no picture to sample: stand-in: every pixel is exactly 0"):
		return "a never-written texture gave %s" % [got]
	return ""


func test_an_empty_image_or_a_reason_is_no_picture() -> String:
	var sources: Array[Dictionary] = [_source("empty", Image.new()), _source("none", null),
		_source("refused", "the runtime refused")]
	var got: Variant = AcceptanceEyeImage.first_picture(sources)
	for part: String in ["no picture to sample: ", "empty: empty image", "none: no image", "refused: the runtime refused"]:
		if not str(got).contains(part):
			return "'%s' does not say '%s'" % [got, part]
	return ""


func test_the_first_source_with_a_picture_is_read_and_named() -> String:
	var sources: Array[Dictionary] = [_source("blank", _never_written()), _source("drawn", ImageHelpers._tunnel_image())]
	var got: Variant = AcceptanceEyeImage.first_picture(sources)
	if not got is Image or AcceptanceEyeImage.source_of(got as Image) != "drawn":
		return "gave %s" % [got]
	return ""


## A frame really drawn black has its alpha set: it is a picture, judged as one.
func test_a_drawn_black_frame_is_a_picture() -> String:
	var black: Image = Image.create(SIZE, SIZE, false, Image.FORMAT_RGBA8)
	black.fill(Color(0.0, 0.0, 0.0, 1.0))
	if AcceptanceEyeImage.blank_reason(black) != "":
		return "an opaque black frame was called blank"
	return ""


func test_no_picture_is_skipped_as_a_human_check_and_other_reasons_stay_skipped() -> String:
	var blank: Array = AcceptanceEyeImage.missing_verdict(null, AcceptanceEyeImage.missing_reason(_never_written()))
	if blank[0] != AcceptanceReport.RESULT_SKIPPED or not str(blank[1]).contains("no picture to sample: the eye image") \
			or not str(blank[1]).contains(AcceptanceEyeImage.HUMAN_CHECK):
		return "a blank picture gave %s" % [blank]
	var headless: Array = AcceptanceEyeImage.missing_verdict(null, "headless display: nothing is drawn")
	if headless[0] != AcceptanceReport.RESULT_SKIPPED or str(headless[1]).contains(AcceptanceEyeImage.HUMAN_CHECK):
		return "headless gave %s" % [headless]
	return ""


func test_no_picture_fails_a_required_step() -> String:
	var step: AcceptanceStep = AcceptanceStep.new()
	step.required = true
	var blank: Array = AcceptanceEyeImage.missing_verdict(step, AcceptanceEyeImage.missing_reason(_never_written()))
	if blank[0] != AcceptanceReport.RESULT_FAIL:
		return "a required step with no picture gave %s" % [blank]
	return ""


func test_view_flat_skips_a_blank_source_as_no_picture() -> String:
	var check: AcceptanceViewFlatCheck = _check(func() -> Variant: return _never_written(), 100.0)
	var measured: Dictionary = {}
	var verdict: Array = check.judge(measured)
	var message: String = str(verdict[1])
	if verdict[0] != AcceptanceReport.RESULT_SKIPPED or not message.begins_with("no picture to sample") \
			or not message.contains(AcceptanceEyeImage.HUMAN_CHECK) \
			or message.contains("flat at") or int(measured["flat_samples"]) != 0 \
			or int(measured["no_picture_samples"]) != 3 or measured.has("lowest_luminance_stddev"):
		return "blank source: %s %s" % [verdict, measured]
	if check.judge({}, true)[0] != AcceptanceReport.RESULT_FAIL:
		return "a required step with no picture was not failed"
	return ""


func test_view_flat_skips_a_frame_with_no_draw_calls_as_no_picture() -> String:
	var check: AcceptanceViewFlatCheck = _check(func() -> Variant:
		return ImageHelpers._flat_image(Color(0.4, 0.3, 0.2), 0.0), 0.0)
	var verdict: Array = check.judge({})
	if verdict[0] != AcceptanceReport.RESULT_SKIPPED or not str(verdict[1]).contains("no picture to sample") \
			or not str(verdict[1]).contains("0 draw calls"):
		return "no draw calls: %s" % [verdict]
	return ""


func test_view_flat_names_the_source_it_read() -> String:
	var check: AcceptanceViewFlatCheck = _check(func() -> Variant:
		var image: Image = ImageHelpers._tunnel_image()
		image.set_meta(AcceptanceEyeImage.META_SOURCE, AcceptanceEyeMirror.SOURCE)
		image.set_meta(AcceptanceEyeMirror.META_COST, AcceptanceEyeMirror.cost(1.2, 0.3, 4.1))
		return image, 118.0)
	var verdict: Array = check.judge({})
	var message: String = str(verdict[1])
	if verdict[0] != AcceptanceReport.RESULT_PASS or not message.contains("read from " + AcceptanceEyeMirror.SOURCE) \
			or not message.contains("its draw 1.20 ms GPU, 0.30 ms CPU, read back in 4.10 ms"):
		return "named source: %s" % [verdict]
	return ""


func test_view_flat_calls_a_drawn_flat_picture_flat_and_names_the_evidence() -> String:
	var check: AcceptanceViewFlatCheck = _check(func() -> Variant:
		return ImageHelpers._flat_image(Color(0.4, 0.3, 0.2), 0.0), 118.0)
	var verdict: Array = check.judge({})
	if verdict[0] != AcceptanceReport.RESULT_FAIL or not str(verdict[1]).contains("flat at 2.0") \
			or not str(verdict[1]).contains("evidence: the picture and 118 draw calls"):
		return "drawn flat picture: %s" % [verdict]
	return ""


func test_view_flat_passes_a_textured_picture() -> String:
	var check: AcceptanceViewFlatCheck = _check(func() -> Variant: return ImageHelpers._tunnel_image(), 118.0)
	var verdict: Array = check.judge({})
	if verdict[0] != AcceptanceReport.RESULT_PASS:
		return "textured picture: %s" % [verdict]
	return ""


## A view_not_flat check fed 6 s of 90 Hz frames: three samples at 2 s apart.
static func _check(grab: Callable, draws: float) -> AcceptanceViewFlatCheck:
	var check: AcceptanceViewFlatCheck = AcceptanceViewFlatCheck.from_file()
	check.seconds = 6.0
	check.grab = grab
	check.draw_calls = func() -> float: return draws
	while not check.done():
		check.add(1.0 / 90.0)
	return check
