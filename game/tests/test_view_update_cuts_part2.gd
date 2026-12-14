extends RefCounted

## The stress scene's view update cuts, part 2 (#2324, PRF-2, PRF-8): the
## console gauges lay out a shape only when its value changed, the console
## read-outs skip a frame whose values read as the last one's, the light
## budget writes only an energy that changed, and the cockpit frame and panel
## are written only when they moved. Each keeps what is drawn the same; only
## the work for nothing new is skipped.


## Counts every write of its transform, in a tree or not.
class CountingFrame extends CockpitFrame:
	var writes: int = 0

	func _init(p_spec: CockpitSpec = null) -> void:
		super(p_spec)
		set_notify_local_transform(true)

	func _notification(what: int) -> void:
		if what == NOTIFICATION_LOCAL_TRANSFORM_CHANGED:
			writes += 1


static func _spec() -> CockpitSpec:
	return CockpitSpec.for_preset(ComfortPresetFiles.load_number(1))


static func _held(name: String) -> ConsoleReadoutValues:
	var values: ConsoleReadoutValues = ConsoleReadoutValues.new()
	values.primary = ["Pulse Cannon", ""] as Array[String]
	values.held = name
	values.held_id = name.to_snake_case()
	values.miners = 2
	return values


func test_a_gauge_lays_out_its_shape_only_when_its_value_changed() -> String:
	var spec: CockpitSpec = _spec()
	var console: ConsoleGauges = ConsoleGauges.new(spec.instruments)
	var problem: String = ""
	console.show_gauges(ShipGauges.of(1.0, 1.0, 1.0), 0.016)  # As built: nothing to lay out.
	var after_full: int = console.shape_draws
	console.show_gauges(ShipGauges.of(0.1, 1.0, 1.0), 0.016)
	var after_hit: int = console.shape_draws
	console.show_gauges(ShipGauges.of(0.1, 1.0, 1.0), 0.016)
	var hull: int = -1
	for index: int in console.instruments.size():
		if console.instruments[index].gauge == ShipGauges.HULL:
			hull = index
	var want: Array[Dictionary] = ConsoleGaugeShapes.pieces(console.style_of(hull),
		ConsoleGauges.shape_area(console.instruments[hull]), 0.1)
	if after_full != 0:
		problem = "a full ship laid out %d shapes the build already drew" % after_full
	elif after_hit != 1:
		problem = "a hull hit laid out %d shapes, not the hull's alone" % after_hit
	elif console.shape_draws != 1:
		problem = "a frame like the last laid out %d shapes" % (console.shape_draws - after_hit)
	elif console.drawn(hull) != want:
		problem = "the hull shows %s, not its value's pieces" % [console.drawn(hull)]
	elif console.low_frames[console.instruments[hull].id] != 2 or console.updates != 3:
		problem = "%d low frames of %d; a skipped layout must still count" % [
			console.low_frames[console.instruments[hull].id], console.updates]
	console.free()
	return problem


func test_read_outs_skip_a_frame_that_reads_as_the_last() -> String:
	var frame: CockpitFrame = CockpitFrame.new(_spec())
	var console: ConsoleReadouts = ConsoleReadouts.of_frame(frame)
	var problem: String = ""
	console.show_values(_held("Needle Gun"))
	var drawn: Dictionary = console.shown.duplicate()
	console.show_values(_held("Needle Gun"))
	if console.redraws != 1 or console.updates != 2:
		problem = "the same values drew %d times in %d frames" % [console.redraws, console.updates]
	elif console.shown != drawn:
		problem = "a skipped frame changed what is shown: %s" % console.shown
	else:
		console.show_values(_held("Arc Lance"))
		if console.redraws != 2 or not console.shown.values().has("Arc Lance"):
			problem = "a new held part did not draw: %s" % console.shown
	frame.free()
	return problem


func test_the_same_values_changed_in_place_still_draw() -> String:
	var frame: CockpitFrame = CockpitFrame.new(_spec())
	var console: ConsoleReadouts = ConsoleReadouts.of_frame(frame)
	var values: ConsoleReadoutValues = _held("Needle Gun")
	console.show_values(values)
	values.miners = 5
	console.show_values(values)
	var problem: String = ""
	if console.redraws != 2 or not console.shown.values().has("5"):
		problem = "values changed in place were skipped: %s" % console.shown
	frame.free()
	return problem


func test_values_compare_the_countdown_as_it_is_shown() -> String:
	var a: ConsoleReadoutValues = _held("Needle Gun")
	var b: ConsoleReadoutValues = _held("Needle Gun")
	a.countdown = 100.2
	b.countdown = 100.7  # Both read 1:40.
	if not a.same_as(b):
		return "two countdowns that read the same differ"
	b.countdown = 101.1
	if a.same_as(b):
		return "1:40 and 1:41 read the same"
	var warning: float = StatusPanel.MELTDOWN_WARNING_SECONDS
	a.countdown = warning
	b.countdown = warning - 0.001  # Across the edge of the warning colour.
	if a.same_as(b):
		return "the warning colour's edge was ignored"
	b = _held("Needle Gun")
	b.countdown = a.countdown
	b.cued = {CockpitReadout.HELD: "Picked up"} as Dictionary[String, String]
	if a.same_as(b) or a.same_as(null):
		return "a cue, or no values, read as the same"
	return ""


func test_a_steady_light_budget_writes_no_energy() -> String:
	var scene: Node3D = Node3D.new()
	var budget: LightBudget = LightBudget.new()
	scene.add_child(budget)
	var lamps: Array[Light3D] = []
	for index: int in 12:
		var lamp: OmniLight3D = OmniLight3D.new()
		lamp.position = Vector3(float(index + 1), 0.0, 0.0)
		scene.add_child(lamp)
		LightBudget.want(lamp, 2.0)
		lamps.append(lamp)
	for frame: int in 400:  # Long past every fade.
		budget.step(lamps, 1.0 / 90.0, Vector3.ZERO)
	var energies: Array[float] = []
	for lamp: Light3D in lamps:
		energies.append(lamp.light_energy)
	budget.step(lamps, 1.0 / 90.0, Vector3.ZERO)
	var problem: String = ""
	if budget.energy_writes != 0:
		problem = "a steady frame wrote %d energies" % budget.energy_writes
	else:
		var lit: int = 0
		for index: int in lamps.size():
			if lamps[index].light_energy != energies[index]:
				problem = "lamp %d moved from %s to %s" % [index, energies[index], lamps[index].light_energy]
			lit += 1 if lamps[index].light_energy == 2.0 else 0
		if problem == "" and lit != budget.slots():
			problem = "%d lamps lit, the budget keeps %d" % [lit, budget.slots()]
		if problem == "":
			lamps[0].visible = false
			budget.step(lamps, 1.0 / 90.0, Vector3.ZERO)
			if budget.energy_writes == 0 or lamps[0].light_energy != 0.0:
				problem = "hiding a lamp wrote nothing (energy %s)" % lamps[0].light_energy
	scene.free()
	return problem


func test_the_frame_and_panel_are_written_only_when_they_move() -> String:
	var frame: CountingFrame = CountingFrame.new(_spec())
	var panel: StatusPanel = StatusPanel.new()
	var at: Transform3D = Transform3D(Basis(Vector3.UP, 0.3), Vector3(0.0, 1.2, -0.1))
	RigViews.place_at(at, frame, panel)
	var first: int = frame.writes
	RigViews.place_at(at, frame, panel)
	var problem: String = ""
	if first != 1 or frame.writes != 1:
		problem = "the frame was written %d then %d times" % [first, frame.writes - first]
	elif panel.transform != StatusPanel.rig_transform(at):
		problem = "the panel is not at its place on the frame"
	else:
		var moved: Transform3D = at.translated(Vector3(0.0, 0.01, 0.0))
		RigViews.place_at(moved, frame, panel)
		if frame.writes != 2 or frame.transform != moved or panel.transform != StatusPanel.rig_transform(moved):
			problem = "a moved head did not move the frame and panel"
	panel.free()
	frame.free()
	return problem
