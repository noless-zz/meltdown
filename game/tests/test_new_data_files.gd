extends RefCounted

## A new robot, weapon, ship part and room module work from their data files
## alone (ARC-4, #1620). Each test points the loader the game uses at a fixture
## folder under `tests/fixtures/new_data/` and shows the game uses the new
## file: the robot spawns armed, the weapon fires, the part is fitted and felt,
## and the generator places the room module in a level that validates. The last
## test checks that no game script names a fixture, so none of this comes from
## a code branch.
##
## A new utility module (#1796, CRF-5, CRF-4): its module file and its upgrade
## file alone let it be crafted, fitted, carried into a run and kept in the
## profile. It has no behaviour of its own; it is fitted and carried only.

const FIXTURES: String = "res://tests/fixtures/new_data"
const SHIP_FILE: String = "res://data/ships/default_ship.json"
## A scratch ship file whose loadout names the fixture weapon.
const SCRATCH_SHIP: String = "user://test_new_data_files_ship.json"
## Every id the fixture files introduce; no game script may name one.
const FIXTURE_IDS: Array[String] = [
	"fixture_crawler", "fixture_spitter", "fixture_bolt", "fixture_plating",
	"fixture_stub_tunnel", "fixture_beacon",
]
## Seeds tried for a level holding the fixture module; with ten modules a level
## and nine kinds to draw from, the first few seeds already place it.
const MODULE_SEEDS: int = 100
## Ticks a session runs: long enough for a shot to leave the ship.
const TICKS: int = 30
## Scratch stores for the utility module test.
const SCRATCH_PROFILE: String = "user://test_new_data_files_profile.json"
const SCRATCH_FITTING: String = "user://test_new_data_files_fitting.json"
## Folders that hold no game code: tests, editor caches and add-ons.
const SKIPPED_DIRS: Array[String] = ["res://tests", "res://.godot", "res://addons"]


## Fires the primary weapon every tick.
class FiringInput:
	extends ShipInputSource

	func next_input(_tick: int) -> ShipInput:
		var input: ShipInput = ShipInput.new()
		input.fire_primary = true
		return input


static func _dir(kind: String) -> String:
	return FIXTURES.path_join(kind)


static func _ship_data() -> Dictionary:
	return JSON.parse_string(FileAccess.get_file_as_string(SHIP_FILE)) as Dictionary


static func _weapon(dir: String, id: String) -> WeaponDef:
	return WeaponDef.parse_json(FileAccess.get_file_as_string(dir.path_join(id + ".json")))


func test_a_new_robot_file_spawns_armed_with_its_new_weapon_file() -> String:
	var spawns: Array[RobotSpawn] = LocalSession.load_spawns(FIXTURES.path_join("spawns.json"),
		_dir("robots"), _dir("robot_weapons"))
	if spawns.size() != 1:
		return "SpawnLoader.load_spawns read %d spawns from the fixture folder" % spawns.size()
	var session: LocalSession = LocalSession.new(0, null, null, null, spawns)
	session.advance(TICKS * ShipState.TICK_DT)
	if session.sim.robots.size() != 1:
		return "%d robots in the session" % session.sim.robots.size()
	var robot: RobotState = session.sim.robots[0]
	if robot.def.id != "fixture_crawler" or robot.def.hull != 33.0:
		return "spawned %s with hull %s" % [robot.def.id, robot.def.hull]
	if robot.weapon == null:
		return "the fixture robot spawned unarmed"
	var want: WeaponDef = _weapon(_dir("robot_weapons"), "fixture_spitter")
	if robot.weapon.values_hash() != want.values_hash():
		return "the fixture robot carries a weapon other than fixture_spitter"
	return ""


func test_a_new_weapon_file_is_fitted_fired_and_dropped_as_a_part() -> String:
	var data: Dictionary = _ship_data()
	data[ShipTuning.LOADOUT_KEY] = {"primary": ["fixture_bolt", ""], "secondary": ["", ""], "utility": []}
	var file: FileAccess = FileAccess.open(SCRATCH_SHIP, FileAccess.WRITE)
	file.store_string(JSON.stringify(data))
	file.close()
	var tuning: ShipTuning = LocalSession.load_tuning(SCRATCH_SHIP, _dir("weapons"))
	DirAccess.remove_absolute(SCRATCH_SHIP)
	if tuning == null:
		return "SpawnLoader.load_tuning rejected a ship naming the fixture weapon"
	var parts: Dictionary[String, WeaponDef] = LocalSession.load_parts(_dir("weapons"))
	if parts.keys() != ["fixture_bolt"]:
		return "SpawnLoader.load_parts read %s from the fixture folder" % [parts.keys()]
	var session: LocalSession = LocalSession.new(0, FiringInput.new(), null, tuning, [], null, parts)
	if session.sim.ships[0].primary_ids[0] != "fixture_bolt":
		return "primary slot 1 holds %s" % session.sim.ships[0].primary_ids[0]
	session.advance(TICKS * ShipState.TICK_DT)
	if session.sim.projectiles.is_empty():
		return "the fixture weapon fired nothing in %d ticks" % TICKS
	for shot: Projectile in session.sim.projectiles:
		if shot.damage != 7.25:
			return "a shot does %s damage, not the fixture's 7.25" % shot.damage
	return ""


func test_a_new_part_file_is_fitted_and_raises_the_hull() -> String:
	var tree: UpgradeTree = UpgradeTree.parse(RunShip.upgrade_texts(_dir("upgrades")))
	if tree.error != "" or not tree.has_upgrade("fixture_plating"):
		return "RunShip.upgrade_texts gave no fixture upgrade: %s" % tree.error
	var profile: Profile = Profile.new()
	profile.crafted.assign(["fixture_plating"])
	var fitting: Fitting = Fitting.new()
	fitting.parts = {"shield": "", "hull": "fixture_plating", "engine": ""}
	var data: Dictionary = _ship_data()
	var notes: Array[String] = []
	var ship: Dictionary = RunStartShip.build(data, fitting, tree, profile, null, notes, _dir("ship_parts"))
	if not notes.is_empty():
		return "RunStartShip.build left the fixture part out: %s" % [notes]
	var tuning: ShipTuning = ShipTuning.parse_json(JSON.stringify(ship))
	if tuning.error != "":
		return "the fitted ship was rejected: %s" % tuning.error
	tuning.loadout.resolve({"pulse_cannon": FileAccess.get_file_as_string(LocalSession.WEAPON_DIR.path_join("pulse_cannon.json"))})
	var session: LocalSession = LocalSession.new(0, null, null, tuning)
	var want: float = float(data["max_hull"]) * 1.15
	if not is_equal_approx(session.sim.ships[0].max_hull, want):
		return "max hull %s, want %s" % [session.sim.ships[0].max_hull, want]
	return ""


func test_a_new_room_module_file_is_placed_by_the_generator() -> String:
	var added: Array[ModuleDef] = SeedLevel.load_modules({}, _dir("modules"))
	if added.size() != 1 or added[0].error != "":
		return "SeedLevel.load_modules read %d modules from the fixture folder" % added.size()
	var inputs: SeedLevel = SeedLevel.load_inputs()
	if inputs.error != "":
		return "shipped inputs rejected: %s" % inputs.error
	inputs.modules.append_array(added)
	for level_seed: int in MODULE_SEEDS:
		var generator: MineGenerator = inputs.generate(level_seed)
		var placed: bool = generator.placements.any(func(placement: ModulePlacement) -> bool:
			return placement.module_id == "fixture_stub_tunnel")
		if not placed:
			continue
		var level: LevelDef = inputs.level_of(generator)
		if level.error == "" and inputs.validate(level, generator).is_empty():
			return ""
	return "no seed below %d gave a valid level holding the fixture module" % MODULE_SEEDS


func test_a_new_utility_module_file_is_crafted_fitted_carried_and_kept() -> String:
	var module_dirs: Array[String] = [_dir("utility")]
	var tree: UpgradeTree = UpgradeTree.parse(RunShip.upgrade_texts(_dir("upgrades")))
	if tree.error != "" or not tree.has_upgrade("fixture_beacon"):
		return "RunShip.upgrade_texts gave no fixture module upgrade: %s" % tree.error
	var profile: Profile = Profile.new()
	profile.bank({"cell_salts": 1})
	var crafted: String = Crafting.craft(profile, tree, "fixture_beacon")
	if crafted != "":
		return "crafting the fixture module: %s" % crafted
	var fitting: Fitting = Fitting.new()
	fitting.utility.assign(["fixture_beacon"])
	var data: Dictionary = _ship_data()
	var refused: String = Fitting.check(fitting, tree, profile.crafted, data)
	if not refused.ends_with("not fittable yet"):
		return "without its module file the fixture module gave '%s'" % refused
	var reason: String = Fitting.check(fitting, tree, profile.crafted, data, module_dirs)
	if reason != "":
		return "the fixture module was not fitted: %s" % reason
	_clean_stores()
	var profiles: ProfileStore = ProfileStore.new(SCRATCH_PROFILE)
	var fittings: FittingStore = FittingStore.new(SCRATCH_FITTING)
	if not profiles.save(profile) or not fittings.save(fitting):
		_clean_stores()
		return "saving the stores: %s %s" % [profiles.message, fittings.message]
	var kept_profile: Profile = profiles.load_profile()
	var kept: Fitting = FittingStore.valid_for(fittings.load_fitting(), tree, kept_profile.crafted, data,
		[], module_dirs)
	var ship: RunShip = RunShip.new()
	ship.fittings = fittings
	ship.upgrades_dir = _dir("upgrades")
	ship.module_dirs = module_dirs
	var tuning: ShipTuning = ship.tuning_for(kept_profile, null)
	_clean_stores()
	if not kept_profile.crafted.has("fixture_beacon"):
		return "the profile kept %s" % [kept_profile.crafted]
	if kept.utility != (["fixture_beacon"] as Array[String]):
		return "the stored fitting kept %s" % [kept.utility]
	if not ship.notes.is_empty() or tuning == null:
		return "the run left the fitting out: %s" % [ship.notes]
	var session: LocalSession = LocalSession.new(0, null, null, tuning)
	if session.sim.ships[0].utility_slots != (["fixture_beacon", ""] as Array[String]):
		return "the run's ship carries %s" % [session.sim.ships[0].utility_slots]
	return ""


func _clean_stores() -> void:
	for path: String in [SCRATCH_PROFILE, SCRATCH_FITTING]:
		for each: String in [path, SafeFileWrite.temp_path(path)]:
			if FileAccess.file_exists(each):
				DirAccess.remove_absolute(each)


func test_no_game_script_names_a_fixture() -> String:
	var scripts: Array[String] = []
	_collect_scripts("res://", scripts)
	if scripts.size() < 50:
		return "only %d game scripts found; the scan missed the game" % scripts.size()
	for path: String in scripts:
		var text: String = FileAccess.get_file_as_string(path)
		for id: String in FIXTURE_IDS:
			if text.contains(id):
				return "%s names the fixture %s" % [path, id]
	return ""


static func _collect_scripts(dir: String, into: Array[String]) -> void:
	if SKIPPED_DIRS.has(dir.trim_suffix("/")):
		return
	for file: String in DirAccess.get_files_at(dir):
		if file.ends_with(".gd"):
			into.append(dir.path_join(file))
	for sub: String in DirAccess.get_directories_at(dir):
		_collect_scripts(dir.path_join(sub), into)
