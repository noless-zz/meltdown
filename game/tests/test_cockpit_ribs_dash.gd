extends RefCounted

## A balanced, complete cockpit (#2373, CMF-1, CMF-6, ARC-3, ARC-4, GFX-2):
## every preset has canopy ribs at both edges of its window, heaviest on
## preset 1 and lightest on preset 4's minimal glass canopy; every preset has
## dash panels raked toward the eye and one instrument at the centre of the
## dash, a round dial on presets 1 to 3 and a bezel with a lit face built from
## boxes on preset 4, whose canopy has no knob part; and no preset draws more frame parts than before, as
## the ribs, panels and dial are instances of parts the frame already had.

const FrameTests := preload("res://tests/test_cockpit_frame.gd")
## Frame parts each preset drew on `main` before #2373, one draw call each.
const PARTS_BEFORE: Dictionary[int, int] = {1: 7, 2: 7, 3: 5, 4: 3}
## A dash panel is at least this wide, metres: a face, not a switch.
const PANEL_MIN_WIDTH_M: float = 0.06
## How far from the dash's centre line the centre instrument may sit, degrees.
const CENTRE_YAW_DEG: float = 2.0
## Widest a preset 4 rib may be, metres: a strut, not a frame.
const GLASS_RIB_MAX_WIDTH_M: float = 0.015
## Raked panels each preset's dash has at least: preset 4's minimal canopy
## carries one, under its centre instrument.
const MIN_PANELS: Dictionary[int, int] = {1: 2, 2: 2, 3: 2, 4: 1}


## Angular width of the ribs beside the window at the horizon, degrees: the
## pillars where the file has them, else its widest `"rib"` piece; 0 when
## either side has none.
static func _rib_width_deg(spec: CockpitSpec) -> float:
	if spec.pillar_width_deg > 0.0:
		return spec.pillar_width_deg
	var widest: Dictionary[int, float] = {-1: 0.0, 1: 0.0}
	for piece: CockpitDashPiece in spec.dash:
		if piece.shape != "rib":
			continue
		var side: int = int(signf(piece.yaw_deg))
		widest[side] = maxf(widest[side], rad_to_deg(atan(piece.size_m.x / piece.distance_m)))
	return minf(widest[-1], widest[1])


static func _panels(spec: CockpitSpec) -> Array[CockpitDashPiece]:
	var result: Array[CockpitDashPiece] = []
	for piece: CockpitDashPiece in spec.dash:
		if piece.shape == "box" and piece.tilt_deg != 0.0 and piece.size_m.x >= PANEL_MIN_WIDTH_M:
			result.append(piece)
	return result


## The centre instrument's pieces: a dial, or on preset 4, which has no knob
## part to build one in (#2433 review), a lit box face narrower than a panel.
static func _instruments(spec: CockpitSpec) -> Array[CockpitDashPiece]:
	var result: Array[CockpitDashPiece] = []
	for piece: CockpitDashPiece in spec.dash:
		var lit_face: bool = (piece.shape == "box" and piece.tilt_deg != 0.0
			and piece.size_m.x < PANEL_MIN_WIDTH_M and piece.lamp_color != Color.BLACK)
		if piece.shape == "dial" or lit_face:
			result.append(piece)
	return result


## Whether `piece` lies on the face of one of `panels`: same place and rake,
## and no deeper than the panel's face.
static func _seated(piece: CockpitDashPiece, panels: Array[CockpitDashPiece]) -> bool:
	for panel: CockpitDashPiece in panels:
		if (is_equal_approx(panel.tilt_deg, piece.tilt_deg) and is_equal_approx(panel.pitch_deg, piece.pitch_deg)
				and is_equal_approx(panel.yaw_deg, piece.yaw_deg)
				and piece.distance_m + piece.size_m.z <= panel.distance_m + 1e-4):
			return true
	return false


func test_every_preset_has_ribs_at_both_edges_heaviest_on_preset_1() -> String:
	var last: float = INF
	for number: int in range(1, 5):
		var spec: CockpitSpec = FrameTests.spec_for(number)
		if spec.error != "":
			return "preset %d: %s" % [number, spec.error]
		var width: float = _rib_width_deg(spec)
		if width <= 0.0:
			return "preset %d has no rib on one side of its window" % number
		if width >= last:
			return "preset %d ribs are %.2f degrees, not lighter than the preset before's %.2f" % [number, width, last]
		last = width
	return ""


func test_every_preset_has_raked_panels_and_a_centre_instrument() -> String:
	for number: int in range(1, 5):
		var spec: CockpitSpec = FrameTests.spec_for(number)
		var panels: Array[CockpitDashPiece] = _panels(spec)
		if panels.size() < MIN_PANELS[number]:
			return "preset %d has %d raked dash panels, want at least %d" % [number, panels.size(), MIN_PANELS[number]]
		for panel: CockpitDashPiece in panels:
			var face: Vector3 = panel.placed().basis.z.normalized()
			var toward_eye: Vector3 = -panel.placed().origin.normalized()
			# Raked, yet its face still turned toward the pilot.
			if face.dot(toward_eye) > cos(deg_to_rad(1.0)) or face.dot(toward_eye) < cos(deg_to_rad(45.0)):
				return "preset %d panel at yaw %.1f faces %.1f degrees from the eye" % [
					number, panel.yaw_deg, rad_to_deg(face.angle_to(toward_eye))]
		var instruments: Array[CockpitDashPiece] = _instruments(spec)
		if instruments.is_empty():
			return "preset %d has no centre instrument" % number
		for instrument: CockpitDashPiece in instruments:
			if absf(instrument.yaw_deg) > CENTRE_YAW_DEG:
				return "preset %d instrument at yaw %.1f, not at the centre" % [number, instrument.yaw_deg]
			if not _seated(instrument, panels):
				return "preset %d instrument at yaw %.1f does not sit on a panel's face" % [number, instrument.yaw_deg]
	return ""


func test_preset_4_stays_a_minimal_glass_canopy() -> String:
	var spec: CockpitSpec = FrameTests.spec_for(4)
	if spec.ledge_height_deg != 0.0 or spec.pillar_width_deg != 0.0 or spec.rim_height_deg != 0.0:
		return "preset 4 has a ledge, pillars or a rim"
	for piece: CockpitDashPiece in spec.dash:
		if piece.shape == "rib" and piece.size_m.x > GLASS_RIB_MAX_WIDTH_M:
			return "preset 4 rib at yaw %.1f is %.3f m wide" % [piece.yaw_deg, piece.size_m.x]
		if piece.shape == "dial" or piece.shape == "knob":
			return "preset 4 has a %s, a part it never drew" % piece.shape
	return ""


func test_no_preset_draws_more_frame_parts_than_before() -> String:
	for number: int in PARTS_BEFORE:
		var frame: CockpitFrame = CockpitFrame.new(FrameTests.spec_for(number))
		var count: int = frame.find_children("*", "MultiMeshInstance3D", false, false).size()
		frame.free()
		if count > PARTS_BEFORE[number]:
			return "preset %d draws %d frame parts, %d before" % [number, count, PARTS_BEFORE[number]]
	return ""


func test_a_rib_goes_in_the_dash_part_and_a_dial_in_the_knobs() -> String:
	var data: Dictionary = FrameTests.valid_data()
	data["dash"] = [
		{"shape": "rib", "yaw_deg": 45, "pitch_deg": 0, "distance_m": 0.45, "size_m": [0.01, 0.2, 0.01]},
		{"shape": "dial", "yaw_deg": 0, "pitch_deg": -36, "distance_m": 0.33, "size_m": [0.04, 0.04, 0.01], "tilt_deg": 20},
	]
	var spec: CockpitSpec = CockpitSpec.parse_json(JSON.stringify(data))
	if spec.error != "":
		return spec.error
	var frame: CockpitFrame = CockpitFrame.new(spec)
	var boxes: int = frame.instance_count("Dash")
	var dial_part: MultiMeshInstance3D = frame.part("Knobs")
	var message: String = ""
	if boxes != 1 or dial_part == null or dial_part.multimesh.instance_count != 1:
		message = "rib in %d dash instances, dial part %s" % [boxes, dial_part]
	elif not (dial_part.multimesh.mesh is CylinderMesh):
		message = "the dial is not a cylinder"
	frame.free()
	return message


func test_a_tilt_leans_the_top_back_and_keeps_the_face_toward_the_eye() -> String:
	var piece: CockpitDashPiece = CockpitDashPiece.new()
	piece.pitch_deg = -45.0
	piece.distance_m = 0.4
	piece.size_m = Vector3(0.1, 0.05, 0.01)
	piece.tilt_deg = 25.0
	var placed: Transform3D = piece.placed()
	var top: float = (placed * Vector3(0.0, 0.5, 0.5)).length()
	var bottom: float = (placed * Vector3(0.0, -0.5, 0.5)).length()
	if top <= bottom:
		return "the top edge is %.4f m away, the bottom %.4f m: not leaning back" % [top, bottom]
	var turned: float = rad_to_deg(placed.basis.z.normalized().angle_to(-placed.origin.normalized()))
	if absf(turned - 25.0) > 0.5:
		return "the face is turned %.1f degrees from the eye, want 25" % turned
	return ""
