extends RefCounted

## Screenshots in an XR session come through the left-eye mirror (#2588,
## DEV-6, DEV-8): on the Quest 3 the main viewport reads back all 0, so with a
## session running the mirror is the source, without one the main viewport
## is, and a blank mirror picture is skipped with the mirror named, never saved.

const DIR: String = "user://test_acceptance_screenshots_mirror"
const SUITE: String = "t2588"
const CHECKS_DIR: String = "res://acceptance/checks"


static func _picture(size: int, colour: Color) -> Image:
	var image: Image = Image.create(size, size, false, Image.FORMAT_RGBA8)
	image.fill(colour)
	return image


static func _shots(in_session: bool, mirror_image: Image) -> AcceptanceScreenshots:
	var shots: AcceptanceScreenshots = AcceptanceScreenshots.new()
	shots.dir = DIR
	shots.grab = func() -> Variant: return _picture(4, Color.BLUE)
	shots.xr_session = func() -> bool: return in_session
	shots.grab_mirror = func() -> Variant: return mirror_image.duplicate()
	return shots


static func _end_step() -> AcceptanceStep:
	var step: AcceptanceStep = AcceptanceStep.new()
	step.id = "fly"
	step.screenshot_at_end = true
	return step


## Takes the end screenshot of a ten-tick replay and returns the step's entries.
static func _take_end(shots: AcceptanceScreenshots) -> Array[Dictionary]:
	shots.begin(SUITE, _end_step())
	shots.take(10, 10)
	return shots.finish_step()


static func _clean() -> void:
	var folder: String = DIR.path_join(SUITE)
	if DirAccess.dir_exists_absolute(folder):
		for file: String in DirAccess.get_files_at(folder):
			DirAccess.remove_absolute(folder.path_join(file))
		DirAccess.remove_absolute(folder)
	if DirAccess.dir_exists_absolute(DIR):
		DirAccess.remove_absolute(DIR)


func test_in_a_session_the_screenshot_comes_from_the_mirror() -> String:
	var entries: Array[Dictionary] = _take_end(_shots(true, _picture(6, Color.RED)))
	var problem: String = ""
	var path: String = str(entries[0].get("path", "")) if entries.size() == 1 else ""
	if path == "" or not FileAccess.file_exists(path):
		problem = "no picture was saved: %s" % [entries]
	elif entries[0].get("view") != AcceptanceEyeMirror.SOURCE:
		problem = "the view is %s, not the mirror" % entries[0].get("view")
	else:
		var saved: Image = Image.load_from_file(path)
		if saved == null or saved.get_width() != 6 or saved.get_pixel(0, 0).r < 0.9:
			problem = "the saved picture is not the mirror's"
	_clean()
	return problem


func test_without_a_session_the_screenshot_comes_from_the_main_viewport() -> String:
	var entries: Array[Dictionary] = _take_end(_shots(false, _picture(6, Color.RED)))
	var problem: String = ""
	var path: String = str(entries[0].get("path", "")) if entries.size() == 1 else ""
	if path == "" or not FileAccess.file_exists(path):
		problem = "no picture was saved: %s" % [entries]
	elif entries[0].get("view") != AcceptanceScreenshots.VIEW_FLAT:
		problem = "the view is %s, not the main viewport" % entries[0].get("view")
	else:
		var saved: Image = Image.load_from_file(path)
		if saved == null or saved.get_width() != 4 or saved.get_pixel(0, 0).b < 0.9:
			problem = "the saved picture is not the main viewport's"
	_clean()
	return problem


func test_a_blank_mirror_picture_is_skipped_naming_the_mirror() -> String:
	var blank: Image = Image.create(6, 6, false, Image.FORMAT_RGBA8)
	var entries: Array[Dictionary] = _take_end(_shots(true, blank))
	var problem: String = ""
	var skipped: String = str(entries[0].get("skipped", "")) if entries.size() == 1 else ""
	if entries.size() != 1 or entries[0].has("path"):
		problem = "a blank mirror picture was listed as %s" % [entries]
	elif not skipped.contains(AcceptanceEyeImage.NO_PICTURE) or not skipped.contains(AcceptanceEyeMirror.SOURCE) \
			or not skipped.contains("every pixel is exactly 0"):
		problem = "the skip does not name the mirror and why: '%s'" % skipped
	elif FileAccess.file_exists(DIR.path_join(SUITE).path_join("fly_10.png")):
		problem = "a blank mirror picture was written"
	_clean()
	return problem


func test_a_mirror_reason_is_kept_in_the_skip() -> String:
	var shots: AcceptanceScreenshots = _shots(true, null)
	shots.grab_mirror = func() -> Variant: return "the mirror has drawn no frame yet"
	var entries: Array[Dictionary] = _take_end(shots)
	var skipped: String = str(entries[0].get("skipped", "")) if entries.size() == 1 else ""
	_clean()
	if not skipped.contains(AcceptanceEyeMirror.SOURCE) or not skipped.contains("has drawn no frame yet"):
		return "the skip reads '%s'" % skipped
	return ""


func test_named_screenshots_use_the_mirror_in_a_session() -> String:
	var shots: AcceptanceScreenshots = _shots(true, _picture(6, Color.RED))
	shots.begin(SUITE, _end_step())
	var entry: Dictionary = shots.take_named("resting_grip", true)
	shots.finish_step()
	_clean()
	if not entry.has("path") or entry.get("view") != AcceptanceEyeMirror.SOURCE:
		return "the named screenshot is %s" % [entry]
	return ""


func test_headless_has_no_xr_session() -> String:
	if DisplayServer.get_name() != "headless":
		return ""
	var shots: AcceptanceScreenshots = AcceptanceScreenshots.live()
	if not shots.xr_session.is_valid() or bool(shots.xr_session.call()):
		return "headless counts as an XR session"
	if not shots.grab_mirror.is_valid():
		return "the live screenshots have no mirror to read"
	return ""


func test_steps_that_take_screenshots_are_known() -> String:
	var plain: AcceptanceStep = AcceptanceStep.new()
	if AcceptanceScreenshotKeys.takes_screenshots(plain):
		return "a step without screenshots takes them"
	if not AcceptanceScreenshotKeys.takes_screenshots(_end_step()):
		return "an end screenshot is not counted"
	var ticks: AcceptanceStep = AcceptanceStep.new()
	ticks.screenshot_ticks = [3]
	if not AcceptanceScreenshotKeys.takes_screenshots(ticks):
		return "a tick screenshot is not counted"
	return ""


## Every check that asks for a named screenshot is listed, so its step gets a mirror.
func test_every_named_screenshot_check_is_listed() -> String:
	for file: String in DirAccess.get_files_at(CHECKS_DIR):
		if not file.ends_with(".gd"):
			continue
		var text: String = FileAccess.get_file_as_string(CHECKS_DIR.path_join(file))
		if not text.contains("take_named("):
			continue
		var found: RegExMatch = RegEx.create_from_string("const CHECK: String = \"([a-z0-9_]+)\"").search(text)
		if found == null:
			return "%s takes named screenshots but names no CHECK" % file
		if not AcceptanceScreenshotKeys.NAMED_SHOT_CHECKS.has(found.get_string(1)):
			return "%s (%s) takes named screenshots but is not in NAMED_SHOT_CHECKS" % [file, found.get_string(1)]
		var step: AcceptanceStep = AcceptanceStep.new()
		step.checks.append(found.get_string(1))
		if not AcceptanceScreenshotKeys.takes_screenshots(step):
			return "a step with %s is not counted as taking screenshots" % found.get_string(1)
	return ""
