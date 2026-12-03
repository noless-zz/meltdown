extends RefCounted

## The headlight follows the direction of travel on preset 1 (#1778, part 2 of
## #1717; CMB-5, CMF-1, CMF-6, ARC-3): rising straight up tilts the beam up to
## the look's limit, flying forward keeps it on the nose, the tilt never passes
## the limit and eases back when the climb stops, presets 2 to 4 keep it on the
## nose unless the custom file turns it on, and feeding the lamp leaves the
## ship's state as it was.

const RIG_SCENE: String = "res://xr/xr_rig.tscn"
const DT: float = 1.0 / 60.0


static func _fly(lamp: Headlight, travel: Vector3, seconds: float) -> void:
	lamp.travel = travel
	for i: int in int(round(seconds / DT)):
		lamp.ease_tilt(DT)


static func _following() -> Headlight:
	var lamp: Headlight = Headlight.new()
	lamp.follow_travel = true
	return lamp


func test_rising_straight_up_tilts_the_beam_up_to_the_limit() -> String:
	var lamp: Headlight = _following()
	var limit: float = float(lamp.look()["follow_max_deg"])
	_fly(lamp, Vector3(0.0, 8.0, 0.0), 3.0)
	var result: String = ""
	if not is_equal_approx(lamp.tilt_deg, limit):
		result = "rising straight up tilted the beam %.2f degrees, want the limit %.0f" % [lamp.tilt_deg, limit]
	_fly(lamp, Vector3(0.0, -8.0, 0.0), 3.0)
	if result == "" and not is_equal_approx(lamp.tilt_deg, -limit):
		result = "sinking straight down tilted the beam %.2f degrees, want %.0f" % [lamp.tilt_deg, -limit]
	lamp.free()
	return result


func test_flying_forward_keeps_the_beam_on_the_nose() -> String:
	var lamp: Headlight = _following()
	_fly(lamp, Vector3(0.0, 0.0, -20.0), 2.0)
	var result: String = "" if lamp.tilt_deg == 0.0 else "flying forward tilted the beam %.2f degrees" % lamp.tilt_deg
	# Strafing and drifting a little up are not a climb.
	_fly(lamp, Vector3(6.0, Headlight.FOLLOW_MIN_SPEED_M_S * 0.5, -1.0), 2.0)
	if result == "" and lamp.tilt_deg != 0.0:
		result = "a strafe with a slight drift tilted the beam %.2f degrees" % lamp.tilt_deg
	lamp.free()
	return result


func test_the_tilt_never_exceeds_the_limit() -> String:
	var limit: float = 35.0
	var cases: Array[Vector3] = [Vector3(0.0, 30.0, 0.0), Vector3(0.0, -30.0, 0.0), Vector3(0.0, 5.0, 10.0),
		Vector3(3.0, 20.0, -1.0), Vector3(0.0, -20.0, 0.5), Vector3(0.0, 1.0, -1.0), Vector3(0.0, 0.6, -50.0)]
	for travel: Vector3 in cases:
		var tilt: float = Headlight.target_tilt_deg(travel, limit)
		if absf(tilt) > limit:
			return "travel %s asks for %.2f degrees, past %.0f" % [travel, tilt, limit]
	if not is_equal_approx(Headlight.target_tilt_deg(Vector3(0.0, 1.0, -1.0), 60.0), 45.0):
		return "climbing at 45 degrees does not tilt the beam 45"
	var lamp: Headlight = _following()
	var look_limit: float = float(lamp.look()["follow_max_deg"])
	for travel: Vector3 in cases:
		_fly(lamp, travel, 0.5)
	var result: String = ""
	if lamp.tilt_seen.y > look_limit or lamp.tilt_seen.x < -look_limit:
		result = "the eased beam reached %s, past %.0f" % [lamp.tilt_seen, look_limit]
	lamp.free()
	return result


func test_the_beam_eases_back_to_the_nose_at_the_look_rate() -> String:
	var lamp: Headlight = _following()
	var rate: float = float(lamp.look()["follow_rate_deg_per_s"])
	var limit: float = float(lamp.look()["follow_max_deg"])
	_fly(lamp, Vector3(0.0, 8.0, 0.0), 3.0)
	_fly(lamp, Vector3.ZERO, 0.25)
	var result: String = ""
	if not is_equal_approx(lamp.tilt_deg, limit - rate * 0.25):
		result = "a quarter second after stopping the tilt is %.2f, want %.2f" % [lamp.tilt_deg, limit - rate * 0.25]
	_fly(lamp, Vector3.ZERO, limit / rate + 0.1)
	if result == "" and lamp.tilt_deg != 0.0:
		result = "the beam did not settle on the nose: %.2f" % lamp.tilt_deg
	lamp.free()
	return result


func test_only_preset_1_follows_unless_the_custom_file_asks() -> String:
	for number: int in [1, 2, 3, 4]:
		var preset: ComfortPreset = ComfortPresetFiles.load_number(number)
		if preset == null:
			return "preset %d did not load" % number
		if HeadlightFollow.allowed(preset) != (number == 1):
			return "preset %d follow is %s" % [number, HeadlightFollow.allowed(preset)]
	var custom: ComfortCustom = ComfortCustom.parse(JSON.stringify({"base": 3, "headlight_follow": true}))
	if custom.error != "":
		return "the custom file was rejected: %s" % custom.error
	if not HeadlightFollow.allowed(custom.preset):
		return "the custom file could not turn following on over preset 3"
	return ""


func test_feeding_follows_the_preset_and_leaves_the_ship_alone() -> String:
	var rig: Node3D = (load(RIG_SCENE) as PackedScene).instantiate() as Node3D
	rig.call("build")
	var lamp: Headlight = rig.call("headlight")
	var ship: ShipState = ShipState.new()
	# Nose pitched 30 degrees up, climbing straight up in the world.
	ship.orientation = Basis(Vector3.RIGHT, deg_to_rad(30.0))
	ship.velocity = Vector3(0.0, 10.0, 0.0)
	var before: int = ship.state_hash()
	var off: ComfortPreset = ComfortPresetFiles.load_number(3)
	var on: ComfortPreset = ComfortPresetFiles.load_number(1)
	var result: String = ""
	for i: int in 120:
		HeadlightFollow.feed(rig, off, ship)
		rig.call("place_headlight", DT)
	if lamp.follow_travel or lamp.tilt_deg != 0.0:
		result = "preset 3 tilted the beam %.2f degrees" % lamp.tilt_deg
	for i: int in 120:
		HeadlightFollow.feed(rig, on, ship)
		rig.call("place_headlight", DT)
	# In the ship's axes the climb is 60 degrees above the nose, the look's limit.
	if result == "" and not is_equal_approx(lamp.tilt_deg, 60.0):
		result = "preset 1 tilted the beam %.2f degrees, want 60" % lamp.tilt_deg
	var beam: Vector3 = lamp.transform.basis * Vector3.FORWARD
	var frame: Transform3D = rig.call("ship_frame")
	if result == "" and not is_equal_approx(rad_to_deg(beam.angle_to(frame.basis * Vector3.FORWARD)), 60.0):
		result = "the placed beam is not 60 degrees off the nose"
	if result == "" and (beam.y <= 0.0):
		result = "the beam tilted down for a climb"
	if result == "" and (ship.velocity != Vector3(0.0, 10.0, 0.0) or ship.state_hash() != before):
		result = "feeding the lamp changed the ship"
	rig.free()
	return result
