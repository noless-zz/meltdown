extends RefCounted

## Flares (#1603; CMB-5, LGT-1, ARC-2, ARC-4): a secondary weapon in data
## whose shot hits nothing, sticks to the first wall it meets and burns there
## for `light_seconds`, as simulation state that a replay carries exactly.

const WEAPON_DIR: String = "res://data/weapons/"
const FLARE: String = "lumen_dart"
const DRONE: String = "res://data/robots/drone.json"
## A corridor whose far wall is 20 m ahead of the ship at the origin.
const WALL_Z: float = -20.0
const GOOD: String = "{\"fire_interval_ticks\": 30, \"projectile_speed\": 40.0, \"lifetime\": 3.0, \"damage\": 0.0, \"energy_cost\": 0.0, \"slot_kind\": \"secondary\", \"ammo_max\": 4, \"ammo_start\": 4%s}"


static func _weapon() -> WeaponDef:
	return WeaponDef.parse_json(FileAccess.get_file_as_string(WEAPON_DIR + FLARE + ".json"))


static func _corridor() -> BoxBounds:
	return BoxBounds.new(Vector3(-3.0, -3.0, WALL_Z), Vector3(3.0, 3.0, 3.0))


## A ship at the origin facing the far wall, with the flare in secondary slot 1.
static func _armed(run_seed: int = 7) -> Sim:
	var sim: Sim = Sim.new(run_seed, 1, _corridor())
	sim.ships[0].secondary_slots[0] = _weapon()
	sim.ships[0].secondary.fill(sim.ships[0].secondary_slots)
	return sim


static func _step(sim: Sim, secondary: bool) -> void:
	var input: ShipInput = ShipInput.new()
	input.fire_secondary = secondary
	var inputs: Array[ShipInput] = [input]
	sim.step(inputs)


## One launch, then steps with the trigger let go until the flare has stuck
## or `limit` ticks have passed.
static func _launch_and_stick(sim: Sim, limit: int = 120) -> void:
	_step(sim, true)
	while sim.flares.is_empty() and limit > 0:
		_step(sim, false)
		limit -= 1


func test_the_shipped_flare_loads_from_data() -> String:
	var flare: WeaponDef = _weapon()
	if flare.error != "":
		return flare.error
	if not flare.is_secondary() or not flare.is_flare() or not flare.uses_ammo():
		return "the flare is not a secondary flare with ammunition"
	if flare.light_ticks() != roundi(flare.light_seconds * ShipState.TICK_RATE):
		return "light_ticks %d for %s s" % [flare.light_ticks(), flare.light_seconds]
	if flare.damage != 0.0 or flare.is_guided() or flare.blast_radius != 0.0:
		return "a flare should damage nothing"
	# Robots drop it since #1729, so it is in the salvage catalogue, and still crafted.
	if flare.crafted_only or not SpawnLoader.load_parts().has(FLARE):
		return "the flare is not in the salvage catalogue"
	var tree: UpgradeTree = UpgradeTree.parse(RunShip.upgrade_texts(UpgradeTree.UPGRADES_DIR))
	var upgrade: UpgradeDef = tree.get_upgrade(FLARE)
	if upgrade == null or upgrade.kind != "secondary" or upgrade.grants != FLARE:
		return "no secondary upgrade crafts the flare"
	return ""


func test_bad_flare_values_are_rejected_naming_the_field() -> String:
	var cases: Dictionary = {
		", \"light_seconds\": -1": "light_seconds",
		", \"light_seconds\": 601": "light_seconds",
		", \"light_seconds\": \"long\"": "light_seconds",
		", \"light_seconds\": 10, \"blast_radius\": 2.0": "light_seconds",
		", \"light_seconds\": 10, \"seek_turn_rate\": 90, \"seek_cone_degrees\": 30": "light_seconds",
	}
	for extra: String in cases:
		var weapon: WeaponDef = WeaponDef.parse_json(GOOD % extra)
		if weapon.error == "" or not weapon.error.contains(cases[extra]):
			return "%s gave '%s'" % [extra, weapon.error]
	var primary: WeaponDef = WeaponDef.parse_json(
		"{\"fire_interval_ticks\": 10, \"projectile_speed\": 120.0, \"lifetime\": 1.5, \"damage\": 8.0, \"energy_cost\": 2.0, \"light_seconds\": 5}")
	if not primary.error.contains("slot_kind"):
		return "a primary with light_seconds gave '%s'" % primary.error
	return ""


func test_light_seconds_joins_the_hash_only_for_a_flare() -> String:
	var plain: WeaponDef = WeaponDef.parse_json(GOOD % "")
	var flare: WeaponDef = WeaponDef.parse_json(GOOD % ", \"light_seconds\": 10")
	if plain.error != "" or flare.error != "":
		return plain.error + flare.error
	if plain.is_flare() or plain.light_ticks() != 0:
		return "a secondary without light_seconds reads as a flare"
	var as_before: int = hash([plain.fire_interval_ticks, plain.projectile_speed, plain.lifetime, plain.damage,
		plain.energy_cost, "secondary", plain.ammo_max, plain.ammo_start, plain.seek_turn_rate,
		plain.seek_cone_degrees, plain.blast_radius])
	if plain.values_hash() != as_before:
		return "a secondary without light_seconds changed its values hash"
	if flare.values_hash() == plain.values_hash():
		return "light_seconds is not in the values hash"
	var line: Dictionary = ReplayLines.weapon_data(plain)
	if line.has(WeaponDef.FLARE_KEY):
		return "a plain secondary's replay line names light_seconds"
	return ""


func test_launching_spends_one_round_and_sets_no_damage() -> String:
	var sim: Sim = _armed()
	var start: int = sim.ships[0].secondary.ammo[0]
	_step(sim, true)
	if sim.ships[0].secondary.ammo[0] != start - 1:
		return "ammunition %d after one launch from %d" % [sim.ships[0].secondary.ammo[0], start]
	if sim.projectiles.size() != 1 or sim.projectiles[0].light_ticks != _weapon().light_ticks():
		return "the launch made %d shots" % sim.projectiles.size()
	if sim.projectiles[0].damage != 0.0:
		return "the flare shot carries damage"
	return ""


func test_a_flare_sticks_to_the_first_wall_it_meets() -> String:
	var sim: Sim = _armed()
	_launch_and_stick(sim)
	if sim.flares.size() != 1:
		return "%d flares after the shot reached the wall" % sim.flares.size()
	if not sim.projectiles.is_empty():
		return "the flare shot flies on after sticking"
	var flare: Flare = sim.flares[0]
	if absf(flare.position.z - WALL_Z) > 0.01 or Vector2(flare.position.x, flare.position.y).length() > 0.01:
		return "the flare stuck at %s, not on the wall at z %s" % [flare.position, WALL_Z]
	if flare.ticks_left != _weapon().light_ticks() or flare.owner_index != 0:
		return "the flare burns %d ticks for ship %d" % [flare.ticks_left, flare.owner_index]
	return ""


func test_a_flare_passes_a_robot_unharmed() -> String:
	var sim: Sim = _armed()
	var drone: RobotDef = RobotDef.parse_json(FileAccess.get_file_as_string(DRONE))
	sim.spawn_robot(drone, Vector3(0.0, 0.0, -10.0), Basis.IDENTITY)
	_launch_and_stick(sim)
	if sim.robots.size() != 1 or sim.robots[0].hull != drone.hull:
		return "the robot in the flare's path was harmed"
	if sim.flares.size() != 1 or absf(sim.flares[0].position.z - WALL_Z) > 0.01:
		return "the flare stopped short of the wall"
	return ""


func test_a_flare_in_open_space_burns_out_unstuck() -> String:
	var sim: Sim = Sim.new(7, 1, null)
	sim.ships[0].secondary_slots[0] = _weapon()
	sim.ships[0].secondary.fill(sim.ships[0].secondary_slots)
	_step(sim, true)
	for tick: int in _weapon().lifetime_ticks() + 2:
		_step(sim, false)
	if not sim.projectiles.is_empty() or not sim.flares.is_empty():
		return "a flare with no wall to meet is still there"
	return ""


func test_a_flare_burns_out_after_light_seconds() -> String:
	var sim: Sim = _armed()
	_launch_and_stick(sim)
	if sim.flares.is_empty():
		return "the flare never stuck"
	var light_ticks: int = _weapon().light_ticks()
	for tick: int in light_ticks - 1:
		_step(sim, false)
	if sim.flares.size() != 1 or sim.flares[0].ticks_left != 1:
		return "one tick before the end, %d flares" % sim.flares.size()
	_step(sim, false)
	if not sim.flares.is_empty():
		return "the flare still burns after %d ticks" % light_ticks
	return ""


func test_same_seed_and_inputs_give_the_same_hash() -> String:
	var first: Sim = _armed(11)
	var second: Sim = _armed(11)
	var without: Sim = Sim.new(11, 1, _corridor())
	for sim: Sim in [first, second, without]:
		_launch_and_stick(sim, 60)
	if first.state_hash() != second.state_hash():
		return "two equal runs with a flare differ"
	if first.state_hash() == without.state_hash():
		return "a burning flare is not in the hash"
	var stuck: int = first.state_hash()
	_step(first, false)
	if first.state_hash() == stuck:
		return "a flare burning down does not move the hash"
	return ""


func test_a_replay_carries_the_flare_exactly() -> String:
	var replay: Replay = Replay.new(9, 1)
	replay.set_box(Vector3i(-3000, -3000, -20000), Vector3i(3000, 3000, 3000))
	replay.loadout = ShipLoadout.new()
	replay.loadout.set_slot("secondary", 0, FLARE, _weapon())
	for tick: int in 90:
		var input: ShipInput = ShipInput.new()
		input.fire_secondary = tick < 2
		var inputs: Array[ShipInput] = [input]
		replay.add_tick(inputs)
	var text: String = replay.to_text()
	if not text.contains("\"light_seconds\""):
		return "the replay's weapon line lacks light_seconds"
	var reread: Replay = Replay.from_text(text)
	if reread.error != "":
		return reread.error
	var first: Sim = replay.run()
	var second: Sim = reread.run()
	if first == null or second == null:
		return replay.run_error + reread.run_error
	if first.flares.size() != 1:
		return "the replay left %d flares burning" % first.flares.size()
	if first.state_hash() != second.state_hash():
		return "the reread replay flew to another hash"
	return ""
