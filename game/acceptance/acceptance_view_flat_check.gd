class_name AcceptanceViewFlatCheck
extends AcceptanceViewFlatFields

## The `view_not_flat` acceptance check (#737, part 1 of #734; DEV-6, PRF-1,
## GFX-1, CMF-8): on the headset, the eye image must never collapse to one
## flat colour. With foveated rendering at level 3, dynamic, the Quest 3's
## whole picture went to one colour every 20 to 30 s (#651, #664, #730) and
## nothing automated noticed; this step is what would have.
##
## While the step runs, the runner hands every frame's duration to `add`.
## Every `sample_interval_seconds` the eye image is read (the same image the
## step screenshots of #718 save) and judged on a `sample_size` square copy:
## a sample is **flat** when its luminance standard deviation is under
## `flat_luminance_stddev_below` and it holds fewer than `flat_colours_below`
## distinct colours, each channel quantised to `colour_levels` steps. Both
## must hold, so a dark but textured tunnel is not flat and neither is a
## smooth gradient. The numbers live in `view_flat.json` (ARC-4) so they can be
## tuned after the first device runs.
##
## A sample is only called flat on two kinds of evidence (#1847): the picture,
## and the frame's draw calls (`AcceptanceEyeImage.frame_draw_calls`). A
## source that gave no picture (a texture nothing wrote) or a frame with no
## draw calls is "no picture to sample", which fails the step's sampling and is
## never reported as flat.
##
## Off the headset the check is skipped: the desktop draws no eye image, and
## Monado's null compositor gives none worth judging (decision record 0005).
## Reading the image only reads the viewport; nothing here touches the session.
##
## Constants, fields, the data file's reader and the image measures live in
## the base `AcceptanceViewFlatFields` (#2115).


## Reads the thresholds from `path`; `error` is set when they are unusable.
static func from_file(path: String = DATA_PATH) -> AcceptanceViewFlatCheck:
	var check: AcceptanceViewFlatCheck = AcceptanceViewFlatCheck.new()
	check.error = check._load(path)
	check._next_sample = check.interval_seconds
	return check


## The sampler for `step`, or null when the step does not list the check or
## the image is not judged here.
static func for_step(step: AcceptanceStep, xr_available: bool, on_headset: bool,
		p_grab: Callable) -> AcceptanceViewFlatCheck:
	if not step.has_check(AcceptanceStep.CHECK_VIEW_NOT_FLAT) \
			or not AcceptanceFrameBudgetCheck.measures_here(xr_available, on_headset):
		return null
	var check: AcceptanceViewFlatCheck = from_file()
	check.seconds = step.view_seconds
	check.grab = p_grab
	return check


## Counts one frame and samples the image when one is due.
func add(frame_seconds: float) -> void:
	if done() or not frame_seconds > 0.0:
		return
	_seen_seconds += frame_seconds
	if _seen_seconds < _next_sample:
		return
	_next_sample += interval_seconds
	var got: Variant = grab.call() if grab.is_valid() else "nothing to read the image with"
	var why: String = AcceptanceEyeImage.missing_reason(got)
	var draws: float = RenderStats.NOT_READ
	if why == "":
		draws = float(draw_calls.call()) if draw_calls.is_valid() else RenderStats.NOT_READ
		if draws == 0.0:
			var source: String = AcceptanceEyeImage.source_of(got as Image)
			why = "%s: %s: 0 draw calls in the frame" % [AcceptanceEyeImage.NO_PICTURE,
				source if source != "" else "the eye image"]
	if why == "":
		read_from = AcceptanceEyeImage.read_from(got as Image)
		sample(got as Image, _seen_seconds, draws)
		return
	unread += 1
	if AcceptanceEyeImage.is_no_picture(why):
		no_picture += 1
	if unread_reason == "":
		unread_reason = why


## Whether the step has sampled for its whole length, or cannot sample at all.
func done() -> bool:
	return error != "" or _seen_seconds >= seconds


## Judges one image taken `time` seconds into the step, in a frame of `draws`
## draw calls (-1: not read), and keeps the result.
func sample(image: Image, time: float, draws: float = RenderStats.NOT_READ) -> Dictionary:
	var measured: Dictionary = measure(image, sample_size, colour_levels)
	measured["time"] = snappedf(time, 0.01)
	measured["draw_calls"] = draws
	measured["flat"] = float(measured["stddev"]) < flat_stddev_below \
		and int(measured["colours"]) < flat_colours_below
	samples.append(measured)
	return measured


## Reads the view_not_flat key of one suite step. Returns the problem, or "".
static func parse_step(data: Dictionary, field: String, step: AcceptanceStep) -> String:
	var wanted: bool = step.has_check(AcceptanceStep.CHECK_VIEW_NOT_FLAT)
	if not data.has(KEY_SECONDS):
		return "%s.%s: needed by the view_not_flat check" % [field, KEY_SECONDS] if wanted else ""
	if not wanted:
		return "%s.%s: only used by the view_not_flat check, which the step does not list" % [
			field, KEY_SECONDS]
	var value: Variant = data[KEY_SECONDS]
	# A bool must not pass as 0 or 1.
	if (typeof(value) != TYPE_FLOAT and typeof(value) != TYPE_INT) or not is_finite(float(value)) \
			or float(value) < MAX_INTERVAL_SECONDS or float(value) > MAX_SECONDS:
		return "%s.%s: must be a number from %s to %s" % [field, KEY_SECONDS, MAX_INTERVAL_SECONDS,
			MAX_SECONDS]
	step.view_seconds = float(value)
	return ""


## [result, message] for the check, adding the numbers to `measurements`.
static func run(xr_available: bool, on_headset: bool, step: AcceptanceStep,
		measured: AcceptanceViewFlatCheck, measurements: Dictionary) -> Array:
	if not AcceptanceFrameBudgetCheck.measures_here(xr_available, on_headset) or measured == null:
		return [AcceptanceReport.RESULT_FAIL if step.required else AcceptanceReport.RESULT_SKIPPED,
			AcceptanceFrameBudgetCheck.not_measured_reason(xr_available)]
	var verdict: Array = measured.judge(measurements, step.required)
	# Also into the device log: a later hang lost the report and this message with it (#1439).
	print("%s: %s %s: %s" % [AcceptanceRunner.LOG_PREFIX, AcceptanceStep.CHECK_VIEW_NOT_FLAT, verdict[0], verdict[1]])
	return verdict


## [result, message] for the samples taken. With no picture to judge the step
## is skipped and says so, never passed; failed only when `required` (#1935).
func judge(measurements: Dictionary, required: bool = false) -> Array:
	if error != "":
		return [AcceptanceReport.RESULT_FAIL, error]
	var flat_times: Array[float] = []
	var first_flat: Dictionary = {}
	var lowest: Dictionary = {}
	for entry: Dictionary in samples:
		if lowest.is_empty() or float(entry["stddev"]) < float(lowest["stddev"]):
			lowest = entry
		if entry["flat"]:
			flat_times.append(float(entry["time"]))
			if first_flat.is_empty():
				first_flat = entry
	measurements["samples"] = samples.size()
	measurements["flat_samples"] = flat_times.size()
	measurements["flat_sample_seconds"] = flat_times
	measurements["unread_samples"] = unread
	measurements["no_picture_samples"] = no_picture
	if not lowest.is_empty():
		measurements["lowest_luminance_stddev"] = lowest["stddev"]
		measurements["lowest_at_seconds"] = lowest["time"]
	if no_picture > 0 and samples.is_empty():
		return [AcceptanceReport.RESULT_FAIL if required else AcceptanceReport.RESULT_SKIPPED,
			"%s (%d of %d samples; the view was not judged on them); %s" % [unread_reason, no_picture,
			samples.size() + unread, AcceptanceEyeImage.HUMAN_CHECK]]
	if samples.is_empty():
		return [AcceptanceReport.RESULT_FAIL, "no eye image could be read: %s" % (
			unread_reason if unread_reason != "" else "no sample was due")]
	var spread: Dictionary = spread_of(samples)
	for key: String in spread:
		measurements[key] = spread[key]
	var limits: String = "flat is luminance stddev under %s with fewer than %d colours" % [
		flat_stddev_below, flat_colours_below]
	var measured: String = "luminance stddev %s to %s (median %s), %d to %d colours" % [
		spread["lowest_luminance_stddev"], spread["highest_luminance_stddev"], spread["median_luminance_stddev"],
		int(spread["fewest_colours"]), int(spread["most_colours"])]
	var unread_note: String = "; %d unread: %s" % [unread, unread_reason] if unread > 0 else ""
	if read_from != "":
		unread_note += "; %s" % read_from
	if not first_flat.is_empty():
		var draws: float = float(first_flat["draw_calls"])
		var evidence: String = "evidence: the picture and %d draw calls in that frame" % int(draws) \
			if draws >= 0.0 else "evidence: the picture only, draw calls not read here"
		var first: String = "flat at %.2f s: luminance stddev %s, %d colours (%s)" % [float(first_flat["time"]),
			first_flat["stddev"], int(first_flat["colours"]), evidence]
		return [AcceptanceReport.RESULT_FAIL, "%s; %d of %d samples flat; %s (%s)%s" % [first,
			flat_times.size(), samples.size(), measured, limits, unread_note]]
	var summary: String = "%d samples, none flat; lowest luminance stddev %s at %.2f s; %s (%s)%s" % [
		samples.size(), lowest["stddev"], float(lowest["time"]), measured, limits, unread_note]
	return [AcceptanceReport.RESULT_PASS, summary]
