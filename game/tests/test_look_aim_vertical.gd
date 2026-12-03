extends RefCounted

## The look-aim cone's own height (#1768, part 3 of #1717; CMB-6, CMB-8, CMF-6,
## ARC-2): with the nose held at preset 1's 60 degree pitch limit, the guns
## reach straight up or down a shaft, while the cone's width to the sides is
## what it was.

const PULSE_CANNON: String = "res://data/weapons/pulse_cannon.json"
const SHIPPED: String = "res://data/aim/look_aim.json"
## Two seconds: at 180 degrees a second any aim inside the cone is reached.
const SETTLE_TICKS: int = 120
## Preset 1's pitch limit, degrees (`comfort_presets.json`).
const PITCH_LIMIT: float = 60.0
## How close to straight up or down the guns and the bolt must point, degrees.
const TOLERANCE: float = 0.1


static func _pitched_sim(pitch_degrees: float) -> Sim:
	var sim: Sim = Sim.new(7, 1)
	sim.ships[0].primary_slots[0] = WeaponDef.parse_json(FileAccess.get_file_as_string(PULSE_CANNON))
	sim.ships[0].orientation = Basis(Vector3.RIGHT, deg_to_rad(pitch_degrees))
	return sim


## An input aiming at `world` (a world direction) from `ship`'s orientation.
static func _aiming_at(ship: ShipState, world: Vector3, fire: bool = false) -> ShipInput:
	var input: ShipInput = ShipInput.new(Vector3i.ZERO, Vector3i.ZERO, false, false, fire)
	input.aim_q = ShipInput.aim_q_from(ship.orientation.inverse() * world)
	return input


static func _step(sim: Sim, input: ShipInput, ticks: int) -> void:
	for i: int in ticks:
		var inputs: Array[ShipInput] = [input]
		sim.step(inputs)


## Why the guns of a ship pitched `pitch` degrees, aiming at `world`, do not
## settle on it and fire a bolt along it, or "".
static func _reaches(pitch: float, world: Vector3) -> String:
	var sim: Sim = _pitched_sim(pitch)
	var ship: ShipState = sim.ships[0]
	_step(sim, _aiming_at(ship, world), SETTLE_TICKS)
	var nose: Vector3 = ship.orientation * LookAim.NOSE
	var nose_pitch: float = rad_to_deg(asin(clampf(nose.y, -1.0, 1.0)))
	if absf(nose_pitch - pitch) > TOLERANCE:
		return "the nose drifted to %.3f degrees, expected %.1f" % [nose_pitch, pitch]
	var gun: Vector3 = (ship.orientation * ship.gun_direction).normalized()
	var off: float = rad_to_deg(gun.angle_to(world))
	if off > TOLERANCE:
		return "from pitch %.0f the guns settled %.3f degrees from %s" % [pitch, off, world]
	_step(sim, _aiming_at(ship, world, true), 1)
	if sim.projectiles.size() != 1:
		return "%d projectiles after one shot" % sim.projectiles.size()
	var bolt: float = rad_to_deg(sim.projectiles[0].velocity.normalized().angle_to(world))
	if bolt > TOLERANCE:
		return "from pitch %.0f the bolt left %.3f degrees from %s" % [pitch, bolt, world]
	return ""


func test_shipped_file_has_the_height_and_matches_the_defaults() -> String:
	var aim: LookAim = LookAim.parse_json(FileAccess.get_file_as_string(SHIPPED))
	if aim.error != "":
		return aim.error
	if aim.cone_vertical_degrees != LookAim.new().cone_vertical_degrees:
		return "shipped height %s, default %s" % [aim.cone_vertical_degrees, LookAim.new().cone_vertical_degrees]
	# Half the height must cover the 30 degrees from the pitch limit to vertical,
	# with a small margin, and not be a preset 1 value: the file has no preset.
	var half: float = aim.cone_vertical_degrees * 0.5
	if half < 90.0 - PITCH_LIMIT + 1.0 or half > 90.0 - PITCH_LIMIT + 5.0:
		return "half the height is %.1f degrees; it must just pass %.0f" % [half, 90.0 - PITCH_LIMIT]
	return ""


func test_from_pitch_plus_sixty_the_aim_reaches_straight_up() -> String:
	return _reaches(PITCH_LIMIT, Vector3.UP)


func test_from_pitch_minus_sixty_the_aim_reaches_straight_down() -> String:
	return _reaches(-PITCH_LIMIT, Vector3.DOWN)


func test_sideways_the_old_cone_still_holds() -> String:
	var aim: LookAim = LookAim.new()
	var half: float = deg_to_rad(aim.cone_degrees) * 0.5
	for degrees: float in [-60.0, 30.0, 90.0]:
		var wanted_aim: Vector3 = LookAim.NOSE.rotated(Vector3.UP, -deg_to_rad(degrees))
		var axis: Vector3 = LookAim.NOSE.cross(wanted_aim).normalized()
		var old_edge: Vector3 = LookAim.NOSE.rotated(axis, half)
		var clamped: Vector3 = aim.clamp_to_cone(wanted_aim)
		# Exactly as before the cone had a height, so level runs keep their hashes.
		if clamped != old_edge:
			return "%.0f degrees right clamps to %s, before it was %s" % [degrees, clamped, old_edge]
	var inside: Vector3 = LookAim.NOSE.rotated(Vector3.UP, -deg_to_rad(10.0))
	if not aim.clamp_to_cone(inside).is_equal_approx(inside.normalized()):
		return "an aim 10 degrees right was moved"
	return ""


func test_the_edge_is_the_height_above_and_an_ellipse_between() -> String:
	var aim: LookAim = LookAim.new()
	var up: Vector3 = aim.clamp_to_cone(LookAim.NOSE.rotated(Vector3.RIGHT, deg_to_rad(80.0)))
	var above: float = rad_to_deg(LookAim.NOSE.angle_to(up))
	if absf(above - aim.cone_vertical_degrees * 0.5) > 1.0e-3 or up.x != 0.0 or up.y <= 0.0:
		return "an aim 80 degrees up stopped %.3f degrees up at %s" % [above, up]
	var wide: float = deg_to_rad(aim.cone_degrees) * 0.5
	var tall: float = deg_to_rad(aim.cone_vertical_degrees) * 0.5
	var diagonal: Vector3 = Vector3(1.0, 1.0, -0.1).normalized()
	var edge: float = aim.edge_half_angle(diagonal)
	if edge <= wide or edge >= tall:
		return "the diagonal edge %.3f is not between %.3f and %.3f" % [edge, wide, tall]
	# On the ellipse: (angle across / wide)^2 + (angle up / tall)^2 = 1.
	var lean: Vector2 = Vector2(diagonal.x, diagonal.y).normalized() * edge
	var on: float = pow(lean.x / wide, 2.0) + pow(lean.y / tall, 2.0)
	if absf(on - 1.0) > 1.0e-4:
		return "the diagonal edge is off the ellipse: %.6f" % on
	var clamped: Vector3 = aim.clamp_to_cone(diagonal)
	if absf(LookAim.NOSE.angle_to(clamped) - edge) > 1.0e-5:
		return "the diagonal clamped %.5f from the nose, its edge is %.5f" % [LookAim.NOSE.angle_to(clamped), edge]
	return ""


func test_the_height_is_in_the_rule_hash_and_the_json() -> String:
	var plain: LookAim = LookAim.new()
	var taller: LookAim = LookAim.new()
	taller.cone_vertical_degrees = 70.0
	if plain.values_hash() == taller.values_hash():
		return "a different height hashes the same"
	var back: LookAim = LookAim.parse_json(taller.to_json())
	if back.error != "" or back.values_hash() != taller.values_hash():
		return "%s did not read back: %s" % [taller.to_json(), back.error]
	var cases: Dictionary = {
		"{\"cone_degrees\": 35, \"gimbal_degrees_per_second\": 180}": "missing key \"cone_vertical_degrees\"",
		"{\"cone_degrees\": 35, \"cone_vertical_degrees\": 171, \"gimbal_degrees_per_second\": 180}":
			"key \"cone_vertical_degrees\" is 171",
	}
	for text: String in cases:
		var aim: LookAim = LookAim.parse_json(text)
		if not aim.error.contains(cases[text]):
			return "%s gave error '%s', expected '%s'" % [text, aim.error, cases[text]]
	return ""


func test_a_vertical_run_is_deterministic() -> String:
	var hashes: Array[int] = []
	for run: int in 2:
		var sim: Sim = _pitched_sim(PITCH_LIMIT)
		_step(sim, _aiming_at(sim.ships[0], Vector3.UP, true), 90)
		hashes.append(sim.state_hash())
	return "" if hashes[0] == hashes[1] else "two identical runs hashed %d and %d" % hashes
