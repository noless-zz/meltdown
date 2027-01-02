extends RefCounted

## A crafted weapon is worth its components only when it beats the weapon the
## tree asks for first in something (#3246, SLV-2, CRF-3, CRF-6). Every weapon
## and upgrade file is read, so a new gun cannot bring that back. Then what the
## Drift Mortar is for: a slow, broad shell that ends in one hit what the Slug
## Thrower needs two for (CMB-1).

const Crafted: GDScript = preload("res://tests/test_crafted_weapons.gd")
const Stations: GDScript = preload("res://tests/test_hub_stations.gd")
const ROBOTS_DIR: String = "res://data/robots"
const MORTAR: String = "drift_mortar"
const SLUG: String = "slug_thrower"
const WEAPON_KINDS: Array[String] = ["weapon", "secondary"]
## Metres ahead of the ship a robot stands in the shooting tests.
const RANGE_M: float = 20.0


## What `weapon` is judged by, each higher being better: damage a second, damage
## for its energy, damage of a shot, speed. A gun that uses no energy pays in
## rounds instead, so nothing beats it for energy.
static func _worth(weapon: WeaponDef) -> Dictionary[String, float]:
	return {
		"damage a second": weapon.damage * ShipState.TICK_RATE / float(weapon.fire_interval_ticks),
		"damage for its energy": weapon.damage / weapon.energy_cost if weapon.energy_cost > 0.0 else INF,
		"damage of a shot": weapon.damage,
		"speed": weapon.projectile_speed,
	}


## Whether `weapon` is as good as `before` or worse in every number.
static func _is_beaten(weapon: WeaponDef, before: WeaponDef) -> bool:
	var has: Dictionary[String, float] = _worth(weapon)
	var had: Dictionary[String, float] = _worth(before)
	return has.keys().all(func(number: String) -> bool: return has[number] <= had[number])


## The Drift Mortar as it was before #3246.
static func _old_mortar() -> WeaponDef:
	var old: WeaponDef = WeaponDef.new()
	old.fire_interval_ticks = 30
	old.projectile_speed = 35.0
	old.lifetime = 6.0
	old.damage = 20.0
	old.energy_cost = 4.5
	return old


## The shipped robot types, made to stand still, so a shot meets them where they
## were put.
static func _robots() -> Array[RobotDef]:
	var robots: Array[RobotDef] = []
	for file: String in DirAccess.get_files_at(ROBOTS_DIR):
		if file.ends_with(".json"):
			var robot: RobotDef = RobotDef.parse_json(FileAccess.get_file_as_string(ROBOTS_DIR.path_join(file)))
			robot.max_speed = 0.0
			robot.acceleration = 0.0
			robots.append(robot)
	return robots


## The robot, `beside` metres off the line of fire, after one shot of `weapon`.
static func _shot_at(robot: RobotDef, weapon: WeaponDef, beside: float = 0.0) -> RobotState:
	var sim: Sim = Sim.new(5, 1)
	sim.ships[0].primary_slots[0] = weapon
	sim.spawn_robot(robot, Vector3(beside, 0.0, -RANGE_M), Basis.IDENTITY)
	# Kept here, because the sim takes a destroyed robot off its list.
	var target: RobotState = sim.robots[0]
	for tick: int in ceili(RANGE_M / weapon.projectile_speed * ShipState.TICK_RATE) + 1:
		var inputs: Array[ShipInput] = [ShipInput.new(Vector3i.ZERO, Vector3i.ZERO, false, false, tick == 0)]
		sim.step(inputs)
	return target


func test_no_crafted_weapon_is_beaten_by_the_one_it_needs() -> String:
	var tree: UpgradeTree = Crafted._tree()
	if tree.error != "":
		return tree.error
	var compared: int = 0
	for upgrade: UpgradeDef in tree.upgrades:
		if not WEAPON_KINDS.has(upgrade.kind):
			continue
		for id: String in upgrade.requires:
			var before: UpgradeDef = tree.get_upgrade(id)
			if not WEAPON_KINDS.has(before.kind):
				continue
			compared += 1
			if _is_beaten(Crafted._weapon(upgrade.grants), Crafted._weapon(before.grants)):
				return "%s is as good as %s or worse in every number" % [upgrade.id, id]
	return "" if compared >= 5 else "only %d weapons were compared" % compared


func test_the_old_mortar_is_caught() -> String:
	return "" if _is_beaten(_old_mortar(), Crafted._weapon(SLUG)) else "the old numbers pass"


func test_one_shell_ends_what_takes_the_slug_thrower_two() -> String:
	var mortar: WeaponDef = Crafted._weapon(MORTAR)
	var slug: WeaponDef = Crafted._weapon(SLUG)
	var gained: Array[String] = []
	for robot: RobotDef in _robots():
		var by_shell: bool = not _shot_at(robot, mortar).is_alive()
		var by_slug: bool = not _shot_at(robot, slug).is_alive()
		if by_slug and not by_shell:
			return "%s falls to one slug and not to one shell" % robot.id
		if by_shell and not by_slug:
			gained.append(robot.id)
	return "" if gained.size() >= 2 else "one shell ends only %s that one slug does not" % [gained]


## A slow shell is easy to step out of, so it is broad: it still meets a robot
## that a slug on the same line passes.
func test_the_shell_is_broad_enough_for_a_near_miss() -> String:
	for robot: RobotDef in _robots():
		var beside: float = robot.radius + 0.3
		if _shot_at(robot, Crafted._weapon(SLUG), beside).hull != robot.hull:
			return "a slug %.1f m from %s's centre hit it" % [beside, robot.id]
		if _shot_at(robot, Crafted._weapon(MORTAR), beside).hull == robot.hull:
			return "a shell %.1f m from %s's centre passed it" % [beside, robot.id]
	return ""


## Its character (#1102): no primary has a slower shot or one that lives longer.
func test_it_stays_the_slowest_and_longest_lived() -> String:
	var mortar: WeaponDef = Crafted._weapon(MORTAR)
	for file: String in DirAccess.get_files_at(Crafted.WEAPONS_DIR):
		var id: String = file.get_basename()
		if not file.ends_with(".json") or id == MORTAR:
			continue
		var other: WeaponDef = Crafted._weapon(id)
		if not other.is_secondary() and (other.projectile_speed <= mortar.projectile_speed
				or other.lifetime >= mortar.lifetime):
			return "%s flies as slowly or lives as long" % id
	return ""


## The Workbench's card reads the weapon files: against a fitted Slug Thrower it
## says the heavier and broader shell and the slower fire.
func test_the_card_shows_the_change() -> String:
	var hub: HubText = Stations._hub(Stations._rich_profile())
	hub.model.parts = HubPartInfo.load_shipped()
	hub.model.ship_data[ShipTuning.LOADOUT_KEY]["primary"] = [SLUG, ""]
	var shown: Dictionary = {}
	for entry: Dictionary in HubCardCompare.changes(hub.model, MORTAR)[HubCardCompare.FITTED]:
		shown[entry["key"]] = [entry["before"], entry["after"]]
	var expected: Dictionary = {"damage": [30.0, 50.0], "shot_radius": [0.0, 0.4], "rate": [1.5, 1.0]}
	return "" if shown == expected else "the card says %s, expected %s" % [shown, expected]
