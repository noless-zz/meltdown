extends RefCounted

## The view update split into the view systems it runs (#2583, PRF-1, PRF-2):
## the frame_budget report lists each part with its mean and p95, the parts
## and the rest add up to the view update, and the main frame marks its parts.

const FRAME_S: float = 1.0 / 90.0
## The parts `MainFrame.advance_frame` and `CombatWiring.update` mark on a
## frame of a scene whose combat views are not built (no scene tree here).
const MAIN_FRAME_PARTS: Array[StringName] = [&"level_change", &"place_rig", &"comfort_views",
	&"hit_flash_and_music", &"cockpit_gauges", &"cockpit_readouts", &"voice_and_hints", &"map", &"status_panel"]


func test_marks_add_up_by_part_and_take_starts_over() -> String:
	ViewPartTimes.set_enabled(true)
	ViewPartTimes.add_usec(&"robot_views", 1500)
	ViewPartTimes.add_usec(&"robot_views", 500)
	ViewPartTimes.add_usec(&"map", 250)
	var taken: Dictionary[StringName, int] = ViewPartTimes.take()
	var again: Dictionary[StringName, int] = ViewPartTimes.take()
	ViewPartTimes.set_enabled(false)
	if taken.get(&"robot_views", 0) != 2000 or taken.get(&"map", 0) != 250:
		return "the marks were %s, expected robot_views 2000 and map 250" % taken
	if not again.is_empty():
		return "a second take still held %s" % again
	return ""


func test_marks_off_record_nothing() -> String:
	ViewPartTimes.set_enabled(false)
	ViewPartTimes.begin()
	ViewPartTimes.lap(&"level_view")
	ViewPartTimes.add_usec(&"map", 900)
	var taken: Dictionary[StringName, int] = ViewPartTimes.take()
	return "" if taken.is_empty() else "with the marks off %s was recorded" % taken


func test_a_lap_counts_from_the_last_mark() -> String:
	ViewPartTimes.set_enabled(true)
	ViewPartTimes.begin()
	OS.delay_usec(2000)
	ViewPartTimes.lap(&"first")
	ViewPartTimes.lap(&"second")  # Straight after: next to nothing.
	var taken: Dictionary[StringName, int] = ViewPartTimes.take()
	ViewPartTimes.set_enabled(false)
	if taken.get(&"first", 0) < 2000:
		return "a 2 ms lap was counted as %d usec" % taken.get(&"first", 0)
	if taken.get(&"second", 0) >= taken.get(&"first", 0):
		return "the second lap counted the first one's time again: %s" % taken
	return ""


func test_the_report_lists_each_part_with_mean_and_p95_and_they_add_up() -> String:
	var parts: AcceptanceCpuParts = AcceptanceCpuParts.new()
	# tick, robots, scripts (tick included), draw; the view update is 5 then 7 ms.
	parts.add(1.0, 0.5, 6.0, 2.0, {&"robot_views": 2000, &"bolt_sparks": 1000, &"map": 500})
	parts.add(1.0, 0.5, 8.0, 2.0, {&"robot_views": 3000, &"bolt_sparks": 2500, &"map": 500})
	var measurements: Dictionary = {}
	var summary: String = parts.report(measurements)
	var expected: Dictionary = {"cpu_view_part_robot_views_mean_ms": 2.5, "cpu_view_part_robot_views_p95_ms": 3.0,
		"cpu_view_part_bolt_sparks_mean_ms": 1.75, "cpu_view_part_map_mean_ms": 0.5,
		"cpu_view_part_rest_mean_ms": 1.25, "cpu_view_part_rest_p95_ms": 1.5, "view_parts_frames": 2}
	for key: String in expected:
		if not is_equal_approx(float(measurements.get(key, -1.0)), float(expected[key])):
			return "%s is %s, expected %s" % [key, measurements.get(key), expected[key]]
	var view: float = float(measurements["cpu_view_update_mean_ms"])
	var summed: float = 0.0
	for key: String in measurements:
		if key.begins_with("cpu_view_part_") and key.ends_with("_mean_ms"):
			summed += float(measurements[key])
	if absf(summed - view) > 0.1 * view:
		return "the parts add up to %.3f ms, not within 10%% of the view update's %.3f" % [summed, view]
	if not is_equal_approx(float(measurements["view_parts_sum_mean_ms"]), summed):
		return "view_parts_sum_mean_ms is %s, the parts add up to %s" % [measurements["view_parts_sum_mean_ms"], summed]
	if measurements.get("view_update_costliest", "") != "robot_views":
		return "the costliest part is %s, expected robot_views" % measurements.get("view_update_costliest")
	for shown: String in ["view update parts", "robot_views 2.50/3.00", "rest 1.25/1.50", "costliest robot_views"]:
		if not summary.contains(shown):
			return "the summary does not show '%s': %s" % [shown, summary]
	return ""


func test_a_part_missing_from_a_frame_counts_zero_there() -> String:
	var views: AcceptanceViewParts = AcceptanceViewParts.new()
	views.add(4.0, {&"map": 1000})
	views.add(4.0, {&"bolt_sparks": 3000})  # First seen on the second frame.
	for part: String in ["map", "bolt_sparks", AcceptanceViewParts.REST]:
		if (views.samples[part] as Array).size() != 2:
			return "%s has %d frames, not 2" % [part, (views.samples[part] as Array).size()]
	if not is_equal_approx(views.mean_ms("bolt_sparks"), 1.5) or not is_equal_approx(views.mean_ms("map"), 0.5):
		return "a missing frame was not counted as 0: bolt_sparks %.2f, map %.2f" % [
			views.mean_ms("bolt_sparks"), views.mean_ms("map")]
	if not is_equal_approx(views.mean_ms(AcceptanceViewParts.REST), 2.0):
		return "the rest is %.2f, expected 2.00" % views.mean_ms(AcceptanceViewParts.REST)
	return ""


func test_a_frame_whose_view_update_was_not_read_is_not_split() -> String:
	var parts: AcceptanceCpuParts = AcceptanceCpuParts.new()
	parts.add(1.0, 0.5, 0.0, 2.0, {&"map": 1000})
	var measurements: Dictionary = {}
	var summary: String = parts.report(measurements)
	if measurements.has("cpu_view_part_map_mean_ms") or not summary.contains("no frames split"):
		return "a frame without a view update was split: %s" % summary
	return ""


func test_the_main_frame_marks_its_view_systems() -> String:
	var main: Node = (load("res://main.tscn") as PackedScene).instantiate()
	ViewPartTimes.set_enabled(true)
	var started: int = Time.get_ticks_usec()
	for frame: int in 3:
		main.call("advance_frame", FRAME_S)
	var elapsed: int = Time.get_ticks_usec() - started
	var taken: Dictionary[StringName, int] = ViewPartTimes.take()
	ViewPartTimes.set_enabled(false)
	main.free()
	var marked: int = 0
	for part: StringName in taken:
		marked += taken[part]
	for part: StringName in MAIN_FRAME_PARTS:
		if not taken.has(part):
			return "the main frame did not mark %s; it marked %s" % [part, taken.keys()]
	if marked > elapsed:
		return "the parts add up to %d usec, more than the %d the frames took" % [marked, elapsed]
	return ""


func test_the_scene_view_systems_mark_their_own_process() -> String:
	# The runner has no scene tree, so their `_process` is read, not run.
	for pair: Array in [["res://view/level_view.gd", "level_view"], ["res://view/light_budget.gd", "light_budget"],
			["res://view/projectile_view.gd", "projectiles"], ["res://view/bolt_sparks.gd", "bolt_sparks"],
			["res://view/bolt_flashes.gd", "bolt_flashes"], ["res://view/bolt_scorches.gd", "bolt_scorches"],
			["res://view/reactor_view.gd", "reactor"], ["res://xr/xr_rig.gd", "rig_hands_and_labels"]]:
		var source: String = FileAccess.get_file_as_string(pair[0])
		var process: int = source.find("func _process(")
		var next: int = source.find("\nfunc ", process + 1)
		var body: String = source.substr(process, next - process if next > 0 else -1)
		if process < 0 or not body.contains("ViewPartTimes.begin()") or not body.contains("ViewPartTimes.lap(&\"%s\")" % pair[1]):
			return "%s's _process does not mark %s" % [pair[0], pair[1]]
	return ""
