extends RefCounted

## `HubPointHold` on its own (#1710, CRW-2, PLT-5, ARC-4): the held slot
## stays until another is nearer by the margin or stays nearest for the
## dwell; the picking aim is smoothed, but a wide move is followed at once.
## Every value comes from the shipped station template.

const FRAME: float = 1.0 / 72.0


static func _template() -> Dictionary:
	return HubStationTemplate.load_file()


## A miss function from fixed angles, by slot.
static func _misses(angles: Dictionary) -> Callable:
	return func(id: String) -> float: return float(angles.get(id, INF))


func test_the_shipped_template_sets_every_value() -> String:
	var parsed: Dictionary = HubStationTemplate.parse(FileAccess.get_file_as_string(HubStationTemplate.DEFAULT_FILE))
	if parsed.has("error"):
		return "the shipped template is refused: %s" % parsed["error"]
	for key: String in ["point_smooth_s", "point_margin_deg", "point_dwell_s", "point_wobble_deg", "point_follow_deg"]:
		if float(parsed[key]) != float(HubStationTemplate.fallback()[key]):
			return "%s is %s in the file and %s built in" % [key, parsed[key], HubStationTemplate.fallback()[key]]
	var hold: HubPointHold = HubPointHold.new(parsed)
	if hold.margin_deg <= 0.0 or hold.dwell_s <= 0.0 or hold.smooth_s <= 0.0:
		return "the shipped template holds nothing: margin %s, dwell %s, smoothing %s" % [hold.margin_deg, hold.dwell_s, hold.smooth_s]
	return ""


func test_a_wobble_at_or_past_the_follow_angle_is_refused() -> String:
	var text: String = FileAccess.get_file_as_string(HubStationTemplate.DEFAULT_FILE)
	var data: Dictionary = JSON.parse_string(text)
	data["point_wobble_deg"] = data["point_follow_deg"]
	var parsed: Dictionary = HubStationTemplate.parse(JSON.stringify(data))
	if not str(parsed.get("error", "")).contains("point_wobble_deg"):
		return "a wobble the aim would follow was taken: %s" % parsed
	return ""


func test_a_nearer_slot_within_the_margin_does_not_take_the_selection() -> String:
	var hold: HubPointHold = HubPointHold.new(_template())
	hold.keep("a", _misses({"a": 0.0, "b": 5.0}))
	var near: float = hold.margin_deg * 0.5
	hold.advance(FRAME)
	hold.look(Vector3.FORWARD)
	var kept: String = hold.keep("b", _misses({"a": 2.0, "b": 2.0 - near}))
	if kept != "a" or hold.held != "a":
		return "b nearer by %.2f° (margin %.2f°) took the selection: %s" % [near, hold.margin_deg, kept]
	return ""


func test_a_slot_nearer_by_the_margin_takes_it_at_once() -> String:
	var hold: HubPointHold = HubPointHold.new(_template())
	hold.keep("a", _misses({"a": 0.0, "b": 5.0}))
	var kept: String = hold.keep("b", _misses({"a": 3.0, "b": 3.0 - hold.margin_deg - 0.01}))
	if kept != "b" or hold.held != "b":
		return "b nearer by more than the margin kept %s" % kept
	return ""


func test_the_nearest_for_the_dwell_takes_it() -> String:
	var hold: HubPointHold = HubPointHold.new(_template())
	hold.keep("a", _misses({"a": 0.0, "b": 5.0}))
	var misses: Callable = _misses({"a": 2.0, "b": 1.9})
	var seconds: float = 0.0
	while seconds < hold.dwell_s * 2.0:
		hold.advance(FRAME)
		hold.look(Vector3.FORWARD)
		seconds += FRAME
		if hold.keep("b", misses) == "b":
			break
	if hold.held != "b":
		return "b nearest for %.2f s did not take the selection" % seconds
	if seconds < hold.dwell_s - 0.0001:
		return "b took the selection after %.3f s, before the %.3f s dwell" % [seconds, hold.dwell_s]
	if seconds > hold.dwell_s + FRAME * 2.5:
		return "b took the selection after %.3f s, well past the %.3f s dwell" % [seconds, hold.dwell_s]
	return ""


func test_a_break_in_the_dwell_starts_it_again() -> String:
	var hold: HubPointHold = HubPointHold.new(_template())
	hold.keep("a", _misses({"a": 0.0, "b": 5.0}))
	var frames: int = ceili(hold.dwell_s / FRAME * 0.75)
	for round: int in 3:
		for i: int in frames:
			hold.advance(FRAME)
			hold.look(Vector3.FORWARD)
			hold.keep("b", _misses({"a": 2.0, "b": 1.9}))
		hold.advance(FRAME)
		hold.look(Vector3.FORWARD)
		hold.keep("a", _misses({"a": 1.9, "b": 2.0}))
	if hold.held != "a":
		return "b, nearest for three-quarter dwells with breaks, took the selection"
	return ""


func test_off_every_slot_the_held_one_is_kept_for_later() -> String:
	var hold: HubPointHold = HubPointHold.new(_template())
	hold.keep("a", _misses({"a": 0.0}))
	if hold.keep("", _misses({"a": 4.0})) != "" or hold.held != "a":
		return "off every slot the hold gave something or forgot a"
	if hold.choice("b", _misses({"a": 2.0, "b": 1.9})) != "a":
		return "back near a and b, the hold did not keep a"
	hold.reset()
	if hold.held != "" or hold.choice("b", _misses({"a": 2.0, "b": 1.9})) != "b":
		return "after a reset the hold still kept a"
	return ""


func test_the_held_slot_no_longer_drawn_gives_way() -> String:
	var hold: HubPointHold = HubPointHold.new(_template())
	hold.keep("a", _misses({"a": 0.0}))
	if hold.keep("b", _misses({"b": 1.0})) != "b":
		return "a slot no longer drawn kept the selection"
	return ""


func test_small_moves_are_smoothed_and_wide_ones_followed() -> String:
	var hold: HubPointHold = HubPointHold.new(_template())
	var ahead: Vector3 = Vector3.FORWARD
	if hold.look(ahead) != ahead:
		return "the first look was not taken as it is"
	var small: Vector3 = ahead.rotated(Vector3.UP, deg_to_rad(hold.follow_deg * 0.5))
	hold.advance(FRAME)
	var turned: float = rad_to_deg(hold.look(small).angle_to(ahead))
	var expected: float = hold.follow_deg * 0.5 * (1.0 - exp(-FRAME / hold.smooth_s))
	if absf(turned - expected) > 0.05:
		return "a small move turned the picking aim %.3f°, smoothing gives %.3f°" % [turned, expected]
	var wide: Vector3 = ahead.rotated(Vector3.UP, deg_to_rad(hold.follow_deg * 2.0))
	hold.advance(FRAME)
	if rad_to_deg(hold.look(wide).angle_to(wide)) > 0.001:
		return "a move wider than %.1f° was smoothed" % hold.follow_deg
	if rad_to_deg(hold.look(small).angle_to(small)) > 0.001:
		return "a look with no time since the last was smoothed"
	return ""
