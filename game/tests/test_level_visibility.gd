extends RefCounted

## Room-and-portal visibility (#1364, GFX-3, PRF-2): the camera's own box is
## always drawn, a box seen down a straight line of openings is drawn, a box
## behind a solid wall or out of the window the openings leave is hidden. The
## settings are data with a named-field fallback, and the level view shows
## only the boxes found. That nothing hidden on a generated level can be seen
## is checked in `test_level_visibility_sweep.gd`.


## Room A, a corridor B along +x, room C at its end, and D opening off C's far
## side wall well away from the corridor's line. E lies beside A with a solid
## wall between (no shared volume).
func _rooms() -> BoxUnion:
	var boxes: Array[BoxBounds] = [
		BoxBounds.new(Vector3(0, 0, 0), Vector3(10, 4, 4)),
		BoxBounds.new(Vector3(9, 1, 1), Vector3(21, 3, 3)),
		BoxBounds.new(Vector3(20, 0, -10), Vector3(30, 4, 14)),
		BoxBounds.new(Vector3(25, 1, 13), Vector3(27, 3, 25)),
		BoxBounds.new(Vector3(0, 0, 5), Vector3(10, 4, 9)),
	]
	return BoxUnion.new(boxes)


static func _looking(direction: Vector3) -> Basis:
	var up: Vector3 = Vector3.UP if absf(direction.normalized().y) < 0.9 else Vector3.BACK
	return Basis.looking_at(direction, up)


func _names(flags: Array[bool]) -> String:
	var names: String = ""
	for index: int in flags.size():
		if flags[index]:
			names += "ABCDE"[index] if flags.size() == 5 else "%d " % index
	return names


func test_the_shipped_settings_read_and_cull() -> String:
	var settings: Dictionary = LevelVisibilitySettings.load_file()
	if settings.has("error"):
		return "shipped visibility settings rejected: %s" % settings["error"]
	if not bool(settings["enabled"]):
		return "culling is off in the shipped settings"
	# Wider than a Quest 3 eye pair (about 104 by 96 degrees) with room to turn.
	if rad_to_deg(2.0 * atan(float(settings["tan_half_width"]))) < 110.0 \
			or rad_to_deg(2.0 * atan(float(settings["tan_half_height"]))) < 100.0:
		return "the view window %s by %s is narrower than the headset's" \
				% [settings["tan_half_width"], settings["tan_half_height"]]
	if float(settings["margin_m"]) < 0.035:
		return "a margin of %s m does not cover each eye's offset from the head" % settings["margin_m"]
	return ""


func test_a_bad_settings_file_names_the_field() -> String:
	var cases: Dictionary = {
		"{\"enabled\": true}": "missing key",
		"[1]": "top level",
		"{\"enabled\": 1, \"tan_half_width\": 1, \"tan_half_height\": 1, \"near_m\": 0.01, \"margin_m\": 0, \"max_steps\": 9}": "\"enabled\"",
		"{\"enabled\": true, \"tan_half_width\": 99, \"tan_half_height\": 1, \"near_m\": 0.01, \"margin_m\": 0, \"max_steps\": 9}": "\"tan_half_width\"",
		"{\"enabled\": true, \"tan_half_width\": 1, \"tan_half_height\": 1, \"near_m\": 0.01, \"margin_m\": 0, \"max_steps\": 9, \"x\": 1}": "unknown key",
	}
	for text: String in cases:
		var parsed: Dictionary = LevelVisibilitySettings.parse(text)
		if not parsed.has("error") or not str(parsed["error"]).contains(cases[text]):
			return "%s gave %s, expected an error naming %s" % [text, parsed, cases[text]]
	var missing: Dictionary = LevelVisibilitySettings.load_file("res://no_such_visibility.json")
	if not missing.has("error") or not str(missing["error"]).contains("no_such_visibility.json"):
		return "a missing file gave %s" % missing
	return ""


func test_the_openings_are_the_shared_volumes() -> String:
	var visibility: LevelVisibility = LevelVisibility.new(_rooms())
	# A-B, B-C, C-D; E only touches nothing.
	if visibility.opening_count() != 3:
		return "%d openings, expected 3" % visibility.opening_count()
	return ""


func test_a_straight_line_of_openings_is_seen() -> String:
	var flags: Array[bool] = LevelVisibility.new(_rooms()).visible(Vector3(2, 2, 2), _looking(Vector3.RIGHT))
	if not (flags[0] and flags[1] and flags[2]):
		return "looking down the corridor drew %s, expected A, B and C" % _names(flags)
	return ""


func test_a_box_out_of_the_window_the_openings_leave_is_hidden() -> String:
	var flags: Array[bool] = LevelVisibility.new(_rooms()).visible(Vector3(2, 2, 2), _looking(Vector3.RIGHT))
	if flags[3]:
		return "D, off C's side wall far from the corridor's line, is drawn: %s" % _names(flags)
	var inside_c: Array[bool] = LevelVisibility.new(_rooms()).visible(Vector3(26, 2, 0), _looking(Vector3.BACK))
	if not inside_c[3]:
		return "D is hidden from inside C looking at its opening: %s" % _names(inside_c)
	return ""


func test_a_box_behind_a_solid_wall_or_behind_the_eye_is_hidden() -> String:
	var visibility: LevelVisibility = LevelVisibility.new(_rooms())
	var toward_e: Array[bool] = visibility.visible(Vector3(5, 2, 2), _looking(Vector3.BACK))
	if toward_e[4] or toward_e[1]:
		return "looking at the solid wall towards E drew %s" % _names(toward_e)
	var away: Array[bool] = visibility.visible(Vector3(5, 2, 2), _looking(Vector3.LEFT))
	if away != [true, false, false, false, false]:
		return "looking away from the corridor drew %s, expected only A" % _names(away)
	return ""


func test_the_own_box_is_drawn_and_switching_off_or_leaving_draws_all() -> String:
	var visibility: LevelVisibility = LevelVisibility.new(_rooms())
	for direction: Vector3 in [Vector3.UP, Vector3.DOWN, Vector3.LEFT, Vector3.FORWARD]:
		if not visibility.visible(Vector3(15, 2, 2), _looking(direction))[1]:
			return "the corridor is hidden from inside it looking %s" % direction
	var off: Dictionary = LevelVisibility.DEFAULTS.duplicate()
	off["enabled"] = false
	if visibility.visible(Vector3(5, 2, 2), _looking(Vector3.LEFT), off).has(false):
		return "culling switched off still hides a box"
	if visibility.visible(Vector3(50, 50, 50), _looking(Vector3.LEFT)).has(false):
		return "an eye outside every box hides a box"
	var capped: Dictionary = LevelVisibility.DEFAULTS.duplicate()
	capped["max_steps"] = 1
	if visibility.visible(Vector3(2, 2, 2), _looking(Vector3.RIGHT), capped).has(false):
		return "a search past its step cap hides a box"
	return ""


func test_the_level_view_shows_only_the_visible_boxes() -> String:
	var view: LevelView = LevelView.new()
	view.build(_rooms())
	var result: String = ""
	if view.box_count() != 5 or view.box_node(2) == null or view.walls_of(2) == null:
		result = "the view built %d box nodes" % view.box_count()
	view.cull(Vector3(5, 2, 2), _looking(Vector3.LEFT))
	for index: int in view.box_count() if result == "" else 0:
		if view.box_node(index).visible != (index == 0):
			result = "box %d shown %s looking away from the corridor" % [index, view.box_node(index).visible]
	# The tunnel rings are one mesh for the whole level (#2368).
	var rings: int = 0 if view.tunnel_rings.rings.is_empty() else 1
	if result == "" and (view.drawn_boxes != 1 or view.drawn_surfaces != view.surfaces_of(0) + rings):
		result = "counted %d boxes and %d surfaces drawn" % [view.drawn_boxes, view.drawn_surfaces]
	view.set_culling(false)
	for index: int in view.box_count() if result == "" else 0:
		if not view.box_node(index).visible:
			result = "box %d stays hidden with culling switched off" % index
	view.free()
	return result


func test_frames_are_drawn_with_the_box_they_sink_into() -> String:
	var union: BoxUnion = _rooms()
	var frames: Array[Dictionary] = LevelFrames.quads(union, 0.6, 0.3)
	if frames.is_empty():
		return "no frames to place"
	for quad: Dictionary in frames:
		var owner: int = LevelViewBoxes.frame_box(union, quad)
		var centre: Vector3 = ((quad["min"] as Vector3) + (quad["max"] as Vector3)) * 0.5
		var box: BoxBounds = union.boxes[owner]
		var grown: AABB = AABB(box.min_corner, box.max_corner - box.min_corner).grow(1e-3)
		if not grown.has_point(centre):
			return "a frame of box %d centred at %s is drawn with box %d, which does not hold it" \
					% [quad["box"], centre, owner]
	return ""
