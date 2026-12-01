extends RefCounted

## Nothing written on the console runs off its own plate (#1684, GFX-2,
## CMF-8, ARC-4): on all four cockpits, with every read-out at each value and
## cue the shipped data can give it, every caption, value and bar stays on its
## own plate, and each gauge's caption clears its bar. The measuring itself
## (`ConsoleBoxes`) is checked on made-up consoles too, including plates that
## overlap, which the shipped cockpit files still do (#1684's follow-up).

const COCKPITS: Array[String] = ["anchored", "guided", "open", "glass"]
## Far more than a level holds, so a count never reads wider in flight.
const BIG_COUNT: int = 99


static func _spec(cockpit: String) -> CockpitSpec:
	return CockpitSpec.load_file("res://xr/cockpits/%s.json" % cockpit)


## The weapon names and the readable part ids the shipped data can put on the
## console.
static func _weapon_names() -> Array[String]:
	var names: Array[String] = []
	for file: String in DirAccess.get_files_at("res://data/weapons"):
		if file.ends_with(".json"):
			var data: Variant = JSON.parse_string(FileAccess.get_file_as_string("res://data/weapons".path_join(file)))
			if data is Dictionary and (data as Dictionary).has("name"):
				names.append(str(data["name"]))
	return names


static func _part_names() -> Array[String]:
	var names: Array[String] = []
	for dir: String in ["res://data/weapons", "res://data/ship_parts"]:
		for file: String in DirAccess.get_files_at(dir):
			if file.ends_with(".json"):
				names.append(file.get_basename().capitalize())
	return names


## Every text the read-out showing `shows` can be given: its values and its cues.
static func _candidates(shows: String) -> Array[String]:
	var cues: ConsoleCueLook = ConsoleCueLook.load_file()
	var names: Dictionary[String, String] = StatusPanelTally.shipped_names()
	var found: Array[String] = []
	match shows:
		CockpitReadout.PRIMARY, CockpitReadout.SECONDARY:
			found.assign(_weapon_names())
			found.append(ConsoleReadoutValues.EMPTY)
		CockpitReadout.HELD:
			var parts: Array[String] = _part_names()
			found.assign(parts)
			for key: String in ["picked_up_text", "slotted_text", "dumped_text", "replaced_text"]:
				for part: String in parts:
					found.append(cues.texts[key].replace("{part}", part).replace("{old}", _longest(parts)))
		CockpitReadout.CARRIED:
			var tally: StatusPanelTally = StatusPanelTally.new(StatusPanelLook.shared(), names)
			var all: Dictionary[String, int] = {}
			for kind: String in names:
				all[kind] = BIG_COUNT
				found.append(cues.texts["carried_text"].replace("{rise}", str(BIG_COUNT))
					.replace("{name}", names[kind]).replace("{count}", str(BIG_COUNT)))
			found.append(tally.items_text(all))
		CockpitReadout.MINERS:
			found.append(str(BIG_COUNT))
			found.append(cues.texts["miners_text"].replace("{count}", str(BIG_COUNT)))
		CockpitReadout.COUNTDOWN:
			found.append(ConsoleReadoutValues.countdown_text(59.0 * 60.0 + 59.0))
	return found


static func _longest(texts: Array[String]) -> String:
	var longest: String = ""
	for text: String in texts:
		if text.length() > longest.length():
			longest = text
	return longest


## Values that put `pick`'s choice of each read-out's candidates on every one.
static func _values(readouts: ConsoleReadouts, pick: Callable) -> ConsoleReadoutValues:
	var values: ConsoleReadoutValues = ConsoleReadoutValues.new()
	values.primary = ["", "", "", ""]
	values.secondary = ["", "", "", ""]
	values.countdown = 59.0 * 60.0 + 59.0
	for readout: CockpitReadout in readouts.readouts:
		var text: String = str(pick.call(_candidates(readout.shows)))
		match readout.shows:
			CockpitReadout.PRIMARY:
				values.primary[readout.slot - 1] = text
			CockpitReadout.SECONDARY:
				values.secondary[readout.slot - 1] = text
			CockpitReadout.HELD, CockpitReadout.CARRIED, CockpitReadout.MINERS:
				values.cued[readout.shows] = text
	return values


func test_no_text_runs_off_its_plate_on_any_cockpit_at_any_shipped_value() -> String:
	for cockpit: String in COCKPITS:
		var spec: CockpitSpec = _spec(cockpit)
		if spec.error != "":
			return "%s: %s" % [cockpit, spec.error]
		var gauges: ConsoleGauges = ConsoleGauges.new(spec.instruments)
		var readouts: ConsoleReadouts = ConsoleReadouts.new(spec.readouts)
		var problem: String = ""
		# Every candidate in turn on every read-out at once, then the longest.
		var turns: int = 0
		for readout: CockpitReadout in readouts.readouts:
			turns = maxi(turns, _candidates(readout.shows).size())
		var picks: Array[Callable] = [func(texts: Array[String]) -> String: return _longest(texts)]
		for turn: int in turns:
			picks.append(func(texts: Array[String]) -> String: return texts[turn % texts.size()])
		for pick: Callable in picks:
			readouts.show_values(_values(readouts, pick))
			problem = ConsoleBoxes.spill_problem(ConsoleBoxes.boxes(gauges, readouts))
			if problem != "":
				break
		gauges.free()
		readouts.free()
		if problem != "":
			return "%s cockpit: %s" % [cockpit, problem]
	return ""


func test_each_gauge_caption_clears_its_bar_on_every_cockpit() -> String:
	for cockpit: String in COCKPITS:
		var gauges: ConsoleGauges = ConsoleGauges.new(_spec(cockpit).instruments)
		var found: Array[Dictionary] = ConsoleBoxes.boxes(gauges, null)
		gauges.free()
		for box: Dictionary in found:
			if box["part"] != ConsoleBoxes.CAPTION:
				continue
			var bar: Rect2 = ConsoleBoxes.rect_of(found, box["owner"], ConsoleBoxes.BAR)
			if ConsoleBoxes.shared(box["rect"], bar):
				return "%s cockpit: %s's caption %s meets its bar %s" % [cockpit, box["owner"], box["rect"], bar]
	return ""


func test_a_value_too_long_for_its_plate_is_cut_with_an_ellipsis_but_shown_whole() -> String:
	var readouts: ConsoleReadouts = ConsoleReadouts.new(_spec("open").readouts)
	var index: int = readouts.readouts.find(readouts.readout_showing(CockpitReadout.HELD))
	var values: ConsoleReadoutValues = ConsoleReadoutValues.new()
	var long: String = "Vectored Thrusters replaced Glass Core Shield"
	values.held = long
	readouts.show_values(values)
	var drawn: String = readouts.value_label(index).text
	var shown: String = readouts.shown["held"]
	var deg: float = ConsoleReadouts.text_angle_deg(readouts.value_label(index), readouts.readouts[index].distance_m)
	values.held = "Needle Gun"
	readouts.show_values(values)
	var short: String = readouts.value_label(index).text
	readouts.free()
	if shown != long:
		return "the read-out keeps \"%s\", not the whole value" % shown
	if drawn == long or not (drawn.ends_with(ConsoleReadouts.CUT_MARK) or drawn.ends_with(ConsoleReadouts.CUT_MARK_PLAIN)):
		return "a far too long value is drawn as \"%s\"" % drawn
	if not long.begins_with(drawn.trim_suffix(ConsoleReadouts.CUT_MARK).trim_suffix(ConsoleReadouts.CUT_MARK_PLAIN)):
		return "the cut value \"%s\" is not the start of the whole" % drawn
	if absf(deg - ConsoleReadouts.MIN_VALUE_DEG) > 0.01:
		return "a cut value is drawn at %.2f degrees, not the floor" % deg
	if short != "Needle Gun":
		return "a value that fits is drawn as \"%s\"" % short
	return ""


func test_cutting_keeps_a_fitting_text_and_never_returns_more_than_the_room() -> String:
	var font: Font = ThemeDB.fallback_font
	var text: String = "Breaker Charge"
	var width: float = font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, ConsoleReadouts.FONT_SIZE).x
	if ConsoleReadouts.cut_to_fit(text, font, ConsoleReadouts.FONT_SIZE, width + 1.0) != text:
		return "a text that fits was cut"
	for room: float in [width * 0.7, width * 0.3, 1.0]:
		var cut: String = ConsoleReadouts.cut_to_fit(text, font, ConsoleReadouts.FONT_SIZE, room)
		var cut_width: float = font.get_string_size(cut, HORIZONTAL_ALIGNMENT_LEFT, -1, ConsoleReadouts.FONT_SIZE).x
		if cut == text or (cut_width > room and cut.length() > ConsoleReadouts.CUT_MARK_PLAIN.length()):
			return "cut to %.0f px gave \"%s\", %.0f px" % [room, cut, cut_width]
	return ""


func test_the_measure_finds_text_over_a_neighbour_and_outside_its_plate() -> String:
	var plate_a: Rect2 = Rect2(0.0, 0.0, 10.0, 4.0)
	var plate_b: Rect2 = Rect2(10.5, 0.0, 10.0, 4.0)
	var apart: Array[Dictionary] = [
		{"owner": "a", "part": ConsoleBoxes.PLATE, "rect": plate_a},
		{"owner": "a", "part": ConsoleBoxes.VALUE, "rect": Rect2(1.0, 0.5, 8.0, 1.5)},
		{"owner": "b", "part": ConsoleBoxes.PLATE, "rect": plate_b},
		{"owner": "b", "part": ConsoleBoxes.VALUE, "rect": Rect2(11.0, 0.5, 8.0, 1.5)},
	]
	if ConsoleBoxes.overlap_problem(apart) != "" or ConsoleBoxes.spill_problem(apart) != "":
		return "apart read-outs were found to overlap: %s" % ConsoleBoxes.overlap_problem(apart)
	var spill: Array[Dictionary] = apart.duplicate(true)
	spill[1]["rect"] = Rect2(1.0, 0.5, 12.0, 1.5)
	var spilled: String = ConsoleBoxes.spill_problem(spill)
	if spilled != "a value reaches outside its plate":
		return "a value spilling over its plate gave \"%s\"" % spilled
	var crowd: Array[Dictionary] = apart.duplicate(true)
	crowd[2]["rect"] = Rect2(9.0, 0.0, 10.0, 4.0)
	if ConsoleBoxes.overlap_problem(crowd) != "a plate and b plate overlap":
		return "overlapping plates gave \"%s\"" % ConsoleBoxes.overlap_problem(crowd)
	if ConsoleBoxes.spill_problem(crowd) != "":
		return "the spill measure judged the plates: %s" % ConsoleBoxes.spill_problem(crowd)
	var crossed: Array[Dictionary] = apart.duplicate(true)
	crossed[3]["rect"] = Rect2(8.5, 0.5, 2.0, 1.5)
	crossed[2]["rect"] = Rect2(8.0, 0.0, 12.5, 4.0)
	if ConsoleBoxes.overlap_problem(crossed) != "a plate and b plate overlap":
		return "crossed read-outs gave \"%s\"" % ConsoleBoxes.overlap_problem(crossed)
	var touching: Array[Dictionary] = apart.duplicate(true)
	touching[2]["rect"] = Rect2(10.0, 0.0, 10.0, 4.0)
	if ConsoleBoxes.overlap_problem(touching) != "":
		return "plates sharing an edge were found to overlap"
	return ""


func test_the_measure_reads_a_built_console_and_leaves_a_hidden_countdown_out() -> String:
	var spec: CockpitSpec = _spec("anchored")
	var gauges: ConsoleGauges = ConsoleGauges.new(spec.instruments)
	var readouts: ConsoleReadouts = ConsoleReadouts.new(spec.readouts)
	var found: Array[Dictionary] = ConsoleBoxes.boxes(gauges, readouts)
	gauges.free()
	readouts.free()
	var want: int = spec.instruments.size() * 4 + (spec.readouts.size() - 1) * 3
	if found.size() != want:
		return "%d boxes measured, want %d" % [found.size(), want]
	for box: Dictionary in found:
		if box["owner"] == "countdown":
			return "the hidden countdown was measured"
		var rect: Rect2 = box["rect"]
		if rect.size.x <= 0.0 or rect.size.y <= 0.0 or rect.position.y > -20.0:
			return "%s %s measures %s" % [box["owner"], box["part"], rect]
	return ""
