extends RefCounted

## The held map's effects file (#1996, part 1 of #614; MAP-1, CMF-3, CMF-8,
## ARC-4): the shipped file is read whole, preset 1 sweeps at a strength no
## higher than the others, each preset can be switched off in data, and a bad
## value is refused with the field named and every effect off.

const GOOD: String = "{\"sweep_seconds\": 0.6, \"sweep_band\": 0.2, \"sweep_strength\": 0.8, \"preset_1_strength\": 0.4, \"draw_in_seconds\": 0.8, \"shimmer_depth\": 0.05, \"shimmer_hz\": 0.6, \"sweep_on\": {\"1\": true, \"2\": true, \"3\": true, \"4\": true, \"custom\": true}, \"draw_in_on\": {\"1\": true, \"2\": true, \"3\": true, \"4\": true, \"custom\": true}, \"shimmer_on\": {\"1\": false, \"2\": false, \"3\": true, \"4\": true, \"custom\": false}}"


func test_the_shipped_file_loads_with_preset_1_on_and_lower() -> String:
	var effects: MapEffects = MapEffects.load_file()
	if effects.error != "":
		return effects.error
	if effects.sweep_seconds < 0.3 or effects.sweep_seconds > 1.0:
		return "the sweep takes %s s, the issue asks about 0.6" % effects.sweep_seconds
	if effects.sweep_strength_for(1) <= 0.0:
		return "the sweep is off on preset 1; the issue wants it on by default"
	for number: int in [2, 3, 4, 5]:
		if effects.sweep_strength_for(1) >= effects.sweep_strength_for(number):
			return "preset 1's sweep %s is not below preset %d's %s" \
					% [effects.sweep_strength_for(1), number, effects.sweep_strength_for(number)]
	return ""


func test_each_preset_reads_its_own_strength_and_switch() -> String:
	var effects: MapEffects = MapEffects.parse(GOOD)
	if effects.error != "":
		return effects.error
	var want: Dictionary = {1: 0.4, 2: 0.8, 3: 0.8, 4: 0.8, 5: 0.8}
	for number: int in want:
		if not is_equal_approx(effects.sweep_strength_for(number), float(want[number])):
			return "preset %d sweeps at %s, want %s" % [number, effects.sweep_strength_for(number), want[number]]
	for key: String in MapEffects.PRESET_KEYS:
		var off: MapEffects = MapEffects.parse(GOOD.replace("\"%s\": true" % key, "\"%s\": false" % key))
		if off.error != "":
			return off.error
		for number: int in [1, 2, 3, 4, 5]:
			var expect_off: bool = MapEffects.key_for(number) == key
			if (off.sweep_strength_for(number) == 0.0) != expect_off:
				return "with %s off, preset %d sweeps at %s" % [key, number, off.sweep_strength_for(number)]
	if MapEffects.key_for(5) != MapEffects.CUSTOM_KEY or MapEffects.key_for(3) != "3":
		return "the custom mode or preset 3 reads the wrong switch"
	return ""


func test_a_bad_value_is_refused_with_the_field_named_and_everything_off() -> String:
	var cases: Dictionary = {
		"[]": "top level",
		"{": "invalid JSON",
		GOOD.replace("\"sweep_seconds\": 0.6", "\"sweep_seconds\": 0.05"): "\"sweep_seconds\" is 0.05",
		GOOD.replace("\"sweep_seconds\": 0.6", "\"sweep_seconds\": 4"): "\"sweep_seconds\" is 4",
		GOOD.replace("\"sweep_band\": 0.2", "\"sweep_band\": 0.9"): "\"sweep_band\" is 0.9",
		GOOD.replace("\"sweep_strength\": 0.8", "\"sweep_strength\": true"): "\"sweep_strength\" must be a number",
		GOOD.replace("\"sweep_strength\": 0.8", "\"sweep_strength\": 1.5"): "\"sweep_strength\" is 1.5",
		GOOD.replace("\"preset_1_strength\": 0.4", "\"preset_1_strength\": 0.9"): "\"preset_1_strength\" 0.9 must not be above",
		GOOD.replace("\"sweep_band\": 0.2, ", ""): "missing key \"sweep_band\"",
		GOOD.replace("{\"sweep_seconds\"", "{\"flicker\": 1, \"sweep_seconds\""): "unknown key \"flicker\"",
		GOOD.replace("\"3\": true, ", ""): "\"sweep_on\" is missing preset \"3\"",
		GOOD.replace("\"3\": true", "\"3\": 1"): "\"sweep_on.3\" must be true or false",
		GOOD.replace("\"custom\": true", "\"custom\": true, \"5\": true"): "\"sweep_on\" has unknown preset \"5\"",
		GOOD.replace("{\"1\": true, \"2\": true, \"3\": true, \"4\": true, \"custom\": true}", "true"): "\"sweep_on\" must be an object",
	}
	for text: String in cases:
		var effects: MapEffects = MapEffects.parse(text)
		if not effects.error.contains(cases[text]):
			return "%s gave '%s', expected '%s'" % [text, effects.error, cases[text]]
		for number: int in [1, 2, 3, 4, 5]:
			if effects.sweep_strength_for(number) != 0.0:
				return "a refused file still sweeps on preset %d" % number
	return ""


func test_a_missing_file_names_its_path_and_turns_everything_off() -> String:
	var effects: MapEffects = MapEffects.load_file("res://xr/no_such_map_effects.json")
	if not effects.error.contains("no_such_map_effects.json"):
		return "the error '%s' does not name the path" % effects.error
	for number: int in [1, 2, 3, 4, 5]:
		if effects.sweep_strength_for(number) != 0.0:
			return "a missing file still sweeps on preset %d" % number
	return ""


## #1997: the draw-in's time and per-preset switch are data too.
func test_the_draw_in_time_and_switches_are_read_and_checked() -> String:
	var shipped: MapEffects = MapEffects.load_file()
	if shipped.error != "":
		return shipped.error
	for number: int in [1, 2, 3, 4, 5]:
		if shipped.draw_in_seconds_for(number) < 0.5 or shipped.draw_in_seconds_for(number) > 1.2:
			return "the shipped draw-in takes %s s on preset %d; the issue asks about 0.8" \
					% [shipped.draw_in_seconds_for(number), number]
	var off: MapEffects = MapEffects.parse(GOOD.replace("\"draw_in_on\": {\"1\": true", "\"draw_in_on\": {\"1\": false"))
	if off.error != "" or off.draw_in_seconds_for(1) != 0.0 or off.draw_in_seconds_for(2) != 0.8 \
			or off.sweep_strength_for(1) <= 0.0:
		return "switching the draw-in off on preset 1 gave %s s there, %s s on 2 (%s)" \
				% [off.draw_in_seconds_for(1), off.draw_in_seconds_for(2), off.error]
	var cases: Dictionary = {
		GOOD.replace("\"draw_in_seconds\": 0.8", "\"draw_in_seconds\": 5"): "\"draw_in_seconds\" is 5",
		GOOD.replace("\"draw_in_seconds\": 0.8", "\"draw_in_seconds\": -1"): "\"draw_in_seconds\" is -1",
		GOOD.replace("\"draw_in_seconds\": 0.8, ", ""): "missing key \"draw_in_seconds\"",
		GOOD.replace("\"draw_in_on\": {\"1\": true, ", "\"draw_in_on\": {"): "\"draw_in_on\" is missing preset \"1\"",
	}
	for text: String in cases:
		var effects: MapEffects = MapEffects.parse(text)
		if not effects.error.contains(cases[text]):
			return "%s gave '%s', expected '%s'" % [text, effects.error, cases[text]]
		if effects.draw_in_seconds_for(2) != 0.0:
			return "a refused file still draws in"
	if not is_equal_approx(MapEffects.parse(GOOD.replace("\"draw_in_seconds\": 0.8", "\"draw_in_seconds\": 0")).draw_in_seconds_for(2), 0.0):
		return "0 s is refused"
	return ""


## #1998: the shimmer's depth, speed and per-preset switch are data, held to
## a slight, slow shimmer: at most a tenth of the brightness, at most 2 Hz.
func test_the_shimmer_is_off_on_presets_1_and_2_and_its_limits_are_held() -> String:
	var shipped: MapEffects = MapEffects.load_file()
	if shipped.error != "":
		return shipped.error
	for number: int in [1, 2]:
		if shipped.shimmer_depth_for(number) != 0.0:
			return "the shipped shimmer is on preset %d; the issue wants it off there" % number
	for number: int in [3, 4]:
		if shipped.shimmer_depth_for(number) <= 0.0:
			return "the shipped shimmer is off on preset %d; the issue wants it on there" % number
	if shipped.shimmer_depth > 0.1 or shipped.shimmer_hz > 2.0:
		return "the shipped shimmer is %s deep at %s Hz, past 0.1 or 2 Hz" % [shipped.shimmer_depth, shipped.shimmer_hz]
	var good: MapEffects = MapEffects.parse(GOOD)
	if good.error != "" or not is_equal_approx(good.shimmer_depth_for(3), 0.05) \
			or not is_equal_approx(good.shimmer_hz, 0.6) or good.shimmer_depth_for(5) != 0.0:
		return "GOOD read as %s deep on 3, %s Hz, %s on custom (%s)" \
				% [good.shimmer_depth_for(3), good.shimmer_hz, good.shimmer_depth_for(5), good.error]
	var cases: Dictionary = {
		GOOD.replace("\"shimmer_depth\": 0.05", "\"shimmer_depth\": 0.2"): "\"shimmer_depth\" is 0.2",
		GOOD.replace("\"shimmer_depth\": 0.05", "\"shimmer_depth\": -0.01"): "\"shimmer_depth\" is -0.01",
		GOOD.replace("\"shimmer_hz\": 0.6", "\"shimmer_hz\": 5"): "\"shimmer_hz\" is 5",
		GOOD.replace("\"shimmer_hz\": 0.6", "\"shimmer_hz\": 0"): "\"shimmer_hz\" is 0",
		GOOD.replace("\"shimmer_hz\": 0.6", "\"shimmer_hz\": false"): "\"shimmer_hz\" must be a number",
		GOOD.replace("\"shimmer_depth\": 0.05, ", ""): "missing key \"shimmer_depth\"",
		GOOD.replace("\"shimmer_on\": {\"1\": false, ", "\"shimmer_on\": {"): "\"shimmer_on\" is missing preset \"1\"",
		GOOD.replace("\"shimmer_on\": {\"1\": false", "\"shimmer_on\": {\"1\": 0"): "\"shimmer_on.1\" must be true or false",
	}
	for text: String in cases:
		var effects: MapEffects = MapEffects.parse(text)
		if not effects.error.contains(cases[text]):
			return "%s gave '%s', expected '%s'" % [text, effects.error, cases[text]]
		for number: int in [1, 2, 3, 4, 5]:
			if effects.shimmer_depth_for(number) != 0.0:
				return "a refused file still shimmers on preset %d" % number
	return ""
