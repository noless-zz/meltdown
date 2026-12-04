class_name BotLookAim
extends RefCounted

## Look-aim for the bot pilot's preset-1 mode (#1805, CMB-8, CMF-6, CMF-5).
## Preset 1 has look-aim without a module, so a bot that flies preset 1 aims
## its guns as a preset-1 pilot does: it asks for the robot's lead point as
## `ShipInput.aim_q`, and the simulation keeps the guns inside the look-aim
## cone and turns them at the gimbal rate (`LookAim`, from
## `data/aim/look_aim.json`). The bot never holds a cone or a rate of its own,
## so it cannot aim better or worse than the pilot.
##
## It fires when the guns, not the nose, are on the lead point: with turns
## held to preset 1's slow caps, the nose lags a moving robot, and the guns
## cover the rest within the cone.
##
## Pure functions of the input and the ship as they stand: no state, no
## randomness and no clock (ARC-1, ARC-2). It only rewrites the input the bot
## would send, so the bot still writes no state (MP-2).


## `input` with the guns asked onto `target`'s lead point while `in_sight`, and
## fire held only when the guns are on it. Without a robot in sight the guns are
## asked back to the nose, and the input's own fire (at the reactor, say) is
## kept only once they are near it, so a shot never leaves where an earlier aim
## left the guns. `input` itself is not changed.
static func apply(input: ShipInput, ship: ShipState, target: RobotState,
		in_sight: bool) -> ShipInput:
	var out: ShipInput = copy(input)
	if target == null or not in_sight:
		out.aim_q = ShipInput.NOSE_AIM_Q
		out.fire_primary = input.fire_primary and guns_within(ship, nose(ship),
				BotAim.FIRE_CONE_HALF_ANGLE_DEG)
		return out
	var offset: Vector3 = BotAim.lead_point(ship, target) - ship.position
	out.aim_q = ShipInput.aim_q_from(ship.orientation.transposed() * offset)
	out.fire_primary = should_fire(ship, offset)
	return out


## Whether `ship`'s guns, as they point now, would put a shot within the bot's
## fire cone of a target `offset` away and within range of its longest-reaching
## primary weapon. `BotAim.should_fire` asks the same of the nose.
static func should_fire(ship: ShipState, offset: Vector3) -> bool:
	var weapon: WeaponDef = ship.aim_primary()
	if weapon == null:
		return false
	var weapon_range: float = weapon.projectile_speed * float(weapon.lifetime_ticks()) \
		* ShipState.TICK_DT
	var distance: float = offset.length()
	if distance > weapon_range:
		return false
	if distance == 0.0:
		return true
	return guns_within(ship, offset, BotAim.FIRE_CONE_HALF_ANGLE_DEG)


## Whether the guns point within `half_angle_deg` of `direction` (world space).
static func guns_within(ship: ShipState, direction: Vector3, half_angle_deg: float) -> bool:
	return StableAngle.between(guns(ship), direction) <= deg_to_rad(half_angle_deg)


## Where `ship`'s guns point, world space, as `ProjectileHits` fires them.
static func guns(ship: ShipState) -> Vector3:
	return (ship.orientation * ship.gun_direction).normalized()


static func nose(ship: ShipState) -> Vector3:
	return -ship.orientation.z.normalized()


## A field-by-field copy of `input`.
static func copy(input: ShipInput) -> ShipInput:
	var out: ShipInput = ShipInput.new()
	for property: Dictionary in input.get_script().get_script_property_list():
		if int(property["usage"]) & PROPERTY_USAGE_SCRIPT_VARIABLE:
			var property_name: StringName = StringName(property["name"])
			out.set(property_name, input.get(property_name))
	return out
