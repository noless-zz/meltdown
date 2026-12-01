extends RefCounted

## Hull, shield and energy cannot be confused at a glance (#1685, playtest
## #1653, GFX-2, ARC-3, ARC-4): each has its own shape and icon from the
## console look data, and full, low and empty (the shield's "down") each change
## what the instrument draws, at the thresholds in the data, without a word of
## text and without blinking.

const COCKPITS: Array[String] = ["anchored", "guided", "open", "glass"]
const GAUGES: Array[String] = [ShipGauges.HULL, ShipGauges.SHIELD, ShipGauges.ENERGY]
## How far a piece's corner may reach past its area, metres: rounding only.
const EDGE_TOLERANCE_M: float = 0.0002


static func _look() -> ConsoleGaugeLook:
	return ConsoleGaugeLook.load_file()


static func _shipped_text() -> String:
	return FileAccess.get_file_as_string(ConsoleGaugeLook.DEFAULT_FILE)


## The three values every gauge is drawn at: full, low and empty or down.
static func _states(style: ConsoleGaugeStyle) -> Dictionary[String, float]:
	return {"full": 1.0, "low": style.low_below * 0.5 + style.empty_below * 0.5, "empty": style.empty_below}


static func _lit(found: Array[Dictionary]) -> int:
	var lit: int = 0
	for piece: Dictionary in found:
		lit += 1 if piece["lit"] else 0
	return lit


func test_the_shipped_look_covers_each_gauge_with_its_own_shape_and_icon() -> String:
	var look: ConsoleGaugeLook = _look()
	if look.error != "":
		return look.error
	var shapes: Array[String] = []
	var icons: Array[String] = []
	for gauge: String in GAUGES:
		var style: ConsoleGaugeStyle = look.style_for(gauge)
		if style.gauge != gauge or style.icon_parts.is_empty():
			return "%s has no icon in the look data" % gauge
		if shapes.has(style.shape) or icons.has(style.icon_key()):
			return "%s shares its shape \"%s\" or its icon with another gauge" % [gauge, style.shape]
		shapes.append(style.shape)
		icons.append(style.icon_key())
	return ""


func test_the_look_data_is_rejected_when_two_gauges_share_a_shape_or_an_icon() -> String:
	var data: Dictionary = JSON.parse_string(_shipped_text())
	var same_shape: Dictionary = data.duplicate(true)
	same_shape["energy"]["shape"] = same_shape["hull"]["shape"]
	var problem: String = ConsoleGaugeLook.parse_json(JSON.stringify(same_shape)).error
	if not problem.contains("share the shape"):
		return "a shared shape gave \"%s\"" % problem
	var same_icon: Dictionary = data.duplicate(true)
	same_icon["shield"]["icon"] = same_icon["hull"]["icon"]
	problem = ConsoleGaugeLook.parse_json(JSON.stringify(same_icon)).error
	if not problem.contains("share an icon"):
		return "a shared icon gave \"%s\"" % problem
	return ""


func test_a_bad_look_entry_names_the_key_at_fault() -> String:
	var data: Dictionary = JSON.parse_string(_shipped_text())
	var cases: Array = [
		["shape", "dial", "hull.shape \"dial\""],
		["pieces", 1, "hull.pieces must be"],
		["pieces", 3.5, "hull.pieces must be"],
		["low_below", 1.5, "hull.low_below must be"],
		["empty_below", 0.5, "hull.empty_below 0.5 must be under low_below"],
		["icon", [], "hull.icon must be a list"],
		["icon", [[0, 0, 1.2, 0.2, 0]], "reaches outside the unit square"],
		["low_color", [1, 0], "hull.low_color"],
		["blink", true, "unknown key \"blink\""],
	]
	for case: Array in cases:
		var broken: Dictionary = data.duplicate(true)
		broken["hull"][case[0]] = case[1]
		var problem: String = ConsoleGaugeLook.parse_json(JSON.stringify(broken)).error
		if not problem.contains(case[2]):
			return "%s = %s gave \"%s\", not \"%s\"" % [case[0], case[1], problem, case[2]]
	var without: Dictionary = data.duplicate(true)
	without.erase("energy")
	if ConsoleGaugeLook.parse_json(JSON.stringify(without)).error != "energy is missing":
		return "a look without energy was taken"
	return ""


func test_the_states_start_at_the_thresholds_in_the_data() -> String:
	for gauge: String in GAUGES:
		var style: ConsoleGaugeStyle = _look().style_for(gauge)
		var want: Dictionary = {
			1.0: ConsoleGaugeStyle.NORMAL,
			style.low_below: ConsoleGaugeStyle.NORMAL,
			style.low_below - 0.001: ConsoleGaugeStyle.LOW,
			style.empty_below + 0.001: ConsoleGaugeStyle.LOW,
			style.empty_below: ConsoleGaugeStyle.EMPTY,
			0.0: ConsoleGaugeStyle.EMPTY,
		}
		for value: float in want:
			if style.state_of(value) != want[value]:
				return "%s at %s is %s, not %s" % [gauge, value, style.state_of(value), want[value]]
	return ""


func test_full_low_and_empty_each_draw_differently_on_every_gauge() -> String:
	for gauge: String in GAUGES:
		var style: ConsoleGaugeStyle = _look().style_for(gauge)
		var area: Rect2 = Rect2(-0.025, -0.015, 0.05, 0.011)
		var drawn: Dictionary[String, Array] = {}
		for state: String in _states(style):
			var found: Array[Dictionary] = ConsoleGaugeShapes.pieces(style, area, _states(style)[state])
			if found.size() != ConsoleGaugeShapes.count(style):
				return "%s %s draws %d pieces, not %d" % [gauge, state, found.size(), ConsoleGaugeShapes.count(style)]
			for earlier: String in drawn:
				if drawn[earlier] == found:
					return "%s draws the same when %s as when %s" % [gauge, state, earlier]
			drawn[state] = found
		if _lit(drawn["full"]) != style.pieces or _lit(drawn["empty"]) != 0:
			return "%s lights %d of %d full and %d empty" % [gauge, _lit(drawn["full"]), style.pieces, _lit(drawn["empty"])]
		for piece: Dictionary in drawn["full"]:
			if piece["lit"] and piece["color"] != style.color:
				return "%s's full blocks are %s, not its colour" % [gauge, piece["color"]]
		for piece: Dictionary in drawn["low"]:
			var want: Color = ConsoleGaugeShapes.block_color(style, ConsoleGaugeStyle.LOW, piece["lit"])
			if piece["lit"] and piece["color"] != style.low_color:
				return "%s's low blocks are %s, not the warning colour" % [gauge, piece["color"]]
			if not piece["lit"] and style.shape != ConsoleGaugeStyle.CELLS and piece["color"] != want:
				return "%s's empty blocks when low are %s, not the dim warning colour" % [gauge, piece["color"]]
	return ""


func test_the_shield_goes_hollow_when_down_and_the_battery_case_warns() -> String:
	var area: Rect2 = Rect2(-0.025, -0.015, 0.05, 0.011)
	var shield: ConsoleGaugeStyle = _look().style_for(ShipGauges.SHIELD)
	var up: Array[Dictionary] = ConsoleGaugeShapes.pieces(shield, area, 0.6)
	var down: Array[Dictionary] = ConsoleGaugeShapes.pieces(shield, area, 0.0)
	for index: int in up.size():
		if (down[index]["size"] as Vector2).y >= (up[index]["size"] as Vector2).y * 0.5 \
				or down[index]["color"] != shield.low_color:
			return "a down shield's piece %d is %s in %s, not a thin warning rim" % [index, down[index]["size"], down[index]["color"]]
	var energy: ConsoleGaugeStyle = _look().style_for(ShipGauges.ENERGY)
	var case_normal: Color = ConsoleGaugeShapes.pieces(energy, area, 0.6)[0]["color"]
	var case_low: Color = ConsoleGaugeShapes.pieces(energy, area, 0.1)[0]["color"]
	if case_normal != energy.color or case_low != energy.low_color:
		return "the battery case is %s normal and %s low" % [case_normal, case_low]
	return ""


func test_any_fill_over_empty_lights_a_block_and_fills_count_up() -> String:
	for gauge: String in GAUGES:
		var style: ConsoleGaugeStyle = _look().style_for(gauge)
		var last: int = -1
		for step: int in 101:
			var lit: int = ConsoleGaugeShapes.lit_count(style, step / 100.0)
			if lit < last or (style.state_of(step / 100.0) != ConsoleGaugeStyle.EMPTY and lit == 0):
				return "%s lights %d at %d%%" % [gauge, lit, step]
			last = lit
	return ""


func test_every_piece_and_icon_stays_in_its_area_on_every_cockpit() -> String:
	for cockpit: String in COCKPITS:
		var spec: CockpitSpec = CockpitSpec.load_file("res://xr/cockpits/%s.json" % cockpit)
		var console: ConsoleGauges = ConsoleGauges.new(spec.instruments)
		var problem: String = ""
		for index: int in console.instruments.size():
			var area: Rect2 = ConsoleGauges.shape_area(console.instruments[index]).grow(EDGE_TOLERANCE_M)
			for value: float in [1.0, 0.5, 0.1, 0.0]:
				console.show_gauges(ShipGauges.of(value, value, value), 0.0)
				for piece: Dictionary in console.drawn(index):
					var rect: Rect2 = Rect2(piece["at"], piece["size"])
					for corner: Vector2 in ConsoleGaugeStyle.corners(rect, rad_to_deg(piece["turn"])):
						if problem == "" and not area.has_point(corner):
							problem = "%s cockpit: %s at %s reaches %s, outside %s" % [
								cockpit, console.instruments[index].id, value, corner, area]
		console.free()
		if problem != "":
			return problem
	return ""


func test_no_text_is_added_for_any_state() -> String:
	var spec: CockpitSpec = CockpitSpec.load_file("res://xr/cockpits/open.json")
	var console: ConsoleGauges = ConsoleGauges.new(spec.instruments)
	var before: Array[String] = []
	for child: Node in console.get_children():
		if child is Label3D:
			before.append((child as Label3D).text)
	var problem: String = ""
	for value: float in [1.0, 0.1, 0.0]:
		console.show_gauges(ShipGauges.of(value, value, value), 0.0)
		var after: Array[String] = []
		for child: Node in console.get_children():
			if child is Label3D:
				after.append((child as Label3D).text)
		if after != before or console.get_child_count() != 6:
			problem = "at %s the console holds %s (%d nodes), before %s" % [value, after, console.get_child_count(), before]
	console.free()
	return problem


func test_a_missing_look_file_keeps_three_different_shapes() -> String:
	var look: ConsoleGaugeLook = ConsoleGaugeLook.load_file("res://xr/no_such_look.json")
	if look.error == "":
		return "a missing file was not reported"
	var shapes: Array[String] = []
	for gauge: String in GAUGES:
		if shapes.has(look.style_for(gauge).shape):
			return "the defaults share a shape"
		shapes.append(look.style_for(gauge).shape)
	return ""
