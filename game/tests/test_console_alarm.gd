extends RefCounted

## The console's Alarm read-out (#2540, RUN-6, AUD-3, DEV-7, ARC-3, MP-2): the
## owner heard a chime from time to time and could not tell what it meant.
## The chime is the `ALARM_RAISED` cue (`alarm_raised.wav`), played once for
## each alarm step crossed. The read-out names the alarm's step, read from the
## simulation's alarm and never written, and for a time set in data after
## each chime shows what it means; no line shows without a chime.

const CHIME: String = "res://data/audio/alarm_raised.wav"


static func _shipped_alarm(level: float) -> Alarm:
	var alarm: Alarm = Alarm.parse_json(FileAccess.get_file_as_string(RunLevelRules.ALARM_FILE))
	alarm.level = level
	return alarm


static func _console() -> ConsoleReadouts:
	return ConsoleReadouts.new(CockpitSpec.for_preset(ComfortPresetFiles.load_number(1)).readouts)


static func _alarm_index(console: ConsoleReadouts) -> int:
	return console.readouts.find(console.readout_showing(CockpitReadout.ALARM))


static func _chime(level: float) -> SimEvent:
	return SimEvent.new(SimEvent.Kind.ALARM_RAISED, 0, level)


func test_the_shipped_alarm_has_the_steps_the_words_are_written_for() -> String:
	var alarm: Alarm = _shipped_alarm(0.0)
	if alarm.error != "":
		return alarm.error
	if alarm.steps != ([0.35, 0.7] as Array[float]):
		return "the alarm's steps are %s; the read-out's words were written for 0.35 and 0.7" % [alarm.steps]
	return ""


func test_every_preset_declares_the_alarm_read_out_captioned_alarm() -> String:
	for number: int in range(1, ComfortPresetFiles.PATHS.size() + 1):
		var readout: CockpitReadout = null
		for found: CockpitReadout in CockpitSpec.for_preset(ComfortPresetFiles.load_number(number)).readouts:
			if found.shows == CockpitReadout.ALARM:
				readout = found
		if readout == null:
			return "preset %d declares no alarm read-out" % number
		if readout.label.to_lower() != "alarm":
			return "preset %d captions the alarm \"%s\"" % [number, readout.label]
	return ""


func test_the_read_out_shows_the_step_at_levels_0_0_4_and_0_8_and_writes_nothing() -> String:
	var console: ConsoleReadouts = _console()
	var index: int = _alarm_index(console)
	var want: Dictionary[float, String] = {0.0: "Calm", 0.4: "Step 1/2", 0.8: "Step 2/2"}
	var problem: String = ""
	for level: float in want:
		var alarm: Alarm = _shipped_alarm(level)
		var before: int = hash([alarm.level, alarm.steps_passed, alarm.steps])
		var values: ConsoleReadoutValues = ConsoleReadoutValues.take(null, null, null, ConsoleCues.new(), alarm)
		console.show_values(values)
		var shown: String = console.shown.get("alarm", "")
		if problem == "" and shown != want[level]:
			problem = "at %s the alarm reads \"%s\", not \"%s\"" % [level, shown, want[level]]
		if problem == "" and console.face_view(index).count_labels().map(func(l: Label3D) -> String: return l.text) != [want[level]]:
			problem = "at %s the plate draws %s" % [level, console.face_view(index).count_labels()]
		if problem == "" and (not console.is_drawn(index) or console.caption_label(index).text != "ALARM"):
			problem = "at %s the plate is not drawn with its caption" % level
		if problem == "" and hash([alarm.level, alarm.steps_passed, alarm.steps]) != before:
			problem = "reading the alarm at %s changed it" % level
	console.free()
	return problem


func test_the_last_step_draws_in_the_warning_colour_and_no_alarm_hides_the_plate() -> String:
	var console: ConsoleReadouts = _console()
	var index: int = _alarm_index(console)
	var problem: String = ""
	console.show_values(ConsoleReadoutValues.take(null, null, null, ConsoleCues.new(), _shipped_alarm(0.8)))
	if console.face_view(index).count_labels()[0].modulate != StatusPanel.HULL_WARNING_COLOR:
		problem = "step 2/2 draws in %s" % console.face_view(index).count_labels()[0].modulate
	console.show_values(ConsoleReadoutValues.take(null, null, null, ConsoleCues.new(), _shipped_alarm(0.4)))
	if problem == "" and console.face_view(index).count_labels()[0].modulate == StatusPanel.HULL_WARNING_COLOR:
		problem = "step 1/2 already draws in the warning colour"
	console.show_values(ConsoleReadoutValues.take(null, null, null, ConsoleCues.new(), null))
	if problem == "" and console.is_drawn(index):
		problem = "a level with no alarm still draws the alarm plate"
	console.free()
	return problem


func test_the_chime_is_the_alarm_raised_cue_and_only_it_starts_the_line() -> String:
	var table: SoundCueTable = SoundCueTable.load_file()
	for kind: int in SimEvent.Kind.values():
		var cue: SoundCue = table.cue(SoundCueTable.kind_cue(kind))
		var chimes: bool = cue != null and cue.sound == CHIME
		var cues: ConsoleCues = ConsoleCues.new()
		cues.hear([SimEvent.new(kind, 0, 0.35)] as Array[SimEvent])
		var lined: bool = cues.is_cued(CockpitReadout.ALARM)
		if chimes != (kind == SimEvent.Kind.ALARM_RAISED):
			return "%s %s the alarm chime" % [SimEvent.Kind.keys()[kind], "plays" if chimes else "does not play"]
		if lined != chimes:
			return "%s %s the alarm line" % [SimEvent.Kind.keys()[kind], "starts" if lined else "does not start"]
	return ""


func test_each_chime_shows_its_meaning_on_the_alarm_read_out_for_the_data_time() -> String:
	var cues: ConsoleCues = ConsoleCues.new()
	var seconds: float = cues.look.alarm.seconds
	var console: ConsoleReadouts = _console()
	var problem: String = ""
	for step: Array in [[0.35, 0.4, "Noise woke the mine"], [0.7, 0.8, "Mine on full alert"]]:
		cues.take(null, null, seconds)  # The last line has run out.
		cues.hear([_chime(step[0])] as Array[SimEvent])
		cues.take(null, null, seconds - 0.1)
		console.show_values(ConsoleReadoutValues.take(null, null, null, cues, _shipped_alarm(step[1])))
		if problem == "" and console.shown.get("alarm", "") != step[2]:
			problem = "after the chime at %s the alarm reads \"%s\"" % [step[0], console.shown.get("alarm", "")]
		cues.take(null, null, 0.2)
		console.show_values(ConsoleReadoutValues.take(null, null, null, cues, _shipped_alarm(step[1])))
		if problem == "" and console.shown.get("alarm", "") == step[2]:
			problem = "the line for %s outlasted its %s seconds" % [step[0], seconds]
	if problem == "" and cues.alarm_heard != 2:
		problem = "two chimes counted %d" % cues.alarm_heard
	console.free()
	return problem


func test_no_line_shows_while_the_alarm_rises_without_a_chime() -> String:
	var cues: ConsoleCues = ConsoleCues.new()
	var console: ConsoleReadouts = _console()
	var problem: String = ""
	for level: float in [0.1, 0.3, 0.5, 0.75]:
		cues.hear([SimEvent.new(SimEvent.Kind.WALL_IMPACT, 0, 1.0)] as Array[SimEvent])
		cues.take(null, null, 0.5)
		console.show_values(ConsoleReadoutValues.take(null, null, null, cues, _shipped_alarm(level)))
		var shown: String = console.shown.get("alarm", "")
		if problem == "" and (cues.is_cued(CockpitReadout.ALARM) or not (shown == "Calm" or shown.begins_with("Step"))):
			problem = "with no chime at %s the alarm reads \"%s\"" % [level, shown]
	console.free()
	return problem


func test_a_flown_alarm_chimes_once_per_step_and_each_chime_lines_the_console() -> String:
	var sim: Sim = Sim.new(2540, 1, BoxBounds.new(Vector3(-50, -50, -400), Vector3(50, 50, 50)))
	var alarm: Alarm = _shipped_alarm(0.0)
	alarm.rise_per_second = 0.2
	sim.set_alarm_rules(alarm, 1.0)
	var cues: ConsoleCues = ConsoleCues.new()
	var lines: Array[String] = []
	for tick: int in 60 * 6:
		sim.step([ShipInput.new()] as Array[ShipInput])
		cues.hear(sim.last_events)
		if cues.is_cued(CockpitReadout.ALARM) and not lines.has(cues.text_of(CockpitReadout.ALARM)):
			lines.append(cues.text_of(CockpitReadout.ALARM))
	if sim.alarm.steps_passed != 2 or cues.alarm_heard != 2:
		return "the alarm passed %d steps and %d chimes were heard" % [sim.alarm.steps_passed, cues.alarm_heard]
	if lines != (["Noise woke the mine", "Mine on full alert"] as Array[String]):
		return "the console showed %s" % [lines]
	return ""


func test_the_words_load_and_bad_ones_are_rejected_naming_the_key() -> String:
	var shipped: ConsoleCueLook = ConsoleCueLook.load_file()
	if shipped.error != "":
		return shipped.error
	for line: String in shipped.alarm.every_line(2):
		if line.length() > shipped.alarm.text_limit:
			return "\"%s\" is over the alarm's %d characters" % [line, shipped.alarm.text_limit]
	var good: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(ConsoleCueLook.DEFAULT_FILE))
	var bad: Dictionary[String, Callable] = {
		"seconds": func(a: Dictionary) -> void: a["seconds"] = 0.0,
		"text_limit": func(a: Dictionary) -> void: a["text_limit"] = 2.5,
		"step_text": func(a: Dictionary) -> void: a["step_text"] = "Step",
		"lines": func(a: Dictionary) -> void: a["lines"] = [{"from": 0.5, "text": "x"}],
		"calm_text": func(a: Dictionary) -> void: a["calm_text"] = "far too many words for the plate",
		"colour": func(a: Dictionary) -> void: a["colour"] = 1,
	}
	for key: String in bad:
		var data: Dictionary = good.duplicate(true)
		bad[key].call(data["alarm"])
		var look: ConsoleCueLook = ConsoleCueLook.parse_json(JSON.stringify(data))
		if not look.error.contains(key):
			return "a bad %s gave \"%s\"" % [key, look.error]
	var words: ConsoleAlarmWords = shipped.alarm
	if words.line_for(0.2) != "Alarm rising" or words.line_for(0.95) != "Mine on full alert":
		return "a level between the steps found the wrong line"
	return ""
