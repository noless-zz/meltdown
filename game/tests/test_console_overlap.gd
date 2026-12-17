extends RefCounted

## Nothing drawn on the console shares space (#1684, #1686, #1689, GFX-2,
## CMF-8, ARC-4): on all four cockpits, with every read-out at each value and
## cue the shipped data can give it, no plate meets another, every caption,
## icon, number and bar stays on its own plate and clear of its neighbours, no
## line is longer than the look's text limit, and each gauge's caption clears
## its bar. The measuring itself (`ConsoleBoxes`) is checked on made-up
## consoles too, including plates that overlap.

const COCKPITS: Array[String] = ["anchored", "guided", "open", "glass"]
## Far more than a level holds, so a count never reads wider in flight.
const BIG_COUNT: int = 99


static func _spec(cockpit: String) -> CockpitSpec:
	return CockpitSpec.load_file("res://xr/cockpits/%s.json" % cockpit)


## Each shipped weapon's id, name and most rounds (-1 when it uses none).
static func _weapons() -> Array[Dictionary]:
	var found: Array[Dictionary] = []
	for file: String in DirAccess.get_files_at("res://data/weapons"):
		if file.ends_with(".json"):
			var data: Variant = JSON.parse_string(FileAccess.get_file_as_string("res://data/weapons".path_join(file)))
			if data is Dictionary:
				var most: int = int((data as Dictionary).get("ammo_max", 0))
				found.append({"id": file.get_basename(), "name": str((data as Dictionary).get("name", "Weapon")),
					"rounds": most if most > 0 else -1})
	return found


## Every part id the hold can carry.
static func _part_ids() -> Array[String]:
	var ids: Array[String] = []
	for dir: String in ["res://data/weapons", "res://data/ship_parts"]:
		for file: String in DirAccess.get_files_at(dir):
			if file.ends_with(".json"):
				ids.append(file.get_basename())
	return ids


## Values for case `turn`: each slot and the hold take the turn's weapon or
## part, secondaries at their most rounds and, every other turn, at none;
## carried takes every kind at `BIG_COUNT` or only the turn's; a cue is up on
## the turn's line. The countdown is at its widest.
static func _values(turn: int) -> ConsoleReadoutValues:
	var weapons: Array[Dictionary] = _weapons()
	var parts: Array[String] = _part_ids()
	var kinds: Array[String] = []
	kinds.assign(StatusPanelTally.shipped_names().keys())
	kinds.sort()
	var values: ConsoleReadoutValues = ConsoleReadoutValues.new()
	var weapon: Dictionary = weapons[turn % weapons.size()]
	for slot: int in CockpitReadout.MAX_SLOT:
		var filled: bool = (turn + slot) % 5 != 4
		values.primary.append(weapon["name"] if filled else "")
		values.primary_ids.append(weapon["id"] if filled else "")
		values.secondary.append(weapon["name"] if filled else "")
		values.secondary_ids.append(weapon["id"] if filled else "")
		values.rounds.append(-1 if not filled else (0 if turn % 2 == 1 and weapon["rounds"] > 0 else weapon["rounds"]))
	values.held_id = parts[turn % parts.size()]
	values.held = values.held_id.capitalize()
	if turn % 3 == 0:
		for kind: String in kinds:
			values.carried_counts[kind] = BIG_COUNT
	else:
		values.carried_counts[kinds[turn % kinds.size()]] = BIG_COUNT
	values.miners = BIG_COUNT
	values.countdown = 59.0 * 60.0 + 59.0
	var lines: Array[String] = [CockpitReadout.HELD, CockpitReadout.CARRIED, CockpitReadout.MINERS]
	values.cued[lines[turn % lines.size()]] = "cue"
	# The Alarm read-out (#2540) takes each of its words in turn, its chime's
	# lines among them, so the widest is measured too.
	var words: ConsoleAlarmWords = ConsoleCueLook.load_file().alarm
	var alarm_lines: Array[String] = words.every_line(2)
	values.alarm_steps = 2
	values.alarm_step = turn % 3
	values.alarm_text = words.step_words(values.alarm_step, 2)
	if turn % 2 == 1:
		values.cued[CockpitReadout.ALARM] = alarm_lines[turn % alarm_lines.size()]
	return values


static func _turns() -> int:
	return maxi(_weapons().size(), _part_ids().size()) * 2


func test_nothing_on_the_console_overlaps_on_any_cockpit_at_any_shipped_value() -> String:
	for cockpit: String in COCKPITS:
		var spec: CockpitSpec = _spec(cockpit)
		if spec.error != "":
			return "%s: %s" % [cockpit, spec.error]
		var gauges: ConsoleGauges = ConsoleGauges.new(spec.instruments)
		var readouts: ConsoleReadouts = ConsoleReadouts.new(spec.readouts)
		var problem: String = ""
		for turn: int in _turns():
			readouts.show_values(_values(turn))
			problem = ConsoleBoxes.overlap_problem(ConsoleBoxes.boxes(gauges, readouts))
			if problem != "":
				problem = "turn %d: %s" % [turn, problem]
				break
		gauges.free()
		readouts.free()
		if problem != "":
			return "%s cockpit: %s" % [cockpit, problem]
	return ""


func test_no_read_out_draws_a_word_line_longer_than_the_text_limit() -> String:
	var spec: CockpitSpec = _spec("open")
	var readouts: ConsoleReadouts = ConsoleReadouts.new(spec.readouts)
	var limit: int = readouts.look.text_limit()
	# The Alarm read-out's wider plate holds its own, longer limit (#2540).
	var alarm_limit: int = ConsoleCueLook.load_file().alarm.text_limit
	var problem: String = ""
	for turn: int in _turns():
		readouts.show_values(_values(turn))
		for index: int in readouts.readouts.size():
			var lines: Array[String] = [readouts.caption_label(index).text]
			for label: Label3D in readouts.face_view(index).count_labels():
				lines.append(label.text)
			for line: String in lines:
				var most: int = alarm_limit if readouts.readouts[index].shows == CockpitReadout.ALARM else limit
				if problem == "" and line.length() > most:
					problem = "%s draws \"%s\", over %d characters" % [readouts.readouts[index].id, line, most]
	readouts.free()
	return problem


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
	# An empty console: each read-out but the countdown and the alarm (#2540)
	# is a plate, a caption and the empty icon, and the miners' "0" beside its icon.
	var want: int = spec.instruments.size() * 4 + (spec.readouts.size() - 2) * 3 + 1
	if found.size() != want:
		return "%d boxes measured, want %d" % [found.size(), want]
	for box: Dictionary in found:
		if box["owner"] == "countdown" or box["owner"] == "alarm":
			return "the hidden %s was measured" % box["owner"]
		var rect: Rect2 = box["rect"]
		if rect.size.x <= 0.0 or rect.size.y <= 0.0 or rect.position.y > -20.0:
			return "%s %s measures %s" % [box["owner"], box["part"], rect]
	return ""
