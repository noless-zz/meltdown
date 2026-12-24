extends RefCounted

## A foveation level without the headset's density map is refused, and the
## `foveation` suite's `foveation_mode` check fails on it (#2792; GFX-1, PRF-1,
## DEV-6). Before #2758 such a level drew one flat colour. The dev menu's row
## shows a refusal in the same frame and never waits to keep it (#2907).

const FakeRuntime: GDScript = preload("res://tests/fake_foveation_runtime.gd")
const FakeXr: GDScript = preload("res://tests/fake_initialized_xr.gd")
const ModeCheck: GDScript = preload("res://acceptance/checks/foveation_mode_check.gd")
const MAIN_SCRIPT: String = "res://main.gd"
var NONE: PackedStringArray = PackedStringArray()


## A stand-in for a headset whose viewport never takes the VRS mode.
static func _stuck(level: int = 0) -> RefCounted:
	var fake: RefCounted = FakeRuntime.new(level, false)
	fake.mode_stuck = true
	return fake


static func _switch(level: int) -> FoveationSwitch:
	return FoveationSwitch.parse(PackedStringArray(["--foveation=%d" % level, "--foveation-dynamic=on"]), "", "")


static func _logged(chosen: FoveationSwitch) -> Dictionary:
	return JSON.parse_string(chosen.lines[-1].trim_prefix(FoveationSwitch.LOG_PREFIX))


func test_begin_without_the_mode_stays_at_off_and_logs_why() -> String:
	for level: int in [1, 2, 3]:
		for with_viewport: bool in [false, true]:
			var fake: RefCounted = _stuck()
			var chosen: FoveationSwitch = _switch(level)
			chosen.begin(fake, fake if with_viewport else null)
			var why: String = "level %d: %s" % [level,
				"the viewport's VRS mode stayed off" if with_viewport else "no headset viewport"]
			if chosen.in_use() != Vector2i.ZERO or fake.writes.has("level=%d" % level):
				return "%s: in use %s, wrote %s" % [why, chosen.in_use(), fake.writes]
			var line: Dictionary = _logged(chosen)
			if line.get("level") != 0.0 or line.get("refused") != why or chosen.refused != why:
				return "expected \"%s\", the line reads %s" % [why, chosen.lines[-1]]
	return ""


func test_the_projects_own_level_is_refused_too() -> String:
	var fake: RefCounted = _stuck(2)
	var chosen: FoveationSwitch = FoveationSwitch.parse(NONE, "", "")
	chosen.begin(fake, fake)
	return "" if fake.foveation_level == 0 and chosen.refused != "" else "level %d stayed, refused \"%s\"" % [
		fake.foveation_level, chosen.refused]


func test_a_menu_level_is_refused_and_a_good_choice_clears_it() -> String:
	var fake: RefCounted = _stuck()
	var chosen: FoveationSwitch = FoveationSwitch.parse(NONE, "", "")
	chosen.begin(fake, fake)
	if chosen.refused != "" or _logged(chosen).has("refused"):
		return "Off was refused: %s" % chosen.lines[-1]
	chosen.choose(3, true)
	if chosen.in_use() != Vector2i.ZERO or chosen.refused == "":
		return "the menu's level gave %s, refused \"%s\"" % [chosen.in_use(), chosen.refused]
	chosen.swapchain.step()
	if fake.render_target_size_multiplier != 1.0:
		return "the eye pictures are made anew though foveation never went on"
	fake.mode_stuck = false
	chosen.choose(3, true)
	if chosen.in_use() != Vector2i(3, 1) or chosen.refused != "" or _logged(chosen).has("refused"):
		return "with the mode taken: %s, %s" % [chosen.in_use(), chosen.lines[-1]]
	return ""


## A menu open on its Foveation row, over a switch in use at `level` whose mode
## is then stuck when `stuck`. Returns [wiring, runtime, clock].
static func _open_menu(level: int, dynamic: bool, stuck: bool) -> Array:
	var fake: RefCounted = FakeRuntime.new(level, dynamic)
	var chosen: FoveationSwitch = FoveationSwitch.parse(PackedStringArray(), "", "")
	chosen.begin(fake, fake)
	if stuck:
		fake.vrs_mode = Viewport.VRS_DISABLED
		fake.mode_stuck = true
	var wiring: DevMenuWiring = DevMenuWiring.new(null, ThumbstickMapping.new(), null, null, null, chosen)
	wiring.attach(null, null, null, Callable(), null, null)
	var tap: Dictionary = ControllerSampler.idle_values()
	tap["buttons"] = {ControllerSampler.MENU_BUTTON: true}
	wiring.read(tap, 10.0)
	wiring.read(DevMenuWalk.controls(""), 10.2)
	return [wiring, fake, DevMenuWalk.select_wired(wiring, DevMenuSpec.KIND_FOVEATION, 10.4)]


## The Foveation row as drawn on the panel, not as the model would word it.
static func _drawn(wiring: DevMenuWiring) -> String:
	for text: String in wiring.menu.texts():
		if text.contains("Foveation"):
			return text
	return "no Foveation row"


static func _keep_of(wiring: DevMenuWiring) -> FoveationKeep:
	return (wiring.entry_for(DevMenuSpec.KIND_FOVEATION) as DevMenuFoveation).keep


func test_a_refused_choice_shows_what_is_in_use_in_the_same_frame() -> String:
	for before: Vector2i in [Vector2i(0, 0), Vector2i(1, 0), Vector2i(2, 0), Vector2i(1, 1)]:
		var made: Array = _open_menu(before.x, before.y != 0, true)
		var wiring: DevMenuWiring = made[0]
		var now: float = DevMenuWalk.press_wired(wiring, DevMenuModel.RIGHT, made[2])
		var asked: String = _drawn(wiring)
		wiring.read(DevMenuWalk.controls(DevMenuModel.CONFIRM), now)  # One frame, and no more.
		var shown: Vector2i = wiring.menu.model.foveation
		var drawn: String = _drawn(wiring)
		var in_use: Vector2i = _keep_of(wiring).switch.in_use()
		var waits: bool = _keep_of(wiring).is_waiting()
		wiring.menu.free()
		if in_use.x != 0 or shown != in_use or waits:
			return "from %s: %s in use, the row holds %s, waiting %s" % [before, in_use, shown, waits]
		if drawn == asked or not drawn.contains("Off"):
			return "from %s the panel went from \"%s\" to \"%s\"" % [before, asked, drawn]
	return ""


func test_no_tone_follows_a_refused_choice_even_with_a_held() -> String:
	var made: Array = _open_menu(0, false, true)
	var wiring: DevMenuWiring = made[0]
	var now: float = DevMenuWalk.press_wired(wiring, DevMenuModel.RIGHT, made[2])
	now = DevMenuWalk.press_wired(wiring, DevMenuModel.CONFIRM, now)
	for i: int in 18 * 72:  # Past the hold that keeps and the wait that reverts.
		now += DevMenuWalk.FRAME
		wiring.read(DevMenuWalk.controls(DevMenuModel.CONFIRM), now)
	var cues: Array[String] = _keep_of(wiring).cues
	var shown: Vector2i = wiring.menu.model.foveation
	wiring.menu.free()
	return "" if cues.is_empty() and shown == Vector2i.ZERO else "cues %s, the row holds %s" % [cues, shown]


func test_a_refusal_ends_the_wait_of_an_earlier_choice() -> String:
	var fake: RefCounted = FakeRuntime.new(1, false)
	var chosen: FoveationSwitch = FoveationSwitch.parse(NONE, "", "")
	chosen.begin(fake, fake)
	var keep: FoveationKeep = FoveationKeep.new(chosen, FoveationKeepSpec.built_in())
	keep.choose(2, false)
	fake.vrs_mode = Viewport.VRS_DISABLED
	fake.mode_stuck = true
	keep.choose(3, false)
	keep.update(false, true, 0.0)
	keep.update(false, true, 20.0)
	keep.cancel()
	if keep.is_waiting() or keep.reverts != 0 or keep.cues != ["start"]:
		return "waiting %s, %d reverts, cues %s" % [keep.is_waiting(), keep.reverts, keep.cues]
	return "" if chosen.in_use() == Vector2i.ZERO else "%s is in use" % chosen.in_use()


func test_an_accepted_choice_stays_on_the_row_and_waits() -> String:
	var made: Array = _open_menu(0, false, false)
	var wiring: DevMenuWiring = made[0]
	var now: float = DevMenuWalk.press_wired(wiring, DevMenuModel.RIGHT, made[2])
	var asked: String = _drawn(wiring)
	wiring.read(DevMenuWalk.controls(DevMenuModel.CONFIRM), now)
	var drawn: String = _drawn(wiring)
	var waits: bool = _keep_of(wiring).is_waiting()
	var in_use: Vector2i = _keep_of(wiring).switch.in_use()
	wiring.menu.free()
	return "" if waits and drawn == asked and in_use == Vector2i(1, 0) else "waiting %s, \"%s\" became \"%s\", %s in use" % [
		waits, asked, drawn, in_use]


func test_the_check_wants_the_mode_only_above_level_0() -> String:
	for mode: String in ["off", "texture", "xr"]:
		for level: int in range(FoveationSwitch.MAX_LEVEL + 1):
			var measured: Dictionary = {}
			var verdict: Array = ModeCheck.judge(level, mode, "", measured)
			var want: String = AcceptanceReport.RESULT_PASS if level == 0 or mode == "xr" else AcceptanceReport.RESULT_FAIL
			if verdict[0] != want:
				return "level %d with %s gave %s" % [level, mode, verdict]
			if not str(verdict[1]).contains("level %d " % level) or not str(verdict[1]).contains("mode %s" % mode):
				return "the message does not name both values: %s" % verdict[1]
			if measured != {"foveation_level": level, "vrs_mode": mode}:
				return "measured %s" % measured
	return ""


## The check as the runner calls it, on a scene whose switch holds each case.
func test_the_check_reads_the_scenes_switch_and_fails_on_a_refused_level() -> String:
	var refused: FoveationSwitch = _switch(3)
	refused.begin(FakeRuntime.new())
	var lost: FoveationSwitch = _switch(2)
	var fake: RefCounted = FakeRuntime.new()
	lost.begin(fake, fake)
	var good: Array = _run_check(lost, true)
	fake.vrs_mode = Viewport.VRS_DISABLED  # Something else took the mode away.
	var cases: Array[Array] = [[good, AcceptanceReport.RESULT_PASS, "level 2"],
		[_run_check(lost, true), AcceptanceReport.RESULT_FAIL, "level 2 in use with VRS mode off"],
		[_run_check(refused, true), AcceptanceReport.RESULT_FAIL, "level 3: no headset viewport"],
		[_run_check(refused, false), AcceptanceReport.RESULT_SKIPPED, "no headset session"]]
	for case: Array in cases:
		if case[0][0] != case[1] or not str(case[0][1]).contains(case[2]):
			return "expected %s with \"%s\", got %s" % [case[1], case[2], case[0]]
	return ""


## Outside a running tree `get_viewport()` is null, so a unit test cannot see
## what `main.gd` hands over; this one reads the source text instead. On the
## headset the refusal and the suite's check see it.
func test_main_hands_its_viewport_to_the_switch() -> String:
	for line: String in FileAccess.get_file_as_string(MAIN_SCRIPT).split("\n"):
		if line.strip_edges().begins_with("foveation.begin("):
			return "" if line.contains("foveation.begin(openxr, get_viewport())") else "main.gd calls %s" % line.strip_edges()
	return "main.gd never begins its foveation switch"


static func _run_check(chosen: FoveationSwitch, session: bool) -> Array:
	var main: Node = (load("res://main.tscn") as PackedScene).instantiate()
	main.set("foveation", chosen)
	var runner: AcceptanceRunner = AcceptanceRunner.new()
	runner.main = main
	runner.xr_interface = FakeXr.new() if session else null
	runner.xr_begun = session
	var step: AcceptanceStep = AcceptanceStep.new()
	var verdict: Array = ModeCheck.judges()[ModeCheck.CHECK].call(step, runner, {})
	runner.free()
	main.free()
	return verdict
