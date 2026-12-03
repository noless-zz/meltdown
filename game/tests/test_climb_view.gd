extends RefCounted

## The climb view (#1777, part 1 of #1717; CMF-1, CMF-3, CMF-6, ARC-3): it
## opens only while the up or down control is held and only where the preset
## offers it, looks straight along the ship's up or down, and never moves,
## turns or reaches anything but its own picture.

const PRESET_DIR: String = "res://xr/presets"
const COCKPIT_DIR: String = "res://xr/cockpits/"
const Look = ClimbView.Look


static func _preset(preset_name: String) -> ComfortPreset:
	return ResourceLoader.load("%s/comfort_%s.tres" % [PRESET_DIR, preset_name], "",
		ResourceLoader.CACHE_MODE_IGNORE) as ComfortPreset


static func _flown(lift_q: int) -> Replay:
	var replay: Replay = Replay.new()
	var input: ShipInput = ShipInput.new()
	input.thrust_q = Vector3i(0, lift_q, -300)
	var inputs: Array[ShipInput] = [input]
	replay.add_tick(inputs)
	return replay


func test_only_preset_1_offers_it_by_default() -> String:
	var wanted: Dictionary[String, bool] = {"anchored": true, "guided": false, "pilot": false, "unrestricted": false}
	for preset_name: String in wanted:
		var preset: ComfortPreset = _preset(preset_name)
		if preset == null:
			return "%s did not load" % preset_name
		if ClimbView.allowed(preset) != wanted[preset_name]:
			return "%s: climb view offered %s" % [preset_name, ClimbView.allowed(preset)]
	return ""


func test_it_opens_only_while_up_or_down_is_held() -> String:
	var preset: ComfortPreset = _preset("anchored")
	var cases: Array[Array] = [
		[0.0, false, Look.CLOSED], [1.0, false, Look.UP], [-1.0, false, Look.DOWN],
		[0.3, false, Look.CLOSED], [-0.3, false, Look.CLOSED], [ClimbView.OPEN_LIFT, false, Look.UP],
		[1.0, true, Look.CLOSED], [-1.0, true, Look.CLOSED],
	]
	for case: Array in cases:
		var got: Look = ClimbView.look_for(preset, case[0], case[1])
		if got != case[2]:
			return "lift %s held %s looked %s, wanted %s" % [case[0], case[1], got, case[2]]
	return ""


func test_it_stays_closed_where_the_preset_does_not_offer_it() -> String:
	for preset_name: String in ["guided", "pilot", "unrestricted"]:
		for lift: float in [1.0, -1.0]:
			if ClimbView.look_for(_preset(preset_name), lift, false) != Look.CLOSED:
				return "%s opened for lift %s" % [preset_name, lift]
	if ClimbView.look_for(null, 1.0, false) != Look.CLOSED:
		return "no preset opened it"
	return ""


func test_the_custom_mode_can_switch_it_on_for_presets_2_to_4() -> String:
	for base: int in [2, 3, 4]:
		var custom: ComfortCustom = ComfortCustom.parse("{\"base\": %d, \"climb_view\": true}" % base)
		if custom.error != "" or custom.preset == null:
			return "base %d: %s" % [base, custom.error]
		if ClimbView.look_for(custom.preset, 1.0, false) != Look.UP:
			return "base %d with the climb view on did not open" % base
		var plain: ComfortCustom = ComfortCustom.parse("{\"base\": %d}" % base)
		if ClimbView.allowed(plain.preset):
			return "base %d offered it without the field" % base
	var off: ComfortCustom = ComfortCustom.parse("{\"base\": 1, \"climb_view\": false}")
	if off.error != "" or ClimbView.allowed(off.preset):
		return "preset 1's custom file could not switch it off: %s" % off.error
	return ""


func test_the_flown_lift_is_read_from_the_latest_tick() -> String:
	if ClimbView.flown_lift(Replay.new()) != 0.0 or ClimbView.flown_lift(null) != 0.0:
		return "no tick gave a lift"
	var replay: Replay = _flown(1000)
	if not is_equal_approx(ClimbView.flown_lift(replay), 1.0):
		return "full lift read as %s" % ClimbView.flown_lift(replay)
	var down: ShipInput = ShipInput.new()
	down.thrust_q = Vector3i(0, -1000, 0)
	var inputs: Array[ShipInput] = [down]
	replay.add_tick(inputs)
	if not is_equal_approx(ClimbView.flown_lift(replay), -1.0):
		return "the latest tick's lift read as %s" % ClimbView.flown_lift(replay)
	return ""


func test_the_camera_looks_along_the_ship_with_the_nose_at_the_top() -> String:
	var ship: Transform3D = Transform3D(Basis(Vector3.RIGHT, deg_to_rad(30.0)) * Basis(Vector3.UP, deg_to_rad(45.0)),
		Vector3(3.0, -34.0, 2.0))
	var axes: Basis = ship.basis
	for look: Look in [Look.UP, Look.DOWN]:
		var seen: Transform3D = ClimbView.camera_transform(ship, look)
		var along: Vector3 = axes.y if look == Look.UP else -axes.y
		if not (-seen.basis.z).is_equal_approx(along):
			return "%s looks along %s, wanted %s" % [look, -seen.basis.z, along]
		if seen.basis.y.dot(-axes.z) < 0.99:
			return "%s: the top of the picture is %s, not the nose %s" % [look, seen.basis.y, -axes.z]
		if not seen.origin.is_equal_approx(ship.origin + along * ClimbView.CAMERA_OFFSET_M):
			return "%s camera at %s" % [look, seen.origin]
	return ""


func test_the_camera_starts_past_every_cockpit_shell() -> String:
	for file: String in DirAccess.get_files_at(COCKPIT_DIR):
		var spec: CockpitSpec = CockpitSpec.load_file(COCKPIT_DIR + file)
		if spec.error != "":
			return "%s: %s" % [file, spec.error]
		var shell: float = spec.frame_distance_m + spec.part_depth_m
		if ClimbView.CAMERA_OFFSET_M - ClimbViewPanel.NEAR_M <= shell:
			return "%s: the camera's near plane sits inside the shell at %s m" % [file, shell]
	return ""


func test_every_shipped_cockpit_places_it_inside_its_window() -> String:
	for file: String in DirAccess.get_files_at(COCKPIT_DIR):
		var mount: ClimbViewMount = ClimbViewMount.for_file(COCKPIT_DIR + file)
		if mount.error != "":
			return mount.error
		var spec: CockpitSpec = CockpitSpec.load_file(COCKPIT_DIR + file)
		var half_deg: float = rad_to_deg(atan(mount.size_m * 0.5 / mount.distance_m))
		if absf(mount.pitch_deg) + half_deg > spec.window_half_angle_v_deg \
				or absf(mount.yaw_deg) + half_deg > spec.window_half_angle_h_deg:
			return "%s: the picture reaches past the window" % file
		if mount.distance_m >= spec.frame_distance_m:
			return "%s: the picture is behind the shell" % file
	return ""


func test_a_bad_mount_is_refused_by_name_and_the_fallback_used() -> String:
	var cases: Dictionary[String, Variant] = {
		"unknown key": {"yaw_deg": 0, "pitch_deg": 0, "distance_m": 0.4, "size_m": 0.1, "pixels": 256, "x": 1},
		"climb_view.size_m is missing": {"yaw_deg": 0, "pitch_deg": 0, "distance_m": 0.4, "pixels": 256},
		"climb_view.pixels is 4096": {"yaw_deg": 0, "pitch_deg": 0, "distance_m": 0.4, "size_m": 0.1, "pixels": 4096},
		"whole number": {"yaw_deg": 0, "pitch_deg": 0, "distance_m": 0.4, "size_m": 0.1, "pixels": 100.5},
		"must be a number": {"yaw_deg": true, "pitch_deg": 0, "distance_m": 0.4, "size_m": 0.1, "pixels": 256},
		"must be an object": [1],
	}
	for wanted: String in cases:
		var parsed: Variant = ClimbViewMount.parse(cases[wanted])
		if not parsed is String or not (parsed as String).contains(wanted):
			return "expected '%s', got %s" % [wanted, parsed]
	var missing: ClimbViewMount = ClimbViewMount.for_file("res://no_such_cockpit.json")
	if missing.error == "" or missing.size_m != ClimbViewMount.FALLBACK["size_m"]:
		return "an unreadable file gave no fallback"
	return ""


func test_the_panel_opens_and_closes_without_turning_the_view() -> String:
	var rig: Node3D = Node3D.new()
	var head: Camera3D = Camera3D.new()
	head.transform = Transform3D(Basis(Vector3.UP, 0.3), Vector3(0.0, 1.6, 0.0))
	rig.add_child(head)
	var frame: CockpitFrame = CockpitFrame.new(CockpitSpec.load_file(COCKPIT_DIR + "anchored.json"))
	frame.transform = Transform3D(Basis(Vector3.RIGHT, -0.2), Vector3(0.0, 1.6, 0.0))
	rig.add_child(frame)
	var preset: ComfortPreset = _preset("anchored")
	var head_before: Transform3D = head.transform
	var frame_before: Transform3D = frame.transform
	var problem: String = ""
	if ClimbViewPanel.update_on(frame, preset, 0.0, false) != null:
		problem = "a panel was built before it was wanted"
	var panel: ClimbViewPanel = ClimbViewPanel.update_on(frame, preset, 1.0, false)
	if problem == "" and (panel == null or not panel.visible or not panel.is_drawing() or panel.look != Look.UP):
		problem = "lift up did not open the panel looking up"
	if problem == "" and panel.caption.text != "UP":
		problem = "the caption says %s" % panel.caption.text
	if problem == "" and not (-panel.camera.transform.basis.z).is_equal_approx(frame.transform.basis.y):
		problem = "the picture looks along %s" % (-panel.camera.transform.basis.z)
	ClimbViewPanel.update_on(frame, preset, -1.0, false)
	if problem == "" and panel.look != Look.DOWN:
		problem = "lift down looked %s" % panel.look
	ClimbViewPanel.update_on(frame, preset, -1.0, true)
	if problem == "" and (panel.visible or panel.is_drawing()):
		problem = "a held ship left the panel open"
	ClimbViewPanel.update_on(frame, preset, 0.0, false)
	if problem == "" and (panel.visible or panel.is_drawing() or panel.caption.text != ""):
		problem = "releasing the control left the panel open"
	if problem == "" and (head.transform != head_before or frame.transform != frame_before):
		problem = "the panel moved the pilot's camera or the frame"
	if problem == "" and frame.get_children().filter(func(n: Node) -> bool: return n is ClimbViewPanel).size() != 1:
		problem = "the panel was built more than once"
	rig.free()
	return problem


func test_a_preset_change_rebuilds_the_panel_from_the_new_cockpit() -> String:
	var frame: CockpitFrame = CockpitFrame.new(CockpitSpec.load_file(COCKPIT_DIR + "anchored.json"))
	var preset: ComfortPreset = _preset("anchored")
	ClimbViewPanel.update_on(frame, preset, 1.0, false)
	frame.set_spec(CockpitSpec.load_file(COCKPIT_DIR + "guided.json"))
	var problem: String = ""
	if frame.get_node_or_null(ClimbViewPanel.NODE_NAME) != null:
		problem = "the old cockpit's panel outlived the preset change"
	elif ClimbViewPanel.update_on(frame, _preset("guided"), 1.0, false) != null:
		problem = "preset 2 built a panel"
	frame.free()
	return problem


## The view is presentation only: the comfort filter hands the ship the same
## input whether or not the preset offers it (ARC-3, CMF-6), and offering it
## gives preset 1 no smooth rotation (CMF-3).
func test_offering_it_changes_no_input_and_no_rotation() -> String:
	var with_view: ComfortPreset = _preset("anchored")
	var without: ComfortPreset = with_view.duplicate() as ComfortPreset
	without.climb_view = false
	if with_view.has_smooth_rotation():
		return "preset 1 rotates smoothly"
	var raw: ShipInput = ShipInput.from_floats(Vector3(0.2, 1.0, -0.5), Vector3(0.1, 0.0, 0.0))
	var a: ShipInput = ComfortInputFilter.new(with_view).filter(raw, Basis.IDENTITY)
	var b: ShipInput = ComfortInputFilter.new(without).filter(raw, Basis.IDENTITY)
	if a.thrust_q != b.thrust_q or a.turn_q != b.turn_q or a.aim_q != b.aim_q:
		return "the filter flew %s/%s with the view and %s/%s without" % [a.thrust_q, a.turn_q, b.thrust_q, b.turn_q]
	return ""
