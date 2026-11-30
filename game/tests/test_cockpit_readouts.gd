extends RefCounted

## The cockpit file's `readouts` list (#1462, ARC-4): every key parses with
## its defaults, each bad value is rejected naming the field, and every
## shipped cockpit declares the slots, the hold, the tally and the countdown.

const VALID: Dictionary = {"id": "primary_1", "shows": "primary", "slot": 1, "yaw_deg": -3.6, "pitch_deg": -29}


static func _with(changes: Dictionary) -> Dictionary:
	var entry: Dictionary = VALID.duplicate()
	for key: Variant in changes:
		if changes[key] == null:
			entry.erase(key)
		else:
			entry[key] = changes[key]
	return entry


func test_every_kind_parses_with_defaults_for_the_look() -> String:
	var list: Array = [VALID,
		{"id": "s2", "shows": "secondary", "slot": 2, "yaw_deg": 0, "pitch_deg": 0},
		{"id": "h", "shows": "held", "yaw_deg": 0, "pitch_deg": 0},
		{"id": "c", "shows": "carried", "yaw_deg": 0, "pitch_deg": 0},
		{"id": "m", "shows": "miners", "yaw_deg": 0, "pitch_deg": 0},
		{"id": "t", "shows": "countdown", "yaw_deg": 0, "pitch_deg": 0}]
	var parsed: Variant = CockpitReadout.parse_list(list, 0.5)
	if parsed is String:
		return "a valid list was rejected: %s" % parsed
	var readouts: Array[CockpitReadout] = parsed
	if readouts.size() != 6 or readouts[0].slot != 1 or readouts[1].slot != 2 or readouts[2].slot != 0:
		return "parsed %d read-outs with slots %s, %s, %s" % [readouts.size(), readouts[0].slot,
			readouts[1].slot, readouts[2].slot]
	var fresh: CockpitReadout = CockpitReadout.new()
	if readouts[0].distance_m != fresh.distance_m or readouts[0].size_m != fresh.size_m \
			or readouts[0].label != "" or readouts[0].color != fresh.color:
		return "the defaults did not apply"
	return ""


func test_the_look_keys_parse() -> String:
	var parsed: Variant = CockpitReadout.parse_entry(_with({"distance_m": 0.4, "size_m": [0.05, 0.02],
		"label": "PRI 1", "color": [0.5, 0.6, 0.7]}), "r")
	if parsed is String:
		return parsed
	var readout: CockpitReadout = parsed
	if readout.distance_m != 0.4 or readout.size_m != Vector2(0.05, 0.02) or readout.label != "PRI 1" \
			or not readout.color.is_equal_approx(Color(0.5, 0.6, 0.7)):
		return "the look keys did not parse"
	return ""


func test_each_bad_entry_is_rejected_naming_the_field() -> String:
	var cases: Array = [
		[_with({"id": ""}), "r.id"],
		[_with({"shows": "speed"}), "r.shows"],
		[_with({"slot": null}), "r.slot is missing"],
		[_with({"slot": 0}), "r.slot is 0"],
		[_with({"slot": 1.5}), "r.slot is 1.5"],
		[_with({"slot": true}), "r.slot is true"],
		[_with({"shows": "held"}), "r.slot is given"],
		[_with({"yaw_deg": "x"}), "r.yaw_deg must be a number"],
		[_with({"pitch_deg": 91}), "r.pitch_deg is 91"],
		[_with({"pitch_deg": null}), "r.pitch_deg is missing"],
		[_with({"distance_m": 0.1}), "r.distance_m is 0.1"],
		[_with({"size_m": [0.05]}), "r.size_m must be"],
		[_with({"size_m": [0.05, 0.5]}), "r.size_m has 0.5"],
		[_with({"label": "A VERY LONG LABEL"}), "r.label"],
		[_with({"color": [2, 0, 0]}), "r.color"],
		[_with({"glow": 1}), "r has unknown key \"glow\""],
		["text", "r must be an object"],
	]
	for case: Array in cases:
		var parsed: Variant = CockpitReadout.parse_entry(case[0], "r")
		if not parsed is String or not str(parsed).begins_with(case[1]):
			return "%s gave %s, expected a message starting %s" % [case[0], parsed, case[1]]
	return ""


func test_a_bad_list_is_rejected_naming_the_entry() -> String:
	var cases: Array = [
		["x", "\"readouts\" must be a list"],
		[[VALID, VALID], "readouts[1].id \"primary_1\" is used twice"],
		[[VALID, _with({"id": "b", "shows": "kills"})], "readouts[1].shows"],
		[[_with({"distance_m": 0.6})], "readouts[0].distance_m is 0.6, not nearer"],
	]
	for case: Array in cases:
		var parsed: Variant = CockpitReadout.parse_list(case[0], 0.5)
		if not parsed is String or not str(parsed).begins_with(case[1]):
			return "%s gave %s, expected %s" % [case[0], parsed, case[1]]
	return ""


func test_a_cockpit_file_with_a_bad_read_out_is_rejected() -> String:
	var text: String = FileAccess.get_file_as_string("res://xr/cockpits/anchored.json")
	var data: Dictionary = JSON.parse_string(text)
	data["readouts"] = [_with({"shows": "kills"})]
	var spec: CockpitSpec = CockpitSpec.parse_json(JSON.stringify(data))
	if spec.error == "" or not spec.error.contains("readouts[0].shows"):
		return "a bad read-out gave \"%s\"" % spec.error
	data.erase("readouts")
	spec = CockpitSpec.parse_json(JSON.stringify(data))
	if spec.error != "" or not spec.readouts.is_empty():
		return "a file without read-outs gave \"%s\" and %d read-outs" % [spec.error, spec.readouts.size()]
	return ""


func test_shipped_cockpits_declare_every_slot_the_hold_the_tally_and_the_countdown() -> String:
	var ship: ShipState = ShipState.new()
	for number: int in range(1, ComfortPresetFiles.PATHS.size() + 1):
		var spec: CockpitSpec = CockpitSpec.for_preset(ComfortPresetFiles.load_number(number))
		if spec.error != "":
			return "preset %d: %s" % [number, spec.error]
		var have: Array[String] = []
		for readout: CockpitReadout in spec.readouts:
			have.append("%s%d" % [readout.shows, readout.slot])
		var want: Array[String] = ["held0", "carried0", "miners0", "countdown0"]
		for slot: int in ship.primary_slots.size():
			want.append("primary%d" % (slot + 1))
		for slot: int in ship.secondary_slots.size():
			want.append("secondary%d" % (slot + 1))
		for key: String in want:
			if not have.has(key):
				return "preset %d declares no %s read-out" % [number, key]
	return ""
