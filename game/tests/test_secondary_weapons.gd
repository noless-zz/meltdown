extends RefCounted

## Secondary weapons as data (#1553, part 2 of #1543; CMB-1, ARC-2, ARC-4,
## NAM-3): the optional keys of a weapon file, the two shipped secondaries,
## the secondary trigger with its ammunition and dry press, guidance, blast,
## and what joins the state hash.

const WEAPON_DIR: String = "res://data/weapons/"
const BREAKER: String = "breaker_charge"
const SEEKER: String = "wisp_seeker"
const PRIMARIES: Array[String] = ["pulse_cannon", "needle_gun", "slug_thrower", "arc_lance",
	"ember_coil", "hollow_spike", "quill_battery", "drift_mortar"]
const DRONE: String = "res://data/robots/drone.json"


static func _weapon(id: String) -> WeaponDef:
	return WeaponDef.parse_json(FileAccess.get_file_as_string(WEAPON_DIR + id + ".json"))


static func _input(secondary: bool) -> ShipInput:
	var input: ShipInput = ShipInput.new()
	input.fire_secondary = secondary
	return input


static func _armed(slot_1: WeaponDef, slot_2: WeaponDef = null) -> Sim:
	var sim: Sim = Sim.new(3, 1, null)
	sim.ships[0].secondary_slots[0] = slot_1
	sim.ships[0].secondary_slots[1] = slot_2
	sim.ships[0].secondary.fill(sim.ships[0].secondary_slots)
	return sim


static func _step(sim: Sim, secondary: bool) -> void:
	var inputs: Array[ShipInput] = [_input(secondary)]
	sim.step(inputs)


static func _drone() -> RobotDef:
	return RobotDef.parse_json(FileAccess.get_file_as_string(DRONE))


static func _shots(sim: Sim) -> int:
	var count: int = 0
	for projectile: Projectile in sim.projectiles:
		if projectile.secondary_slot >= 0:
			count += 1
	return count


func test_every_existing_weapon_reads_as_a_primary_unchanged() -> String:
	for id: String in PRIMARIES:
		var weapon: WeaponDef = _weapon(id)
		if weapon.error != "":
			return "%s: %s" % [id, weapon.error]
		if weapon.is_secondary() or weapon.uses_ammo() or weapon.is_guided() or weapon.blast_radius != 0.0:
			return "%s read as a secondary" % id
	return ""


func test_the_two_secondaries_load_and_differ() -> String:
	var breaker: WeaponDef = _weapon(BREAKER)
	var seeker: WeaponDef = _weapon(SEEKER)
	for weapon: WeaponDef in [breaker, seeker]:
		if weapon.error != "":
			return weapon.error
		if not weapon.is_secondary() or not weapon.uses_ammo() or weapon.ammo_start != weapon.ammo_max:
			return "%s is not a full secondary with ammunition" % weapon.name
	if breaker.is_guided() or breaker.blast_radius <= 0.0:
		return "the Breaker Charge should be unguided with a blast"
	if not seeker.is_guided() or seeker.blast_radius != 0.0:
		return "the Wisp Seeker should be guided without a blast"
	if breaker.fire_interval_ticks <= seeker.fire_interval_ticks or breaker.damage <= seeker.damage:
		return "the heavy shot should be slower to fire and stronger"
	for id: String in PRIMARIES:
		if _weapon(id).damage >= breaker.damage:
			return "%s hits as hard as the Breaker Charge" % id
		if _weapon(id).values_hash() in [breaker.values_hash(), seeker.values_hash()]:
			return "%s fires like a secondary" % id
	return ""


func test_bad_secondary_values_are_rejected_naming_the_field() -> String:
	var base: String = '"fire_interval_ticks": 30, "projectile_speed": 40.0, "lifetime": 2.0, "damage": 10.0, "energy_cost": 0.0'
	var cases: Dictionary = {
		'{%s, "slot_kind": "tertiary"}': "slot_kind",
		'{%s, "slot_kind": 2}': "slot_kind",
		'{%s, "ammo_max": 4}': "ammo_max",
		'{%s, "slot_kind": "secondary", "ammo_max": -1}': "ammo_max",
		'{%s, "slot_kind": "secondary", "ammo_max": 2.5}': "ammo_max",
		'{%s, "slot_kind": "secondary", "ammo_max": 3, "ammo_start": 4}': "ammo_start",
		'{%s, "slot_kind": "secondary", "seek_turn_rate": 90.0}': "seek_turn_rate",
		'{%s, "slot_kind": "secondary", "seek_cone_degrees": 120.0, "seek_turn_rate": 90.0}': "seek_cone_degrees",
		'{%s, "slot_kind": "secondary", "blast_radius": 50.0}': "blast_radius",
		'{%s, "blast_radius": 2.0}': "blast_radius",
	}
	for template: String in cases:
		var weapon: WeaponDef = WeaponDef.parse_json(template % base)
		if weapon.error == "" or not weapon.error.contains(cases[template]):
			return "%s gave '%s', expected it to name %s" % [template % base, weapon.error, cases[template]]
	var good: WeaponDef = WeaponDef.parse_json('{%s, "slot_kind": "secondary"}' % base)
	if good.error != "" or not good.is_secondary() or good.uses_ammo():
		return "a secondary without ammunition: %s" % good.error
	return ""


func test_a_slot_takes_only_its_own_kind_of_weapon() -> String:
	var texts: Dictionary = {}
	for id: String in ["pulse_cannon", BREAKER]:
		texts[id] = FileAccess.get_file_as_string(WEAPON_DIR + id + ".json")
	var cases: Dictionary = {
		{"primary": [BREAKER, ""]}: "loadout.primary[0]",
		{"secondary": ["", "pulse_cannon"]}: "loadout.secondary[1]",
	}
	for entry: Dictionary in cases:
		var loadout: ShipLoadout = ShipLoadout.from_data(entry)
		var problem: String = loadout.resolve(texts)
		if not problem.contains(cases[entry]):
			return "%s gave '%s'" % [entry, problem]
	var right: ShipLoadout = ShipLoadout.from_data({"primary": ["pulse_cannon", ""], "secondary": [BREAKER, ""]})
	if right.resolve(texts) != "":
		return "a fitting loadout was refused"
	var ship: ShipState = ShipState.new()
	right.equip(ship)
	if ship.secondary.ammo[0] != _weapon(BREAKER).ammo_start or ship.secondary.ammo[1] != 0:
		return "equipping loaded %s rounds" % [ship.secondary.ammo]
	return ""


func test_each_slot_fires_on_its_own_interval_while_held() -> String:
	var breaker: WeaponDef = _weapon(BREAKER)
	var seeker: WeaponDef = _weapon(SEEKER)
	var sim: Sim = _armed(breaker, seeker)
	_step(sim, false)
	if _shots(sim) != 0:
		return "fired without the trigger"
	var span: int = breaker.fire_interval_ticks * 2
	for tick: int in span:
		_step(sim, true)
	var ammo: Array[int] = sim.ships[0].secondary.ammo
	var fired: Array[int] = [breaker.ammo_start - ammo[0], seeker.ammo_start - ammo[1]]
	var wanted: Array[int] = [ceili(float(span) / breaker.fire_interval_ticks),
		ceili(float(span) / seeker.fire_interval_ticks)]
	if fired != wanted:
		return "in %d ticks the slots fired %s, expected %s" % [span, fired, wanted]
	return ""


func test_an_empty_weapon_stops_and_reports_one_dry_press() -> String:
	var weapon: WeaponDef = WeaponDef.parse_json('{"slot_kind": "secondary", "fire_interval_ticks": 2, "projectile_speed": 40.0, "lifetime": 0.2, "damage": 1.0, "energy_cost": 0.0, "ammo_max": 3, "ammo_start": 2}')
	var sim: Sim = _armed(weapon)
	var shots: int = 0
	var dry: int = 0
	var presses: Array[bool] = []
	for tick: int in 20:
		presses.append(true)
	for tick: int in 5:
		presses.append(false)
	for tick: int in 5:
		presses.append(true)
	for held: bool in presses:
		var before: int = sim.projectiles.size()
		_step(sim, held)
		shots += maxi(sim.projectiles.size() - before, 0)
		for event: SimEvent in sim.last_events:
			if event.kind == SimEvent.Kind.SECONDARY_EMPTY:
				dry += 1
				if event.ship != 0 or event.magnitude != 0.0:
					return "dry event %s" % event
	if sim.ships[0].secondary.ammo[0] != 0:
		return "%d rounds left" % sim.ships[0].secondary.ammo[0]
	# Two shots on the first press, which empties it while held: no dry event
	# until the trigger is pressed again, then exactly one.
	if dry != 1:
		return "%d dry events, expected one for the second press" % dry
	return ""


func test_a_weapon_without_ammunition_fires_on_energy() -> String:
	var weapon: WeaponDef = WeaponDef.parse_json('{"slot_kind": "secondary", "fire_interval_ticks": 10, "projectile_speed": 40.0, "lifetime": 0.2, "damage": 1.0, "energy_cost": 5.0}')
	var sim: Sim = _armed(weapon)
	var energy: float = sim.ships[0].energy
	_step(sim, true)
	if _shots(sim) != 1 or sim.ships[0].energy >= energy:
		return "no shot or no energy spent"
	return ""


func test_a_destroyed_ship_fires_no_secondary() -> String:
	var sim: Sim = _armed(_weapon(BREAKER))
	sim.ships[0].hull = 0.0
	_step(sim, true)
	if _shots(sim) != 0 or sim.ships[0].secondary.ammo[0] != _weapon(BREAKER).ammo_start:
		return "a wreck fired"
	return ""


## A guided shot fired along -z bends towards a robot inside its cone.
func test_a_guided_shot_turns_towards_a_robot_in_its_cone() -> String:
	var sim: Sim = _armed(_weapon(SEEKER))
	sim.spawn_robot(_drone(), Vector3(6.0, 0.0, -30.0), Basis.IDENTITY)
	_step(sim, true)
	var shot: Projectile = sim.projectiles[0]
	var start: Vector3 = shot.velocity
	for tick: int in 10:
		_step(sim, false)
		if sim.projectiles.is_empty():
			return "the shot ended early"
	var now: Vector3 = sim.projectiles[0].velocity
	if now.x <= 0.0 or absf(now.length() - start.length()) > 0.001:
		return "velocity went from %s to %s" % [start, now]
	var turned: float = rad_to_deg(start.angle_to(now))
	if turned > _weapon(SEEKER).seek_turn_rate * 11.0 / 60.0 + 0.01:
		return "turned %.2f degrees, faster than its rate" % turned
	return ""


func test_a_guided_shot_ignores_a_robot_outside_its_cone() -> String:
	var sim: Sim = _armed(_weapon(SEEKER))
	# 60 degrees off the nose, the cone is 40.
	sim.spawn_robot(_drone(), Vector3(17.3, 0.0, -10.0), Basis.IDENTITY)
	_step(sim, true)
	for tick: int in 10:
		_step(sim, false)
	var velocity: Vector3 = sim.projectiles[0].velocity
	if absf(velocity.x) > 0.0001 or absf(velocity.y) > 0.0001:
		return "the shot turned to %s" % velocity
	return ""


## The robot sits in a side room the shot can only see through a wall: the
## shot keeps straight and the wall still stops it.
func test_a_guided_shot_never_seeks_through_a_wall() -> String:
	var corridor: BoxBounds = BoxBounds.new(Vector3(-2.0, -2.0, -40.0), Vector3(2.0, 2.0, 2.0))
	var side: BoxBounds = BoxBounds.new(Vector3(4.0, -2.0, -40.0), Vector3(20.0, 2.0, -20.0))
	var boxes: Array[BoxBounds] = [corridor, side]
	var sim: Sim = Sim.new(3, 1, null)
	sim.set_walls(BoxUnion.new(boxes))
	sim.ships[0].secondary_slots[0] = _weapon(SEEKER)
	sim.ships[0].secondary.fill(sim.ships[0].secondary_slots)
	sim.spawn_robot(_drone(), Vector3(8.0, 0.0, -25.0), Basis.IDENTITY)
	if SecondaryShots.target_of(sim, Vector3.ZERO, Vector3.FORWARD, 40.0) != null:
		return "a robot behind a wall was taken as the target"
	_step(sim, true)
	for tick: int in 40:
		_step(sim, false)
		for projectile: Projectile in sim.projectiles:
			if absf(projectile.velocity.x) > 0.0001:
				return "the shot turned towards the walled-off robot"
			if absf(projectile.position.x) > 2.0:
				return "the shot left the corridor at %s" % projectile.position
	if sim.robots[0].hull < sim.robots[0].def.hull:
		return "the walled-off robot was hit"
	return ""


func test_a_blast_hurts_robots_near_the_hit_and_not_through_walls() -> String:
	var sim: Sim = _armed(_weapon(BREAKER))
	sim.spawn_robot(_drone(), Vector3(0.0, 0.0, -10.0), Basis.IDENTITY)
	sim.spawn_robot(_drone(), Vector3(2.0, 0.0, -10.0), Basis.IDENTITY)
	sim.spawn_robot(_drone(), Vector3(9.0, 0.0, -10.0), Basis.IDENTITY)
	_step(sim, true)
	var hits: int = 0
	for tick: int in 20:
		_step(sim, false)
		for event: SimEvent in sim.last_events:
			if event.kind == SimEvent.Kind.ROBOT_HIT:
				hits += 1
	if hits != 2 or sim.robots.size() != 1 or sim.robots[0].position.x != 9.0:
		return "%d hits, robots left %s" % [hits, sim.robots.map(func(r: RobotState) -> Vector3: return r.position)]
	return ""


func test_ammunition_and_guidance_join_the_hash_only_when_set() -> String:
	var plain: Sim = Sim.new(3, 1, null)
	_step(plain, true)
	var again: Sim = Sim.new(3, 1, null)
	_step(again, false)
	if again.state_hash() != plain.state_hash():
		return "secondary fire with no secondaries moved the hash"
	var a: Sim = _armed(_weapon(BREAKER))
	var b: Sim = _armed(_weapon(BREAKER))
	b.ships[0].secondary.ammo[0] -= 1
	if a.state_hash() == b.state_hash():
		return "the rounds left are not in the hash"
	var shot: Projectile = Projectile.new(Vector3.ZERO, Vector3.FORWARD, 0, 10, 1.0)
	var plain_hash: int = shot.state_hash()
	shot.secondary_slot = 1
	if shot.state_hash() != plain_hash:
		return "the slot moved a shot's hash"
	shot.seek_turn_rate = 90.0
	shot.seek_cone_degrees = 30.0
	if shot.state_hash() == plain_hash:
		return "guidance is not in a shot's hash"
	var primary: WeaponDef = _weapon("pulse_cannon")
	var as_before: int = hash([primary.fire_interval_ticks, primary.projectile_speed, primary.lifetime,
		primary.damage, primary.energy_cost])
	if primary.values_hash() != as_before:
		return "a primary's values hash changed"
	return ""


## A replay of a ship with a secondary is written as version 24 and flies back
## to the same hash; a version 23 line with a secondary is refused.
func test_a_replay_carries_the_secondaries_exactly() -> String:
	var replay: Replay = Replay.new(5, 1)
	replay.loadout = ShipLoadout.new()
	replay.loadout.set_slot("secondary", 0, BREAKER, _weapon(BREAKER))
	replay.loadout.set_slot("secondary", 1, SEEKER, _weapon(SEEKER))
	for tick: int in 120:
		var inputs: Array[ShipInput] = [_input(tick % 50 < 40)]
		replay.add_tick(inputs)
	var text: String = replay.to_text()
	if not text.begins_with("meltdown-replay %d\n" % ReplayLines.SECONDARY_WEAPON_VERSION):
		return "written as %s" % text.get_slice("\n", 0)
	var reread: Replay = Replay.from_text(text)
	if reread.error != "":
		return reread.error
	var first: Sim = replay.run()
	var second: Sim = reread.run()
	if first.state_hash() != second.state_hash():
		return "the reread replay flew to another hash"
	if first.ships[0].secondary.ammo[0] == _weapon(BREAKER).ammo_start:
		return "the replay fired nothing"
	var old: Replay = Replay.from_text(text.replace("meltdown-replay 24", "meltdown-replay 23"))
	if not old.error.contains("format version 24"):
		return "a version 23 secondary weapon line gave '%s'" % old.error
	return ""


func test_the_catalogue_leaves_out_secondaries() -> String:
	var parts: Dictionary[String, WeaponDef] = SpawnLoader.load_parts()
	if parts.has(BREAKER) or parts.has(SEEKER):
		return "a secondary is in the salvage catalogue"
	var loadout: ShipLoadout = ShipLoadout.new()
	loadout.set_slot("secondary", 0, BREAKER, _weapon(BREAKER))
	if SpawnLoader.with_loadout_weapons(parts, loadout).has(BREAKER):
		return "a fitted secondary joined the catalogue"
	return ""
