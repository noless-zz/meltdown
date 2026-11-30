extends RefCounted

## Preset 4's bit of cockpit (#1546, GFX-2, CMF-2, CMF-8, ARC-3, ARC-4): the
## minimal glass canopy gains a low dash edge under the console and thin
## canopy struts, as dash pieces in its data file. They may sit in the window
## only because the file gives them a view budget (`CockpitViewBlock`), and
## these tests hold them to it: no more than `max_view_blocked` of the forward
## 60 degree cone, nothing within 20 degrees of straight ahead, lit above the
## frame's floor, the console sitting on the edge, and no more draw calls
## than preset 3's cockpit.

const FrameTests := preload("res://tests/test_cockpit_frame.gd")
const COCKPIT_DIR: String = "res://xr/cockpits"
## The budget the issue starts preset 4 at.
const START_BUDGET: float = 0.05
## How far the console's lowest edge may sit from the top of the dash edge,
## degrees: close enough that the bezels rest on it rather than float.
const REST_TOLERANCE_DEG: float = 0.5


## (low, high) corners in degrees, yaw and pitch, of the box `placed`.
static func _angle_bounds(placed: Transform3D) -> Rect2:
	var low: Vector2 = Vector2(INF, INF)
	var high: Vector2 = -low
	for corner: Vector3 in CockpitGeometry.corners(placed, true):
		var angles: Vector2 = CockpitGeometry.yaw_pitch(corner)
		low = low.min(angles)
		high = high.max(angles)
	return Rect2(low, high - low)


## The pieces of `spec`'s dash that reach into its window.
static func _in_window(spec: CockpitSpec) -> Array[CockpitDashPiece]:
	var result: Array[CockpitDashPiece] = []
	for piece: CockpitDashPiece in spec.dash:
		var seen: Rect2 = _angle_bounds(piece.placed())
		if seen.end.y > -spec.window_half_angle_v_deg and seen.position.y < spec.window_half_angle_v_deg \
				and seen.end.x > -spec.window_half_angle_h_deg and seen.position.x < spec.window_half_angle_h_deg:
			result.append(piece)
	return result


static func _piece(yaw: float, pitch: float, size: Vector3) -> CockpitDashPiece:
	var piece: CockpitDashPiece = CockpitDashPiece.new()
	piece.yaw_deg = yaw
	piece.pitch_deg = pitch
	piece.distance_m = 0.4
	piece.size_m = size
	return piece


func test_only_preset_4_has_a_view_budget() -> String:
	for number: int in range(1, 4):
		var spec: CockpitSpec = FrameTests.spec_for(number)
		if spec.max_view_blocked != 0.0 or not _in_window(spec).is_empty():
			return "preset %d lets its dash into the window" % number
	var glass: CockpitSpec = FrameTests.spec_for(4)
	if glass.error != "":
		return glass.error
	if glass.max_view_blocked <= 0.0 or glass.max_view_blocked > START_BUDGET:
		return "preset 4 budget is %s, want above 0 and at most %s" % [glass.max_view_blocked, START_BUDGET]
	if _in_window(glass).is_empty():
		return "preset 4 shows no cockpit in its window"
	return ""


func test_every_budgeted_file_stays_inside_its_budget() -> String:
	var measured: int = 0
	for file: String in DirAccess.get_files_at(COCKPIT_DIR):
		if not file.ends_with(".json"):
			continue
		var spec: CockpitSpec = CockpitSpec.load_file(COCKPIT_DIR.path_join(file))
		if spec.error != "":
			return spec.error
		if spec.max_view_blocked == 0.0:
			continue
		measured += 1
		var seen: Vector2 = CockpitViewBlock.measure(spec.dash)
		if seen.x > spec.max_view_blocked:
			return "%s: the dash covers %.2f %% of the forward cone, budget %.2f %%" % [
				file, seen.x * 100.0, spec.max_view_blocked * 100.0]
		if seen.y < CockpitViewBlock.CLEAR_AHEAD_DEG:
			return "%s: a dash piece is seen %.2f degrees from straight ahead" % [file, seen.y]
	return "" if measured > 0 else "no cockpit file has a view budget to measure"


func test_the_measure_sees_what_lies_ahead() -> String:
	var ahead: Vector2 = CockpitViewBlock.measure([_piece(0.0, 0.0, Vector3(0.1, 0.1, 0.02))])
	# A 0.1 m square 0.4 m away spans about 0.0606 sr of the cone's 0.8418 sr.
	var cone: float = TAU * (1.0 - cos(deg_to_rad(CockpitViewBlock.CONE_HALF_DEG)))
	var expected: float = 4.0 * asin(sin(atan(0.125)) * sin(atan(0.125))) / cone
	if absf(ahead.x - expected) > expected * 0.05 or ahead.y > 1.0:
		return "a square ahead measured %s, want share %.4f seen from 0 degrees" % [ahead, expected]
	var aside: Vector2 = CockpitViewBlock.measure([_piece(60.0, 0.0, Vector3(0.1, 0.1, 0.02))])
	if aside.x != 0.0 or aside.y != CockpitViewBlock.NOTHING_SEEN_DEG:
		return "a square 60 degrees aside measured %s" % aside
	var edge: Vector2 = CockpitViewBlock.measure([_piece(25.0, 0.0, Vector3(0.01, 0.01, 0.01))])
	if edge.x <= 0.0 or edge.y < 23.0 or edge.y > 25.0:
		return "a small box at yaw 25 measured %s" % edge
	return ""


func test_the_console_rests_on_preset_4s_dash_edge() -> String:
	var spec: CockpitSpec = FrameTests.spec_for(4)
	var console: Rect2 = Rect2()
	var first: bool = true
	var items: Array = []
	items.append_array(spec.instruments)
	items.append_array(spec.readouts)
	for item: Variant in items:
		var distance: float = item.get("distance_m")
		var size: Vector2 = item.get("size_m")
		var half: Vector2 = Vector2(rad_to_deg(atan(size.x * 0.5 / distance)), rad_to_deg(atan(size.y * 0.5 / distance)))
		var centre: Vector2 = Vector2(item.get("yaw_deg"), item.get("pitch_deg"))
		var rect: Rect2 = Rect2(centre - half, half * 2.0)
		console = rect if first else console.merge(rect)
		first = false
	if first:
		return "preset 4 has no console"
	var bottom: float = console.position.y
	var spans: Array[Vector2] = []
	for piece: CockpitDashPiece in _in_window(spec):
		var seen: Rect2 = _angle_bounds(piece.placed())
		if absf(seen.end.y - bottom) <= REST_TOLERANCE_DEG and seen.end.y < console.end.y:
			spans.append(Vector2(seen.position.x, seen.end.x))
	if spans.is_empty():
		return "no dash piece tops out within %.1f degrees of the console's bottom at %.1f" % [REST_TOLERANCE_DEG, bottom]
	spans.sort_custom(func(a: Vector2, b: Vector2) -> bool: return a.x < b.x)
	var reach: float = spans[0].x
	if reach > console.position.x:
		return "the dash edge starts at yaw %.1f, the console at %.1f" % [reach, console.position.x]
	for span: Vector2 in spans:
		if span.x > reach:
			return "the dash edge has a gap at yaw %.1f..%.1f" % [reach, span.x]
		reach = maxf(reach, span.y)
	if reach < console.end.x:
		return "the dash edge ends at yaw %.1f, the console at %.1f" % [reach, console.end.x]
	return ""


func test_preset_4s_parts_are_lit_above_the_floor() -> String:
	var spec: CockpitSpec = FrameTests.spec_for(4)
	for piece: CockpitDashPiece in _in_window(spec):
		var problem: String = spec.look.floor_error(spec.structure_color * piece.tone, "a piece of tone %s" % piece.tone)
		if problem != "":
			return problem
	return ""


func test_preset_4_draws_no_more_parts_than_preset_3() -> String:
	var counts: Array[int] = []
	for number: int in [3, 4]:
		var frame: CockpitFrame = CockpitFrame.new(FrameTests.spec_for(number))
		counts.append(frame.find_children("*", "MultiMeshInstance3D", false, false).size())
		frame.free()
	if counts[1] > counts[0]:
		return "preset 4 draws %d frame parts, preset 3 %d" % [counts[1], counts[0]]
	return ""


func test_a_budget_lets_a_piece_into_the_window_and_is_checked() -> String:
	var data: Dictionary = FrameTests.valid_data()
	data["dash"] = [{"shape": "box", "yaw_deg": -10, "pitch_deg": -25, "distance_m": 0.33, "size_m": [0.03, 0.01, 0.01]}]
	if CockpitSpec.parse_json(JSON.stringify(data)).error.find("reaches into the window") < 0:
		return "a piece in the window was accepted without a budget"
	data[CockpitViewBlock.KEY] = 0.05
	var spec: CockpitSpec = CockpitSpec.parse_json(JSON.stringify(data))
	if spec.error != "" or spec.max_view_blocked != 0.05:
		return "with a budget: %s, budget %s" % [spec.error, spec.max_view_blocked]
	for bad: Variant in [-0.01, 0.21, true, "0.05"]:
		data[CockpitViewBlock.KEY] = bad
		if CockpitSpec.parse_json(JSON.stringify(data)).error.find(CockpitViewBlock.KEY) < 0:
			return "budget %s was not rejected by name" % JSON.stringify(bad)
	return ""
