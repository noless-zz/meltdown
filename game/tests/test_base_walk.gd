extends RefCounted

## Free movement at the home base (#1774, part 7 of #1757; CMF-8, CMF-1,
## CMF-6, PLT-5, ARC-3, MP-2): the pilot never moves vertically; a long push
## into every wall, from every station's spot, never takes him off the floor or
## into a prop; he passes the tavern doorway; preset 1 refuses free movement;
## the turn is the preset's own (snap by its angle, smooth under its cap); the
## settings are data with faults named.

const FRAME: float = 1.0 / 72.0
const DIRECTIONS: Array[Vector2] = [Vector2(0, 1), Vector2(0, -1), Vector2(1, 0), Vector2(-1, 0),
	Vector2(1, 1), Vector2(-1, 1), Vector2(1, -1), Vector2(-1, -1)]


static func _walk() -> BaseWalk:
	var spec: HubRoomSpec = HubRoomSpec.load_shipped()
	return BaseWalk.new(spec, HubPlaces.load_for(spec), BaseWalkSettings.load_file())


static func _preset(number: int) -> ComfortPreset:
	return ComfortPresetFiles.load_number(number)


## Walks `walk` for `seconds` with the sticks held; true when every frame left
## the body standing on the floor at eye height.
static func _hold(walk: BaseWalk, preset: ComfortPreset, move: Vector2, turn: float, seconds: float) -> bool:
	for frame: int in roundi(seconds / FRAME):
		walk.step(preset, move, turn, FRAME)
		if not walk.floor_.can_stand(walk.position) or not is_zero_approx(walk.eye().origin.y):
			return false
	return true


func test_the_shipped_settings_are_read() -> String:
	var read: BaseWalkSettings = BaseWalkSettings.load_file()
	return read.error


func test_no_step_moves_the_eye_up_or_down_or_tilts_it() -> String:
	var walk: BaseWalk = _walk()
	walk.stand_at(walk.places.eye(0))
	for direction: Vector2 in DIRECTIONS:
		_hold(walk, _preset(3), direction, 0.7, 0.5)
		var eye: Transform3D = walk.eye()
		if not is_zero_approx(eye.origin.y):
			return "the eye is at height %.3f" % eye.origin.y
		if not eye.basis.y.is_equal_approx(Vector3.UP):
			return "the eye is tilted: up is %s" % eye.basis.y
	return ""


func test_a_long_push_into_each_wall_keeps_the_pilot_on_the_floor() -> String:
	var walk: BaseWalk = _walk()
	for place: int in walk.places.places.size():
		for direction: Vector2 in DIRECTIONS:
			walk.stand_at(walk.places.eye(place))
			if not walk.floor_.can_stand(walk.position):
				return "%s's spot is not standable" % walk.places.places[place]["station"]
			if not _hold(walk, _preset(4), direction, 0.0, 5.0):
				return "from %s pushing %s the pilot left the floor at %s" % [
					walk.places.places[place]["station"], direction, walk.position]
			var spec: HubRoomSpec = HubRoomSpec.load_shipped()
			if not HubPlaces.on_floor(walk.position, spec):
				return "from %s pushing %s ended off the floor at %s" % [walk.places.places[place]["station"], direction, walk.position]
	return ""


func test_the_pilot_walks_through_the_doorway_into_the_tavern() -> String:
	var walk: BaseWalk = _walk()
	walk.stand_at(Transform3D(Basis(Vector3.UP, deg_to_rad(90.0)), Vector3(-1.5, 0.0, 0.7)))  # Facing -x.
	_hold(walk, _preset(3), Vector2(0.0, 1.0), 0.0, 2.5)
	if walk.position.x > -3.7:
		return "the pilot stopped at %s, short of the tavern" % walk.position
	return ""


func test_props_and_consoles_stop_the_pilot() -> String:
	var walk: BaseWalk = _walk()
	for id: String in ["tavern_bar", "tavern_table_post_1", "console_crew"]:
		if not walk.floor_.block_ids.has(id):
			return "%s does not stop the pilot" % id
	for id: String in ["mark_shaft_stop", "beam_near", "tavern_doorway", "seat_pan", "cable_floor"]:
		if walk.floor_.block_ids.has(id):
			return "%s stops the pilot" % id
	# Head for the far tavern table at (-5.6, -0.3), facing -x from beside it.
	walk.stand_at(Transform3D(Basis(Vector3.UP, deg_to_rad(90.0)), Vector3(-4.4, 0.0, -0.3)))
	_hold(walk, _preset(3), Vector2(0.0, 1.0), 0.0, 3.0)
	if walk.position.x < -5.6 + 0.45:
		return "the pilot walked into the table, at %s" % walk.position
	return ""


func test_preset_1_refuses_free_movement() -> String:
	if BaseWalk.allowed(1):
		return "preset 1 walks"
	for number: int in [2, 3, 4, ComfortPresetFiles.CUSTOM_NUMBER]:
		if not BaseWalk.allowed(number):
			return "preset %d does not walk" % number
	var comfort: ComfortWiring = ComfortWiring.new(LatestInputSource.new(), ThumbstickMapping.new())
	var walking: HubWalking = HubWalking.new(comfort, ThumbstickMapping.new())
	var hop: HubHop = HubHop.new(HubPlaces.load_for(HubRoomSpec.load_shipped()))
	hop.walk = _walk()
	comfort.set_preset(1)
	if walking.free_for(hop):
		return "the base walks on preset 1"
	walking.step(hop, null, FRAME, false)
	if hop.walking:
		return "the hop follows a walk on preset 1"
	comfort.set_preset(3)
	return "" if walking.free_for(hop) else "the base does not walk on preset 3"


func test_a_smooth_turn_follows_the_presets_cap() -> String:
	var walk: BaseWalk = _walk()
	var settings: BaseWalkSettings = walk.settings
	for number: int in [2, 3]:
		var preset: ComfortPreset = _preset(number)
		var rate: float = preset.yaw_rate_cap_deg_per_s if preset.yaw_rate_cap_deg_per_s > 0.0 else settings.smooth_turn_deg_per_s
		walk.stand_at(Transform3D.IDENTITY)
		_hold(walk, preset, Vector2.ZERO, 1.0, 0.5)
		if not is_equal_approx(snappedf(walk.facing_deg, 0.01), snappedf(-rate * 0.5, 0.01)):
			return "preset %d turned to %.2f, expected %.2f" % [number, walk.facing_deg, -rate * 0.5]
		if not is_equal_approx(walk.turn_rate, deg_to_rad(rate)):
			return "preset %d shows a turn of %.3f rad/s" % [number, walk.turn_rate]
	return ""


func test_a_snap_preset_turns_by_its_angle_once_per_push() -> String:
	var walk: BaseWalk = _walk()
	var preset: ComfortPreset = _preset(2).duplicate()
	preset.yaw_mode = ComfortPreset.YawMode.SNAP
	preset.snap_angle_deg = 45.0
	walk.stand_at(Transform3D.IDENTITY)
	_hold(walk, preset, Vector2.ZERO, 1.0, 1.0)
	if not is_equal_approx(walk.facing_deg, -45.0) or walk.turn_rate != 0.0:
		return "a held push turned to %.1f (shown %.2f rad/s), expected one snap to -45" % [walk.facing_deg, walk.turn_rate]
	_hold(walk, preset, Vector2.ZERO, 0.0, 0.1)
	_hold(walk, preset, Vector2.ZERO, -1.0, 0.1)
	return "" if is_zero_approx(walk.facing_deg) else "a push left turned to %.1f" % walk.facing_deg


func test_walking_is_relative_to_the_way_the_pilot_faces() -> String:
	var walk: BaseWalk = _walk()
	walk.stand_at(Transform3D(Basis(Vector3.UP, deg_to_rad(90.0)), Vector3(0.0, 0.0, 0.7)))  # Facing -x.
	_hold(walk, _preset(3), Vector2(0.0, 1.0), 0.0, 0.5)
	if walk.position.x > -0.6 or absf(walk.position.y - 0.7) > 0.001:
		return "ahead while facing -x went to %s" % walk.position
	return ""


func test_a_faulty_settings_file_is_refused_with_its_field() -> String:
	var good: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(BaseWalkSettings.DEFAULT_FILE))
	var cases: Array[Array] = [
		["walk_speed_m_per_s", 9.0, "\"walk_speed_m_per_s\""],
		["snap_release", 0.7, "\"snap_release\" must be below"],
		["body_band_m", [1.0, 0.5], "\"body_band_m\""],
		["walk_through", "seat", "\"walk_through\""],
		["flying", true, "unknown key \"flying\""],
	]
	for case: Array in cases:
		var data: Dictionary = good.duplicate(true)
		data[case[0]] = case[1]
		var read: BaseWalkSettings = BaseWalkSettings.parse(JSON.stringify(data))
		if not read.error.begins_with(case[2]) and not read.error.contains(case[2]):
			return "%s=%s gave \"%s\"" % [case[0], case[1], read.error]
	var spec: HubRoomSpec = HubRoomSpec.load_shipped()
	if BaseWalk.for_room(spec, HubPlaces.load_for(spec), "res://no_such_walk.json") != null:
		return "a missing file still walks"
	return ""
