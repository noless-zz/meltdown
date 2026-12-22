extends RefCounted

## The launch through the iris, timing and look (#2364, RUN-3, CMF-3, CMF-8,
## ARC-3, ARC-4): between the engine glow and the fade the iris view comes up
## with the blades shut, they open, and only then does the fade start; the
## launch is still due once, on the frame the view is dark, and a fade with no
## iris time runs as before. The blades turn no faster than the exit's limit,
## and the view's file is read.

const FRAME: float = 1.0 / 72.0
const SHIPPED: String = "res://xr/launch_fade.json"


func _shipped() -> LaunchFade:
	return LaunchFade.new(LaunchFade.parse(FileAccess.get_file_as_string(SHIPPED)))


func test_the_shipped_file_has_an_iris_part() -> String:
	var values: Dictionary = LaunchFade.parse(FileAccess.get_file_as_string(SHIPPED))
	if values.has("error"):
		return "the shipped launch fade is rejected: %s" % values["error"]
	var fade: LaunchFade = LaunchFade.new(values)
	if fade.iris_open_seconds <= 0.0 or fade.iris_seconds() <= fade.fade_in_seconds:
		return "the shipped launch has no iris part (%s)" % values
	if not LaunchFade.load_file().iris_open_seconds > 0.0 or not float(LaunchFade.FALLBACK["iris_open_seconds"]) > 0.0:
		return "the loaded or built-in launch shows no iris"
	return ""


func test_the_iris_opens_from_shut_to_open_before_the_fade_starts() -> String:
	var fade: LaunchFade = _shipped()
	fade.start_launch()
	var seen_shut_shown: bool = false
	var opened_at: int = -1
	var fade_at: int = -1
	var due_at: int = -1
	var dues: int = 0
	var last_iris: float = 0.0
	var last_cover: float = 0.0
	for frame: int in ceili(10.0 / FRAME):
		if fade.advance(FRAME):
			dues += 1
			due_at = frame if due_at < 0 else due_at
		if dues > 0:
			continue
		if fade.iris() < last_iris - 0.0001:
			return "the iris closed again during the launch at frame %d" % frame
		if fade.cover() < last_cover - 0.0001:
			return "the room's cover went down during the launch at frame %d" % frame
		last_iris = fade.iris()
		last_cover = fade.cover()
		seen_shut_shown = seen_shut_shown or (fade.scene_alpha() >= 1.0 and fade.iris() < 0.01)
		if opened_at < 0 and fade.iris() >= 1.0:
			opened_at = frame
		if fade_at < 0 and fade.alpha() > 0.0:
			fade_at = frame
	if not seen_shut_shown:
		return "the iris view never stood fully shown with the blades shut"
	if opened_at < 0 or fade_at < 0 or opened_at >= fade_at:
		return "the iris was open at frame %d and the fade started at frame %d" % [opened_at, fade_at]
	if dues != 1 or absf((due_at + 1) * FRAME - fade.launch_seconds()) > 1.5 * FRAME:
		return "the launch was due %d times, first after %.3f s, expected once after %.3f s" % [dues,
			(due_at + 1) * FRAME, fade.launch_seconds()]
	if fade.state != LaunchFade.State.IDLE or fade.iris() != 0.0 or fade.scene_alpha() != 0.0:
		return "after the launch the iris view still shows"
	return ""


func test_the_iris_view_fades_into_the_colour() -> String:
	var fade: LaunchFade = _shipped()
	fade.start_launch()
	fade.advance(fade.glow_seconds + fade.iris_seconds() + fade.fade_out_seconds * 0.5)
	if fade.state != LaunchFade.State.FADE_OUT or fade.cover() != 1.0:
		return "half way through the fade out the room is not fully covered (%.2f)" % fade.cover()
	if absf(fade.scene_alpha() + fade.alpha() - 1.0) > 0.01 or fade.iris() != 1.0:
		return "the open iris does not fade as the colour rises (%.2f, %.2f)" % [fade.scene_alpha(), fade.alpha()]
	if not fade.advance(fade.fade_out_seconds) or fade.scene_alpha() != 0.0:
		return "the launch was not due with the iris view gone"
	return ""


func test_a_fade_without_iris_time_launches_as_before() -> String:
	var fade: LaunchFade = LaunchFade.new({"glow_seconds": 0.6, "fade_out_seconds": 0.5, "fade_in_seconds": 0.5,
		"color": Color.BLACK})
	fade.start_launch()
	fade.advance(0.6)
	if fade.state != LaunchFade.State.FADE_OUT or fade.iris_seconds() != 0.0 or fade.launch_seconds() != 1.1:
		return "a fade without iris time went to %s" % fade.state
	if fade.scene_alpha() != 0.0 or fade.cover() != fade.alpha():
		return "a fade without iris time shows an iris"
	var parsed: Dictionary = LaunchFade.parse(
		"{\"glow_seconds\": 0.6, \"fade_out_seconds\": 0.5, \"fade_in_seconds\": 0.5, \"color\": [0, 0, 0]}")
	if parsed.has("error") or LaunchFade.new(parsed).iris_open_seconds != 0.0:
		return "a file without iris time is not read as none: %s" % parsed
	return ""


func test_bad_iris_times_are_rejected() -> String:
	for bad: String in ["true", "-1", "7"]:
		var values: Dictionary = LaunchFade.parse("{\"glow_seconds\": 0.6, \"iris_open_seconds\": %s, " % bad
			+ "\"fade_out_seconds\": 0.5, \"fade_in_seconds\": 0.5, \"color\": [0, 0, 0]}")
		if not str(values.get("error", "")).contains("iris_open_seconds"):
			return "iris_open_seconds %s gave %s" % [bad, values]
	return ""


func test_the_blades_open_slowly() -> String:
	var fade: LaunchFade = _shipped()
	var look: Dictionary = ExitIrisLook.shared()
	var sweep: float = absf(float(look["open_deg"]) - float(look["closed_deg"]))
	var peak: float = sweep / fade.iris_open_seconds * ExitIrisLook.EASE_PEAK
	if peak > ExitIrisLook.MAX_BLADE_DEG_PER_S:
		return "the blades turn at %.0f deg/s at the fastest, over the %.0f limit" % [peak,
			ExitIrisLook.MAX_BLADE_DEG_PER_S]
	return ""


func test_the_view_file_is_read() -> String:
	var values: Dictionary = ExitIrisLaunchLook.parse(FileAccess.get_file_as_string(ExitIrisLaunchLook.DEFAULT_FILE))
	if values.has("error"):
		return "the shipped launch iris look is rejected: %s" % values["error"]
	if not ExitIrisLaunchLook.parse("{\"distance_m\": 1}").has("error"):
		return "a bad launch iris look is accepted"
	return ""


func test_the_view_shows_the_iris_shut_and_open_over_the_room() -> String:
	var view: ExitIrisLaunch = ExitIrisLaunch.new({}, HubRoom.LAYER_BIT)
	var problem: String = ""
	view.start(Transform3D(Basis(Vector3.UP, 0.7), Vector3(1.0, 1.6, 2.0)))
	if view.visible:
		problem = "the view shows before its fade"
	view.show_at(0.0, 1.0)
	var shut: float = view.iris.aperture_m(view.iris.blade_angle_deg)
	view.show_at(1.0, 1.0)
	var open: float = view.iris.aperture_m(view.iris.blade_angle_deg)
	if problem == "" and (not view.visible or shut > 0.05 or open < view.iris.radius * 0.9):
		problem = "shut the opening is %.2f m, open %.2f m of %.2f" % [shut, open, view.iris.radius]
	if problem == "" and view.iris.blades.layers != HubRoom.LAYER_BIT:
		problem = "the blades are not on the room's layer"
	var ahead: Vector3 = view.transform * Vector3(0.0, 0.0, -1.0) - view.transform.origin
	if problem == "" and (absf(ahead.y) > 0.0001 or not view.transform.origin.is_equal_approx(Vector3(1.0, 1.6, 2.0))):
		problem = "the view does not stand level at the head"
	view.finish()
	if problem == "" and view.visible:
		problem = "the view still shows after it finished"
	view.free()
	return problem
