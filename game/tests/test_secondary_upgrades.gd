extends RefCounted

## Secondary weapons crafted at the Workbench and fitted at the base (#1650,
## part 5 of #1543; CMB-1, CRF-3, CRF-4, CRF-6, ARC-4, MP-2): an upgrade of
## kind `secondary` grants a secondary weapon file, crafting spends its cost,
## it fits only a secondary slot, and a run launched with it fitted starts with
## that weapon and its full ammunition, through the same path as a fitted primary.

const Fixtures: GDScript = preload("res://tests/test_hub_model.gd")
const SECONDARIES: Array[String] = ["breaker_charge", "wisp_seeker"]
const WEAPONS_DIR: String = "res://data/weapons"
const PROFILE_PATH: String = "user://test_secondary_upgrades_profile.json"
const FITTING_PATH: String = "user://test_secondary_upgrades_fitting.json"
const RUN_SEED: int = 12345
## Fixtures written before secondaries could be crafted (#1057, #1093).
const OLD_PROFILE: String = "res://acceptance/fittings/fitted_start_profile.json"
const OLD_FITTING: String = "res://acceptance/fittings/fitted_start_fitting.json"


static func _tree() -> UpgradeTree:
	return UpgradeTree.parse(RunShip.upgrade_texts(UpgradeTree.UPGRADES_DIR))


static func _weapon_texts() -> Dictionary:
	var texts: Dictionary = {}
	for file: String in DirAccess.get_files_at(WEAPONS_DIR):
		if file.ends_with(".json"):
			texts[file.get_basename()] = FileAccess.get_file_as_string(WEAPONS_DIR.path_join(file))
	return texts


static func _upgrade_text(kind: String, grants: String) -> String:
	return JSON.stringify({"id": "test_secondary", "name": "Test Secondary", "branch": "weapons", "kind": kind,
		"tier": 1, "requires": [], "cost": {"scrap_alloy": 1}, "grants": grants})


static func _ship_data() -> Dictionary:
	return JSON.parse_string(FileAccess.get_file_as_string(RunShip.SHIP_FILE))


func test_each_secondary_is_a_shipped_upgrade_granting_its_weapon() -> String:
	var tree: UpgradeTree = _tree()
	if tree.error != "":
		return tree.error
	for id: String in SECONDARIES:
		var upgrade: UpgradeDef = tree.get_upgrade(id)
		if upgrade == null:
			return "no upgrade crafts %s" % id
		if upgrade.kind != "secondary" or upgrade.branch != "weapons" or upgrade.grants != id:
			return "%s is %s/%s granting %s" % [id, upgrade.branch, upgrade.kind, upgrade.grants]
		if upgrade.cost.is_empty() or upgrade.requires.is_empty():
			return "%s costs %s and requires %s" % [id, upgrade.cost, upgrade.requires]
	return tree.check_weapons(_weapon_texts())


func test_a_wrong_kind_is_refused_naming_the_field() -> String:
	var upgrade: UpgradeDef = UpgradeDef.parse_json(_upgrade_text("missile", "breaker_charge"))
	if not upgrade.error.contains("key \"kind\""):
		return "kind missile gave '%s'" % upgrade.error
	return ""


func test_a_wrong_weapon_is_refused_naming_the_field() -> String:
	var weapons: Dictionary = _weapon_texts()
	var cases: Dictionary[String, Array] = {
		"a secondary granting a primary": ["secondary", "pulse_cannon", "a primary weapon"],
		"a weapon granting a secondary": ["weapon", "breaker_charge", "a secondary weapon"],
		"a secondary granting no file": ["secondary", "no_such_weapon", "which has no data"],
	}
	for name: String in cases:
		var case: Array = cases[name]
		var tree: UpgradeTree = UpgradeTree.parse({"test_secondary.json": _upgrade_text(case[0], case[1])})
		if tree.error != "":
			return "%s did not load: %s" % [name, tree.error]
		var problem: String = tree.check_weapons(weapons)
		if not problem.begins_with("test_secondary.json: key \"grants\"") or not problem.contains(case[2]):
			return "%s gave '%s'" % [name, problem]
	return ""


func test_crafting_a_secondary_spends_exactly_its_cost() -> String:
	var tree: UpgradeTree = _tree()
	for id: String in SECONDARIES:
		var upgrade: UpgradeDef = tree.get_upgrade(id)
		var profile: Profile = Fixtures.rich_profile()
		profile.crafted.assign(upgrade.requires)
		var before: Dictionary = profile.banked.duplicate()
		var problem: String = Crafting.craft(profile, tree, id)
		if problem != "":
			return "%s: %s" % [id, problem]
		if not profile.crafted.has(id):
			return "%s was not recorded as crafted" % id
		for component: String in before:
			var spent: int = int(before[component]) - int(profile.banked.get(component, 0))
			if spent != int(upgrade.cost.get(component, 0)):
				return "%s spent %d %s, its cost is %s" % [id, spent, component, upgrade.cost]
	return ""


func test_a_secondary_fits_a_secondary_slot_only() -> String:
	var tree: UpgradeTree = _tree()
	var crafted: Array[String] = ["breaker_charge", "needle_gun", "wide_radar"]
	var cases: Dictionary[String, String] = {
		"secondary[0]=breaker_charge": "",
		"secondary[1]=breaker_charge": "",
		"primary[0]=breaker_charge": "primary[0]: \"breaker_charge\" is a secondary, only a weapon fits a primary slot",
		"utility[0]=breaker_charge": "utility[0]: \"breaker_charge\" is a secondary, only a module fits a utility slot",
		"secondary[0]=needle_gun": "secondary[0]: \"needle_gun\" is a weapon, only a secondary weapon fits a secondary slot",
		"secondary[1]=wide_radar": "secondary[1]: \"wide_radar\" is a module, only a secondary weapon fits a secondary slot",
	}
	for case: String in cases:
		var parts: PackedStringArray = case.split("=")
		var fitting: Fitting = Fitting.new()
		FittingSlots.put(fitting, parts[0], parts[1])
		var reason: String = Fitting.check(fitting, tree, crafted, _ship_data())
		if reason != cases[case]:
			return "%s gave '%s', expected '%s'" % [case, reason, cases[case]]
	return ""


func test_the_hub_fits_a_secondary_and_offers_it_only_in_secondary_slots() -> String:
	var profile: Profile = Profile.new()
	profile.crafted.assign(["slug_thrower", "breaker_charge"])
	var model: HubModel = Fixtures.new_model(profile)
	var built: Array[String] = model.crafted()
	for slot: Dictionary in model.fit_slots():
		var offered: bool = HubFitRows.choices(model, slot, built).any(
			func(row: Dictionary) -> bool: return str(row["action"].get("id", "")) == "breaker_charge")
		if offered != (slot["kind"] == Fitting.SECONDARY):
			return "%s offers breaker_charge: %s" % [slot["slot"], offered]
	var reason: String = model.fit("secondary[0]", "breaker_charge")
	if reason != "" or model.fitting.secondary[0] != "breaker_charge":
		return "fitting secondary[0] gave '%s'" % reason
	if model.launch().get("secondary", []) != ["breaker_charge", ""]:
		return "the launch loadout is %s" % model.launch()
	return ""


func test_the_fitting_bay_draws_the_secondary_with_its_icon() -> String:
	var profile: Profile = Profile.new()
	profile.crafted.assign(["needle_gun", "wisp_seeker"])
	var fitting: Fitting = Fitting.new()
	fitting.secondary = ["", "wisp_seeker"]
	var model: HubModel = Fixtures.new_model(profile, fitting)
	var slot: Dictionary = HubFitBay.slot_of(model, "secondary[1]")
	var icon: Dictionary = HubFitBay.slot_icon(model, slot)
	if icon != {"group": "weapon", "id": "wisp_seeker"}:
		return "secondary 2 draws %s" % icon
	var icons: HubIcons = HubIcons.load_file()
	if icons.error != "" or not icons.has_icon(icon["group"], icon["id"]):
		return "the icon file has no %s: %s" % [icon, icons.error]
	return ""


func test_the_workbench_shows_a_secondary_cost_like_other_nodes() -> String:
	var model: HubModel = Fixtures.new_model(Fixtures.rich_profile())
	model.parts = HubPartInfo.load_shipped()
	for id: String in SECONDARIES:
		var upgrade: UpgradeDef = model.tree.get_upgrade(id)
		var lines: Array[String] = HubCraftRows.texts(HubCraftRows.cost_lines(model, id))
		if lines.size() != upgrade.cost.size():
			return "%s shows cost lines %s for cost %s" % [id, lines, upgrade.cost]
		if HubCraftRows.texts(HubCraftRows.effect_lines(model, id)).is_empty():
			return "%s shows no damage or rate" % id
		if not HubCraftTree.positions(model).has(id):
			return "%s has no node on the tree" % id
	return ""


func test_a_run_launched_with_a_fitted_secondary_has_it_with_full_ammunition() -> String:
	var problem: String = _stores(["slug_thrower", "breaker_charge"], ["", "breaker_charge"])
	if problem != "":
		return problem
	var level_start: LevelStart = LevelStart.new(null)
	level_start.run = RunWiring.new(RUN_SEED, ProfileStore.new(PROFILE_PATH), Callable(), "", false)
	level_start.run.ship.fittings = FittingStore.new(FITTING_PATH)
	level_start.source = level_start.run.level_source()
	var world: Node3D = Node3D.new()
	var session: LocalSession = level_start.session_for(world, level_start.source, null)
	world.free()
	_clean()
	if session == null:
		return "the run level was not built"
	var ship: ShipState = session.sim.ships[0]
	var weapon: WeaponDef = ship.secondary_slots[1]
	if ship.secondary.ids[1] != "breaker_charge" or weapon == null:
		return "secondary slot 2 holds %s" % ship.secondary.ids
	if ship.secondary.ammo[1] != weapon.ammo_max or ship.secondary.ammo[0] != 0:
		return "the secondaries start with %s rounds, expected [0, %d]" % [ship.secondary.ammo, weapon.ammo_max]
	if ship.primary_ids[0] != "pulse_cannon":
		return "the ship file's primary was replaced: %s" % ship.primary_ids
	return ""


func test_profiles_and_fittings_saved_before_secondaries_still_load() -> String:
	var profiles: ProfileStore = ProfileStore.new(OLD_PROFILE)
	var fittings: FittingStore = FittingStore.new(OLD_FITTING)
	var profile: Profile = profiles.load_profile()
	var fitting: Fitting = fittings.load_fitting()
	if profiles.message != "" or fittings.message != "" or profile.crafted.is_empty() or fitting.is_empty():
		return "the old files gave '%s' and '%s'" % [profiles.message, fittings.message]
	var reason: String = Fitting.check(fitting, _tree(), profile.crafted, _ship_data())
	if reason != "":
		return "the old fitting no longer checks: %s" % reason
	return ""


func _stores(crafted: Array[String], secondary: Array[String]) -> String:
	_clean()
	var profile: Profile = Profile.new()
	profile.crafted.assign(crafted)
	var fitting: Fitting = Fitting.new()
	fitting.secondary.assign(secondary)
	var profiles: ProfileStore = ProfileStore.new(PROFILE_PATH)
	var fittings: FittingStore = FittingStore.new(FITTING_PATH)
	if not profiles.save(profile):
		return profiles.message
	if not fittings.save(fitting):
		return fittings.message
	return ""


func _clean() -> void:
	for path: String in [PROFILE_PATH, FITTING_PATH]:
		for each: String in [path, SafeFileWrite.temp_path(path)]:
			if FileAccess.file_exists(each):
				DirAccess.remove_absolute(each)
