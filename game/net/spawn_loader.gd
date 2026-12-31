class_name SpawnLoader
extends RefCounted

## Reads the data files a session starts from: a ship file and its weapons,
## for `LocalSession.load_tuning`, and a level's robot spawn file, the robot
## types it names and the weapon each type fires, for
## `LocalSession.load_spawns`, and the part catalogue every weapon file makes,
## for `LocalSession.load_parts`. Core opens no files (ARC-1), so the reading
## happens here and core gets resolved definitions. Kept out of
## `local_session.gd` so that file stays under its size limit.

## Where the weapons a ship file's loadout names are read from, by id (#189).
const WEAPON_DIR: String = "res://data/weapons/"
## Where the robot types a spawn file names are read from, by id (#228).
const ROBOT_DIR: String = "res://data/robots/"
## Where the weapons robot types fire are read from, by id (#612).
const ROBOT_WEAPON_DIR: String = "res://data/robot_weapons/"
## How parts are picked up, pulled and dropped (#600).
const SALVAGE_FILE: String = "res://data/salvage.json"
## How robots scale with the number of ships (#2288, COOP-1).
const COOP_FILE: String = "res://data/run/coop.json"
## The crew benefit that adds slots to a hold (CRW-1), as the roles file names it.
const HOLD_SLOTS_STAT: String = "salvage_slots"
## The crew benefit that adds seconds to the meltdown (CRW-1).
const MELTDOWN_SECONDS_STAT: String = "meltdown_seconds"


## Reads a ship data file. Returns null, after printing why, when the file is
## missing or rejected, so the caller flies the built-in defaults.
## The weapons its loadout names are read from `weapon_dir` and resolved here,
## since core opens no files. If any of them is missing or rejected, the
## problem is printed and the ship flies unarmed with the file's other values:
## a half-armed ship would hide which weapon broke. A utility module with no
## data file in `module_dirs` rejects the file as a parse problem would (#1796).
static func load_tuning(path: String, weapon_dir: String = WEAPON_DIR,
		module_dirs: Array[String] = ShipLoadout.MODULE_DIRS) -> ShipTuning:
	var problem: String = ""
	var tuning: ShipTuning = null
	if not FileAccess.file_exists(path):
		problem = "file not found"
	else:
		tuning = ShipTuning.parse_json(FileAccess.get_file_as_string(path))
		problem = tuning.error
		if problem == "":
			problem = tuning.loadout.check_modules(module_ids(module_dirs))
	if problem != "":
		print("Meltdown: ship tuning %s rejected (%s); flying with the built-in defaults" % [path, problem])
		return null
	var texts: Dictionary = {}
	for id: String in tuning.loadout.weapon_ids():
		var weapon_path: String = weapon_dir.path_join(id + ".json")
		if FileAccess.file_exists(weapon_path):
			texts[id] = FileAccess.get_file_as_string(weapon_path)
	var weapon_problem: String = tuning.loadout.resolve(texts)
	if weapon_problem != "":
		print("Meltdown: ship loadout in %s rejected (%s); flying unarmed" % [path, weapon_problem])
	return tuning


## The utility module ids with a data file in `dirs`, sorted (#1796); see
## `ShipLoadout.module_ids`. A folder that cannot be read adds none.
static func module_ids(dirs: Array[String]) -> Array[String]:
	var names: Array = []
	for dir: String in dirs:
		names.append_array(DirAccess.get_files_at(dir))
	return ShipLoadout.module_ids(names)


## The most salvage slots a pilot's whole crew may add to their hold, from the roles
## file (CRW-3), for a ship that arrives from another player (#3250). A file that
## cannot be read gives no crew any slots, so 0.
static func hold_slots_cap(path: String = CrewRoles.ROLES_FILE) -> int:
	return _crew_cap(HOLD_SLOTS_STAT, path)


## The same for the seconds a pilot's whole crew may add to the meltdown (#3251).
static func meltdown_seconds_cap(path: String = CrewRoles.ROLES_FILE) -> int:
	return _crew_cap(MELTDOWN_SECONDS_STAT, path)


static func _crew_cap(stat: String, path: String) -> int:
	var roles: CrewRoles = CrewRoles.parse_json(FileAccess.get_file_as_string(path))
	return roles.cap(stat) if roles.error == "" else 0


## The replay in the file at `path`, for whoever flies it. A utility module this
## build has no data file for in `module_dirs` sets its `error`, naming the
## module (#3103): the flight would go another way without a word.
static func load_replay(path: String, module_dirs: Array[String] = ShipLoadout.MODULE_DIRS) -> Replay:
	var replay: Replay = Replay.load_file(path)
	if replay.error == "":
		replay.error = ReplayUtilityLine.check_modules(replay, module_ids(module_dirs))
	return replay


## The spawns in the file at `path`, with their types read from `robot_dir`
## and their weapons from `weapon_dir`. Returns an empty list, after printing
## why, when the spawn file or any robot type is missing or rejected: a level
## with some robots silently missing would hide which file broke. A missing or
## rejected weapon file only disarms the robots that fire it, after printing
## why, since the level still makes sense with an unarmed robot (CMB-3, #269).
static func load_spawns(path: String, robot_dir: String, weapon_dir: String) -> Array[RobotSpawn]:
	var none: Array[RobotSpawn] = []
	if not FileAccess.file_exists(path):
		print("Meltdown: robot spawns %s rejected (file not found); no robots" % path)
		return none
	return resolve_list(RobotSpawnList.parse_json(FileAccess.get_file_as_string(path)),
		path, robot_dir, weapon_dir)


## The spawns of `list`, already parsed from the file at `source`, resolved
## and armed as `load_spawns` does. A level file carries its spawns inline, so
## the main scene's level switch (#291) resolves them here, the same way as the
## test tunnel's spawn file (#269). `source` only names the file in messages.
static func resolve_list(list: RobotSpawnList, source: String, robot_dir: String,
		weapon_dir: String) -> Array[RobotSpawn]:
	var none: Array[RobotSpawn] = []
	var problem: String = list.error
	if problem == "":
		var texts: Dictionary = {}
		for id: String in list.ids():
			var robot_path: String = robot_dir.path_join(id + ".json")
			if FileAccess.file_exists(robot_path):
				texts[id] = FileAccess.get_file_as_string(robot_path)
		problem = list.resolve(texts)
	if problem != "":
		print("Meltdown: robot spawns %s rejected (%s); no robots" % [source, problem])
		return none
	arm(list.spawns, weapon_dir)
	return list.spawns


## Gives each spawn the weapon its type names, read from `weapon_dir`. The
## file name comes from `RobotDef.weapon_path()`, so the data folder can be
## swapped in tests. Each file is read once; robots of one type share the
## parsed weapon, as they share their `RobotDef`, since neither is changed
## after it is read.
static func arm(spawns: Array[RobotSpawn], weapon_dir: String) -> void:
	var resolved: Dictionary[String, WeaponDef] = {}
	var reported: Dictionary[String, bool] = {}
	for spawn: RobotSpawn in spawns:
		var weapon_path: String = weapon_dir.path_join(spawn.def.weapon_path().get_file())
		if not resolved.has(weapon_path) and not reported.has(weapon_path):
			var problem: String = ""
			if not FileAccess.file_exists(weapon_path):
				problem = "file not found"
			else:
				var weapon: WeaponDef = WeaponDef.parse_json(FileAccess.get_file_as_string(weapon_path))
				problem = weapon.error
				if problem == "":
					resolved[weapon_path] = weapon
			if problem != "":
				reported[weapon_path] = true
				print("Meltdown: weapon %s for robot type %s rejected (%s); it spawns unarmed"
					% [weapon_path, spawn.id, problem])
		spawn.weapon = resolved.get(weapon_path, null)


## The part catalogue: every weapon data file in `weapon_dir`, keyed by its
## file name without `.json`, the id robots drop it under (`RobotDef.salvage`)
## and a loadout names it by (SLV-1, ARC-4, #320). See `parts_from_files`.
static func load_parts(weapon_dir: String = WEAPON_DIR) -> Dictionary[String, WeaponDef]:
	return parts_from_files(weapon_dir, DirAccess.get_files_at(weapon_dir))


## The part catalogue from the files `names` in `weapon_dir`. The names are
## sorted first: directory listing order is not promised to match from one
## machine to the next, and the catalogue's order must not depend on it, or
## two machines would start the same session differently (ARC-1, MP-2, #381).
## A file that is rejected, or whose name is not a valid id, is left out after
## printing why: one broken weapon should not stop every other part from
## slotting. A weapon marked `crafted_only` is left out quietly: robots never
## drop it, and keeping it out of the catalogue keeps every session hash as it
## was when a crafted weapon file is added (#1105, SLV-1, ARC-2). A ship fitted
## with one still gets it; see `LocalSession`.
static func parts_from_files(weapon_dir: String, names: PackedStringArray) -> Dictionary[String, WeaponDef]:
	var parts: Dictionary[String, WeaponDef] = {}
	var files: PackedStringArray = names.duplicate()
	files.sort()
	for file: String in files:
		if file.get_extension() != "json":
			continue
		var id: String = file.get_basename()
		var problem: String = ShipLoadout.check_id("part id", id)
		var weapon: WeaponDef = null
		if problem == "":
			weapon = WeaponDef.parse_json(FileAccess.get_file_as_string(weapon_dir.path_join(file)))
			problem = weapon.error
		if problem != "":
			print("Meltdown: part %s rejected (%s); it cannot be slotted"
				% [weapon_dir.path_join(file), problem])
			continue
		# Secondaries are in since robots drop them (#1646); `PartSlotting`
		# puts each kind only into its own slots.
		if weapon.crafted_only:
			continue
		parts[id] = weapon
	return parts


## `parts` plus every weapon `loadout` names that `parts` lacks, so a fitted
## crafted-only weapon (#1105), which the salvage catalogue leaves out, can be
## slotted again after it is dropped and picked up. An empty catalogue stays
## empty: a session without one slots nothing, and its hash must not change.
static func with_loadout_weapons(parts: Dictionary[String, WeaponDef],
		loadout: ShipLoadout) -> Dictionary[String, WeaponDef]:
	if parts.is_empty() or loadout == null:
		return parts
	var all: Dictionary[String, WeaponDef] = parts
	var copied: bool = false
	# A catalogue recorded before secondaries dropped (#1646) holds none and is
	# hashed, so a fitted secondary joins only a catalogue that already has one.
	var takes_secondaries: bool = ReplayPartLines.parts_version(parts) > 0
	for kind: String in ShipLoadout.KINDS:
		var ids: Array[String] = loadout.ids_of(kind)
		var weapons: Array[WeaponDef] = loadout.weapons_of(kind)
		for slot: int in mini(ids.size(), weapons.size()):
			var id: String = ids[slot]
			if id == "" or all.has(id) or weapons[slot] == null \
					or (weapons[slot].is_secondary() and not takes_secondaries):
				continue
			# Copied once, so the caller's catalogue is never changed under it.
			if not copied:
				all = parts.duplicate()
				copied = true
			all[id] = weapons[slot]
	return all


## Reads the salvage data file (`SalvageRules`, #600). Returns null, after
## printing why, when it is missing or rejected, so the run keeps the built-in
## rules rather than refusing to start.
static func load_salvage_rules(path: String = SALVAGE_FILE) -> SalvageRules:
	var problem: String = "file not found"
	if FileAccess.file_exists(path):
		var rules: SalvageRules = SalvageRules.parse_json(FileAccess.get_file_as_string(path))
		if rules.error == "":
			return rules
		problem = rules.error
	print("Meltdown: salvage rules %s rejected (%s); using the built-in rules" % [path, problem])
	return null


## Reads the co-op scaling file (`CoopScaling`, #2288). A missing or rejected
## file is printed and gives factors of 1.0, so robots are as a single player's.
static func load_coop(path: String = COOP_FILE) -> CoopScaling:
	var problem: String = "file not found"
	if FileAccess.file_exists(path):
		var scaling: CoopScaling = CoopScaling.parse_json(FileAccess.get_file_as_string(path))
		if scaling.error == "":
			return scaling
		problem = scaling.error
	print("Meltdown: co-op scaling %s rejected (%s); robots are not scaled" % [path, problem])
	return CoopScaling.new()
