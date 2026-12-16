class_name FlightTestRun
extends RefCounted

## One flight test from start to finish for a `FlightTestWiring`: starting it,
## taking its result or skip, saving a later preset switch, applying presets,
## and showing or dropping its panel. Split out of `flight_test_wiring.gd`
## (#2492, DEV-1) to keep it well under 300 lines; every function works on the
## `FlightTestWiring` it is handed, so the test's state stays in one place and
## its log lines are unchanged.


static func begin_test(wiring: FlightTestWiring, rig: Node3D, again: bool) -> void:
	wiring._again = again
	wiring._preset_before = wiring._comfort.number
	wiring._finish_handled = false
	wiring._result_left_s = 0.0
	wiring._menu_held_s = 0.0
	drop_panel(wiring)  # A result still showing from the last test.
	wiring.answers = FlightTestAnswers.load_file(wiring.answers_path)
	wiring.test = FlightTestSession.new(FlightTestPlan.load_file(wiring.plan_path))
	if wiring.test.finished():
		# A rejected plan cannot be flown; the next start tries again.
		push_warning("Meltdown: flight test not run, its plan was rejected")
		wiring.test = null
		apply(wiring, wiring._preset_before if again else FlightTestSession.SKIP_PRESET)
		wiring._known_preset = wiring._preset_before if again else wiring.choice.preset()
		return
	print("Meltdown: flight test started")
	apply(wiring, wiring.test.preset_now())
	wiring.panel = FlightTestPanel.new()
	if rig != null:
		rig.add_child(wiring.panel)


static func finish(wiring: FlightTestWiring) -> void:
	wiring._finish_handled = true
	if wiring._again and wiring.test.skipped():
		# A skipped rerun changes nothing: the old preset, the saved choice untouched.
		apply(wiring, wiring._preset_before)
		wiring._known_preset = wiring._preset_before
		wiring._result_left_s = 0.0  # No recommendation to show; the panel goes.
		print("Meltdown: flight test skipped, preset %d kept" % wiring._preset_before)
		return
	var number: int = wiring.test.recommended()
	apply(wiring, number)
	wiring.choice.finish_test(number)
	wiring.choice.save_to(wiring.choice_path)
	wiring._known_preset = number
	wiring._result_left_s = FlightTestWiring.RESULT_SECONDS
	print("Meltdown: flight test %s, preset %d" % ["skipped" if wiring.test.skipped() else "done", number])


## A preset switch after the test (CMF-4 "changeable any time"); the custom
## mode is saved with its file's base preset (#806).
static func save(wiring: FlightTestWiring, number: int) -> void:
	var taken: bool = wiring.choice.set_custom(wiring._comfort.custom().base) \
		if number == ComfortPresetFiles.CUSTOM_NUMBER else wiring.choice.set_preset(number)
	if taken:
		wiring.choice.save_to(wiring.choice_path)
	wiring._known_preset = number


static func apply(wiring: FlightTestWiring, number: int) -> void:
	if wiring._comfort.number != number:
		wiring._apply_preset.call(number)


## The panel sits where the status panel does, at the cockpit frame's head
## point, so it moves only with a recentre (CMF-8).
static func show(wiring: FlightTestWiring, delta_seconds: float) -> void:
	if wiring.panel == null:
		return
	if wiring._finish_handled:
		wiring._result_left_s -= delta_seconds
		if wiring._result_left_s <= 0.0:
			drop_panel(wiring)
			return
	var frame: CockpitFrame = wiring._comfort.cockpit_frame
	wiring.panel.transform = wiring.panel.rig_transform(frame.transform if frame != null else Transform3D.IDENTITY)
	wiring.panel.show_session(wiring.test)


static func drop_panel(wiring: FlightTestWiring) -> void:
	if wiring.panel == null:
		return
	if wiring.panel.is_inside_tree():
		wiring.panel.queue_free()
	else:
		wiring.panel.free()
	wiring.panel = null
