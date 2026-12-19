extends RefCounted

## Foveation is drawn with the headset's density map (#2758, GFX-1, PRF-1,
## DEV-6, DEV-7): the viewport's VRS mode goes with the level on every path,
## subsampled images are off unless a launch asks for them, the eye pictures
## are made anew when a level goes on or off, and the render scale holds at 1.0
## while one is on. The interface and the viewport are one stand-in, so its
## list of writes holds their order.

signal frame_started

const FakeRuntime: GDScript = preload("res://tests/fake_foveation_runtime.gd")
const SUBSAMPLED_SETTING: String = "xr/openxr/foveation_with_subsampled_images"
const XR: String = "vrs=%d" % Viewport.VRS_XR
const OFF: String = "vrs=%d" % Viewport.VRS_DISABLED
var NONE: PackedStringArray = PackedStringArray()


func _begun(args: PackedStringArray, fake: RefCounted) -> FoveationSwitch:
	var chosen: FoveationSwitch = FoveationSwitch.parse(args, "", "")
	chosen.begin(fake, fake)
	return chosen


func test_each_level_sets_the_mode_before_the_level_and_off_puts_it_back() -> String:
	for level: int in [1, 2, 3]:
		var fake: RefCounted = FakeRuntime.new()
		_begun(PackedStringArray(["--foveation=%d" % level]), fake)
		if str(fake.writes) != str([XR, "level=%d" % level]):
			return "the launch switch %d wrote %s" % [level, fake.writes]
		fake = FakeRuntime.new()
		var chosen: FoveationSwitch = _begun(NONE, fake)
		chosen.choose(level, false)
		if str(fake.writes) != str([XR, "level=%d" % level, "dynamic=false"]):
			return "the menu's level %d wrote %s" % [level, fake.writes]
		if not chosen.lines[-1].contains("\"vrs\":\"xr\""):
			return "the line does not name the mode: %s" % chosen.lines[-1]
		fake.writes.clear()
		chosen.choose(0, false)
		if str(fake.writes) != str([OFF, "level=0", "dynamic=false"]):
			return "Off after %d wrote %s" % [level, fake.writes]
		if not chosen.lines[-1].contains("\"vrs\":\"off\""):
			return "the line after Off reads %s" % chosen.lines[-1]
	return ""


func test_the_timed_revert_puts_the_mode_back() -> String:
	var fake: RefCounted = FakeRuntime.new()
	var keep: FoveationKeep = FoveationKeep.new(_begun(NONE, fake))
	keep.choose(3, true)
	if fake.vrs_mode != Viewport.VRS_XR:
		return "level 3 left the mode at %d" % fake.vrs_mode
	keep.update(false, true, 0.0)
	keep.update(false, true, keep.spec.keep_seconds + 0.1)
	if keep.reverts != 1 or fake.vrs_mode != Viewport.VRS_DISABLED or fake.foveation_level != 0:
		return "after %d reverts: mode %d, level %d" % [keep.reverts, fake.vrs_mode, fake.foveation_level]
	return ""


func test_the_sessions_end_puts_the_mode_back_and_a_new_one_sets_it() -> String:
	var fake: RefCounted = FakeRuntime.new()
	var chosen: FoveationSwitch = _begun(PackedStringArray(["--foveation=2"]), fake)
	chosen.end()
	if fake.vrs_mode != Viewport.VRS_DISABLED:
		return "the end left the mode at %d" % fake.vrs_mode
	chosen.begin(fake, fake)
	if fake.vrs_mode != Viewport.VRS_XR:
		return "the next session left the mode at %d" % fake.vrs_mode
	var main: Node = (load("res://main.tscn") as PackedScene).instantiate()
	main.set("foveation", chosen)
	main.call("on_session_stopping")
	main.free()
	return "" if fake.vrs_mode == Viewport.VRS_DISABLED else "main's session end left the mode at %d" % fake.vrs_mode


func test_at_off_nothing_is_written_at_all() -> String:
	for args: PackedStringArray in [NONE, PackedStringArray(["--foveation-subsampled=perhaps"])]:
		var fake: RefCounted = FakeRuntime.new()
		var chosen: FoveationSwitch = _begun(args, fake)
		for frame: int in 300:
			chosen.advance(1.0 / 72.0)
			chosen.swapchain.step()
		chosen.end()
		if not fake.writes.is_empty():
			return "%s wrote %s" % [args, fake.writes]
	return ""


func test_a_real_viewport_takes_the_mode() -> String:
	var viewport: SubViewport = SubViewport.new()
	var chosen: FoveationSwitch = FoveationSwitch.parse(PackedStringArray(["--foveation=1"]), "", "")
	chosen.begin(FakeRuntime.new(), viewport)
	var on: int = viewport.vrs_mode
	chosen.choose(0, false)
	var off: int = viewport.vrs_mode
	viewport.free()
	chosen.end()  # The viewport is gone; nothing to put back.
	return "" if on == Viewport.VRS_XR and off == Viewport.VRS_DISABLED else "the modes were %d and %d" % [on, off]


func test_subsampled_images_are_off_in_the_project() -> String:
	var value: Variant = ProjectSettings.get_setting(SUBSAMPLED_SETTING, true)
	return "" if value == false else "%s is %s; Godot's own default is on" % [SUBSAMPLED_SETTING, value]


func test_the_subsampled_switch_is_read_applied_first_and_logged() -> String:
	var args: PackedStringArray = PackedStringArray(["--foveation=1", "--foveation-subsampled=on"])
	var from_extra: FoveationSwitch = FoveationSwitch.parse(NONE, "1", "", " on ")
	for chosen: FoveationSwitch in [FoveationSwitch.parse(args, "", "", "off"), from_extra]:
		var fake: RefCounted = FakeRuntime.new()
		chosen.begin(fake, fake)
		if str(fake.writes) != str(["subsampled=true", XR, "level=1"]):
			return "wrote %s" % [fake.writes]
		if not chosen.lines[0].ends_with("\"vrs\":\"xr\",\"subsampled\":true}"):
			return "the line reads %s" % chosen.lines[0]
	var off: FoveationSwitch = FoveationSwitch.parse(PackedStringArray(["--foveation-subsampled=off"]), "", "")
	return "" if off.has_subsampled and not off.subsampled else "off was not read"


func test_a_bad_subsampled_value_is_ignored_with_a_warning() -> String:
	for chosen: FoveationSwitch in [FoveationSwitch.parse(PackedStringArray(["--foveation-subsampled=1"]), "", ""),
			FoveationSwitch.parse(NONE, "", "", "1")]:
		if chosen.is_switched() or chosen.warnings.size() != 1 or not chosen.warnings[0].contains("subsampled \"1\""):
			return "switched %s, warnings %s" % [chosen.is_switched(), chosen.warnings]
	return ""


func test_the_eye_pictures_are_made_anew_only_between_off_and_a_level() -> String:
	var fake: RefCounted = FakeRuntime.new()
	fake.render_target_size_multiplier = 1.2
	var chosen: FoveationSwitch = _begun(NONE, fake)
	for change: Array in [[1, true], [3, false], [3, false], [0, true], [0, false]]:
		chosen.choose(change[0], false)
		fake.writes.clear()
		chosen.swapchain.step()
		var during: float = fake.render_target_size_multiplier
		for frame: int in 3:
			chosen.swapchain.step()
		var want: Array = ["size=%s" % during, "size=1.2"] if change[1] else []
		if str(fake.writes) != str(want) or (change[1] and is_equal_approx(during, 1.2)):
			return "to level %d wrote %s" % [change[0], fake.writes]
	return ""


func test_a_second_change_or_the_sessions_end_never_leaves_the_size_changed() -> String:
	var fake: RefCounted = FakeRuntime.new()
	var chosen: FoveationSwitch = _begun(NONE, fake)
	chosen.choose(1, false)
	chosen.swapchain.step()
	chosen.choose(0, false)  # While the size is changed: the next pictures follow level 0.
	chosen.swapchain.step()
	chosen.swapchain.step()
	if fake.render_target_size_multiplier != 1.0:
		return "a second change left the size at %s" % fake.render_target_size_multiplier
	chosen.choose(2, false)
	chosen.swapchain.step()
	chosen.end()
	return "" if fake.render_target_size_multiplier == 1.0 \
		else "the session's end left the size at %s" % fake.render_target_size_multiplier


func test_the_size_changes_at_the_start_of_the_next_two_frames() -> String:
	var fake: RefCounted = FakeRuntime.new()
	var swapchain: FoveationSwapchain = FoveationSwapchain.new()
	swapchain.remake(fake, frame_started)
	var sizes: Array[float] = [fake.render_target_size_multiplier]
	for frame: int in 3:
		frame_started.emit()
		sizes.append(fake.render_target_size_multiplier)
	var want: Array[float] = [1.0, FoveationSwapchain.NUDGE, 1.0, 1.0]
	return "" if sizes == want else "the sizes went %s, not %s" % [sizes, want]


func test_the_render_scale_holds_at_full_while_a_level_is_on() -> String:
	var eye: Vector2i = Vector2i(1000, 1000)
	var sent: Array[Rect2i] = []
	var viewport: SubViewport = SubViewport.new()
	viewport.use_xr = true
	var scaler: RenderScaler = RenderScaler.new()
	scaler.region.target_size = func() -> Vector2i: return eye
	scaler.region.send = func(next: Rect2i) -> void: sent.append(next)
	scaler.controller.scale = 0.8
	var shown: Array[float] = []
	for mode: Viewport.VRSMode in [Viewport.VRS_DISABLED, Viewport.VRS_XR, Viewport.VRS_DISABLED]:
		viewport.vrs_mode = mode
		scaler.tick(viewport)
		shown.append(RenderScaler.in_use)
	scaler._measuring = RID()  # As on the first headset frame.
	viewport.vrs_mode = Viewport.VRS_XR
	scaler.tick(viewport)
	shown.append(RenderScaler.in_use)
	viewport.free()
	scaler.region.reset()
	scaler.free()
	RenderScaler.in_use = 1.0
	if shown != [0.8, 1.0, 0.8, 1.0]:
		return "the scales in use were %s" % [shown]
	return "" if sent[1] == RenderRegion.WHOLE else "with a level on the region was %s" % sent[1]
