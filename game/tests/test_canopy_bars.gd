extends RefCounted

## Shield and energy bars on the canopy frame beside the aim point (#2449,
## CMB-2, FLT-2, CMF-8, CMF-3, ARC-3, ARC-4).

const FILES: Array[String] = ["res://xr/cockpits/anchored.json", "res://xr/cockpits/guided.json",
	"res://xr/cockpits/open.json", "res://xr/cockpits/glass.json"]
const ENTRY: String = "{\"id\": \"shield\", \"gauge\": \"shield\", \"yaw_deg\": -24, \"pitch_deg\": 3, \"distance_m\": 0.4, \"size_m\": [0.008, 0.055], \"slant_deg\": 10, \"digit_m\": 0.011, \"color\": [0.35, 0.7, 1.0]}"


static func _bars(text: String) -> Variant:
	var json: JSON = JSON.new()
	json.parse("[%s]" % text)
	return CockpitCanopyBar.parse_list(json.data, 0.6, CockpitViewBlock.CLEAR_AHEAD_DEG)


static func _frame(index: int) -> CockpitFrame:
	return CockpitFrame.new(CockpitSpec.for_preset(ComfortPresetFiles.load_number(index + 1)))


func test_each_preset_file_has_a_cool_shield_and_a_warm_energy_bar() -> String:
	for path: String in FILES:
		var spec: CockpitSpec = CockpitSpec.load_file(path)
		if spec.error != "":
			return spec.error
		var gauges: Array[String] = []
		for bar: CockpitCanopyBar in spec.canopy_bars:
			gauges.append(bar.gauge)
		if gauges != [ShipGauges.SHIELD, ShipGauges.ENERGY]:
			return "%s has canopy bars for %s" % [path, gauges]
		var shield: Color = spec.canopy_bars[0].color
		var energy: Color = spec.canopy_bars[1].color
		if not (shield.b > shield.r and energy.r > energy.b):
			return "%s: shield %s is not cool or energy %s is not warm" % [path, shield, energy]
		if not (spec.canopy_bars[0].yaw_deg < 0.0 and spec.canopy_bars[1].yaw_deg > 0.0):
			return "%s: the bars are not either side of the middle" % path
	return ""


func test_every_preset_keeps_the_bars_outside_its_clear_middle() -> String:
	for number: int in ComfortPresetFiles.PATHS.size():
		var preset: ComfortPreset = ComfortPresetFiles.load_number(number + 1)
		var spec: CockpitSpec = CockpitSpec.for_preset(preset)
		if spec.canopy_bars.size() != 2:
			return "preset %d has %d canopy bars" % [number + 1, spec.canopy_bars.size()]
		for bar: CockpitCanopyBar in spec.canopy_bars:
			var nearest: float = bar.nearest_angle_deg()
			if nearest < CockpitViewBlock.CLEAR_AHEAD_DEG:
				return "preset %d's %s comes %.1f degrees from straight ahead" % [number + 1, bar.id, nearest]
			if absf(bar.yaw_deg) > spec.window_half_angle_h_deg or absf(bar.pitch_deg) > spec.window_half_angle_v_deg:
				return "preset %d's %s is outside its window" % [number + 1, bar.id]
	return ""


func test_a_bar_in_the_clear_middle_is_refused() -> String:
	var parsed: Variant = _bars(ENTRY.replace("\"yaw_deg\": -24", "\"yaw_deg\": -12"))
	if not (parsed is String and str(parsed).contains("from straight ahead")):
		return "a bar 12 degrees off the middle parsed to %s" % [parsed]
	var good: Variant = _bars(ENTRY)
	if good is String:
		return "the sample bar was refused: %s" % good
	return ""


func test_bad_entries_name_their_field() -> String:
	var cases: Dictionary[String, String] = {
		ENTRY.replace("\"shield\", \"yaw", "\"hull\", \"yaw"): "gauge",
		ENTRY.replace("\"slant_deg\": 10", "\"slant_deg\": 50"): "slant_deg",
		ENTRY.replace(", \"digit_m\": 0.011", ""): "digit_m is missing",
		ENTRY.replace("\"distance_m\": 0.4", "\"distance_m\": 0.7"): "distance_m",
		ENTRY.replace("[0.008, 0.055]", "[0.008, 0.5]"): "height",
		ENTRY + ", " + ENTRY: "used twice",
		ENTRY.replace("\"color\"", "\"colour\""): "unknown key",
	}
	for text: String in cases:
		var parsed: Variant = _bars(text)
		if not (parsed is String and str(parsed).contains(cases[text])):
			return "expected a message with \"%s\", got %s" % [cases[text], parsed]
	return ""


func test_the_bars_are_children_of_the_cockpit_not_the_camera() -> String:
	for index: int in FILES.size():
		var frame: CockpitFrame = _frame(index)
		var canopy: CanopyBars = CanopyBars.of_frame(frame)
		var owned: bool = canopy != null and canopy.get_parent() == frame
		frame.free()
		if not owned:
			return "preset %d's bars are not a child of its cockpit frame" % (index + 1)
	var rig_source: String = FileAccess.get_file_as_string("res://xr/canopy_bars.gd")
	if rig_source.contains("Camera3D") or rig_source.contains("XRCamera3D"):
		return "the bars mention a camera"
	return ""


func test_the_bars_follow_the_same_snapshot_as_the_console_gauges() -> String:
	var frame: CockpitFrame = _frame(0)
	var gauges: ShipGauges = ShipGauges.of(0.4, 0.63, 0.081)
	ConsoleGauges.feed(frame, gauges, 0.016)
	CanopyBars.feed(frame, gauges)
	var console: ConsoleGauges = ConsoleGauges.of_frame(frame)
	var canopy: CanopyBars = CanopyBars.of_frame(frame)
	var problem: String = ""
	for gauge: String in CockpitCanopyBar.GAUGES:
		var instrument_id: String = ""
		for instrument: CockpitInstrument in console.instruments:
			if instrument.gauge == gauge:
				instrument_id = instrument.id
		var bar: CockpitCanopyBar = canopy.bar_for(gauge)
		if canopy.shown[bar.id] != console.shown[instrument_id]:
			problem = "%s shows %s on the canopy and %s on the console" % [gauge, canopy.shown[bar.id],
				console.shown[instrument_id]]
	if problem == "" and (canopy.numbers["shield"] != 63 or canopy.numbers["energy"] != 8):
		problem = "the numbers read %s" % canopy.numbers
	var wiring: String = FileAccess.get_file_as_string("res://combat_wiring.gd")
	if problem == "" and not wiring.contains("ConsoleGauges.feed(frame, gauges, delta)\n\tCanopyBars.feed(frame, gauges)"):
		problem = "the scene does not feed the bars the console's snapshot"
	frame.free()
	return problem


func test_the_digits_and_fill_follow_the_value() -> String:
	var frame: CockpitFrame = _frame(3)
	var canopy: CanopyBars = CanopyBars.of_frame(frame)
	var lit: Array[int] = []
	for value: float in [1.0, 0.0, 0.88]:
		canopy.show_gauges(ShipGauges.of(1.0, value, value))
		lit.append(canopy.lit_segments(0))
	var empty_fill: float = canopy.instance_transform(1).basis.determinant()
	canopy.show_gauges(ShipGauges.of(1.0, 0.0, 0.0))
	empty_fill = canopy.instance_transform(1).basis.determinant()
	canopy.show_gauges(ShipGauges.of(1.0, 0.5, 0.5))
	var half: float = canopy.instance_transform(1).basis.y.length()
	var bar: CockpitCanopyBar = canopy.bars[0]
	frame.free()
	# "100" lights 2 + 6 + 6 segments, "0" six, "88" seven and seven.
	if lit != [14, 6, 14]:
		return "lit segments %s" % [lit]
	if empty_fill != 0.0:
		return "an empty bar still draws its fill"
	if absf(half - bar.size_m.y * 0.5) > 0.0001:
		return "a half bar's fill is %s high of %s" % [half, bar.size_m.y]
	return ""


func test_the_bars_add_at_most_two_draw_calls() -> String:
	for index: int in FILES.size():
		var frame: CockpitFrame = _frame(index)
		var canopy: CanopyBars = CanopyBars.of_frame(frame)
		var draws: int = canopy.draw_nodes().size()
		var nested: int = 0
		for child: Node in canopy.get_children():
			nested += child.get_child_count()
		frame.free()
		if draws > 2 or draws == 0 or nested != 0:
			return "preset %d's bars draw with %d nodes (%d nested)" % [index + 1, draws, nested]
	return ""


func test_a_value_change_never_blinks() -> String:
	var frame: CockpitFrame = _frame(1)
	var canopy: CanopyBars = CanopyBars.of_frame(frame)
	var low: ShipGauges = ShipGauges.of(1.0, 0.1, 0.1)
	canopy.show_gauges(low)
	var before: Array[Transform3D] = []
	for at: int in CanopyBars.PER_BAR:
		before.append(canopy.instance_transform(at))
	var steady: bool = true
	for frame_index: int in 30:
		canopy.show_gauges(low)
		for at: int in CanopyBars.PER_BAR:
			steady = steady and canopy.instance_transform(at) == before[at]
	frame.free()
	return "" if steady else "a steady low value changed what the bar draws"
