extends RefCounted

## The Workbench card's comparison (#1744, follow-up of #1709, CRW-2, CRF-3,
## CRF-4, ARC-4, MP-2): an upgrade's change against what is fitted now and
## against the default ship, in numbers from the part, weapon, module and ship
## files, worked out in `meta/` and only drawn by the card. One upgrade of each
## kind (hull, shield, weapon, secondary, utility) and one equal to what is
## fitted, which shows no change.

const Stations: GDScript = preload("res://tests/test_hub_stations.gd")


static func _model() -> HubModel:
	var model: HubModel = Stations._hub(Profile.new()).model
	model.parts = HubPartInfo.load_shipped()
	return model


## The entry for `key` in `entries`, or {}.
static func _entry(entries: Array, key: String) -> Dictionary:
	for entry: Dictionary in entries:
		if entry["key"] == key:
			return entry
	return {}


## "" when `entries` hold `key` going from `before` to `after` (`had` as given).
static func _is(entries: Array, key: String, before: float, after: float, had: bool = true) -> String:
	var entry: Dictionary = _entry(entries, key)
	if entry.is_empty() or not is_equal_approx(float(entry["before"]), before) \
			or not is_equal_approx(float(entry["after"]), after) or entry["had"] != had:
		return "%s is %s, expected %s to %s (had %s), in %s" % [key, entry, before, after, had, entries]
	return ""


func test_a_hull_part_with_nothing_fitted_says_both_sides_at_once() -> String:
	var model: HubModel = _model()
	var found: Dictionary = HubCardCompare.changes(model, "fused_bulkhead")
	var hull: float = float(model.ship_data["max_hull"])
	for side: String in [HubCardCompare.FITTED, HubCardCompare.DEFAULT]:
		var problem: String = _is(found.get(side, []), "max_hull", hull, hull * 1.4)
		if problem != "":
			return "%s: %s" % [side, problem]
	var lines: Array[String] = HubCardCompare.lines(model, "fused_bulkhead")
	var words: HubWords = model.config.words
	var said: Array[String] = HubCardCompare.said(words, found[HubCardCompare.DEFAULT])
	var both: Array[String] = []
	for each: String in said:
		both.append(words.row("compare_both", {"changes": each}))
	if lines != both or lines.size() != 2:
		return "the lines are %s, expected %s" % [lines, both]
	if not lines[0].contains(words.effect("max_hull", "100 to 140 (+40)")):
		return "the hull line reads \"%s\"" % lines[0]
	return ""


func test_a_shield_is_compared_with_the_fitted_shield_and_the_bare_ship() -> String:
	var model: HubModel = _model()
	model.fitting.parts["shield"] = "lattice_shield"
	var found: Dictionary = HubCardCompare.changes(model, "glass_core_shield")
	var shield: float = float(model.ship_data["max_shield"])
	var recharge: float = float(model.ship_data["shield_recharge"])
	var problem: String = _is(found[HubCardCompare.FITTED], "max_shield", shield * 1.15, shield * 1.4)
	if problem == "":
		problem = _is(found[HubCardCompare.FITTED], "shield_recharge", recharge * 1.3, recharge * 1.2)
	if problem == "":
		problem = _is(found[HubCardCompare.DEFAULT], "max_shield", shield, shield * 1.4)
	if problem == "":
		problem = _is(found[HubCardCompare.DEFAULT], "shield_energy_cost", 1.0, 0.8)
	if problem != "":
		return problem
	var lines: Array[String] = HubCardCompare.lines(model, "glass_core_shield")
	# One number a line, the fitted side first, then the default's, then the next number.
	var words: HubWords = model.config.words
	if lines.size() != 6 or lines[0] != words.row("compare_fitted", {"changes": "Shield 57.5 to 70 (+12.5)"}) \
			or lines[1] != words.row("compare_default", {"changes": "Shield 50 to 70 (+20)"}) \
			or not lines[2].contains("6.5 to 6 (-0.5)"):
		return "the lines are %s" % [lines]
	return ""


func test_a_weapon_is_compared_with_the_weapon_in_its_slot() -> String:
	var model: HubModel = _model()
	var lance: Dictionary = model.parts.weapons["arc_lance"]
	var stock: String = str(model.ship_data["loadout"]["primary"][0])
	var cannon: Dictionary = model.parts.weapons[stock]
	var found: Dictionary = HubCardCompare.changes(model, "arc_lance")
	var problem: String = _is(found[HubCardCompare.FITTED], HubPartInfo.DAMAGE, float(cannon["damage"]),
		float(lance["damage"]))
	if problem == "":
		problem = _is(found[HubCardCompare.DEFAULT], HubPartInfo.RATE, 60.0 / float(cannon["fire_interval_ticks"]),
			60.0 / float(lance["fire_interval_ticks"]))
	if problem != "":
		return problem
	model.fitting.primary[0] = "needle_gun"
	var needle: Dictionary = model.parts.weapons["needle_gun"]
	return _is(HubCardCompare.changes(model, "arc_lance")[HubCardCompare.FITTED], HubPartInfo.DAMAGE,
		float(needle["damage"]), float(lance["damage"]))


func test_a_secondary_against_an_empty_slot_says_it_is_new() -> String:
	var model: HubModel = _model()
	var charge: Dictionary = model.parts.weapons["breaker_charge"]
	var found: Dictionary = HubCardCompare.changes(model, "breaker_charge")
	var problem: String = _is(found[HubCardCompare.DEFAULT], HubPartInfo.DAMAGE, 0.0, float(charge["damage"]), false)
	if problem != "":
		return problem
	var words: HubWords = model.config.words
	var new: String = words.effect(HubPartInfo.DAMAGE, words.row("compare_new", {"after": "80"}))
	var lines: Array[String] = HubCardCompare.lines(model, "breaker_charge")
	if lines.size() != 2 or lines[0] != words.row("compare_both", {"changes": new}):
		return "the lines are %s, expected the first to say \"%s\"" % [lines, new]
	return ""


func test_a_utility_module_is_compared_with_the_fitted_modules() -> String:
	var model: HubModel = _model()
	var radius: float = float(model.parts.modules["mine_scanner"]["scan_radius_m"])
	var found: Dictionary = HubCardCompare.changes(model, "mine_scanner")
	var problem: String = _is(found[HubCardCompare.FITTED], "scan_radius_m", 0.0, radius, false)
	if problem != "":
		return problem
	model.fitting.utility = ["wide_radar"] as Array[String]
	found = HubCardCompare.changes(model, "mine_scanner")
	return _is(found[HubCardCompare.FITTED], "scan_radius_m", 0.0, radius, false)


func test_an_upgrade_equal_to_what_is_fitted_shows_no_change() -> String:
	var model: HubModel = _model()
	var words: HubWords = model.config.words
	var same: String = words.row("compare_fitted", {"changes": words.row("compare_same")})
	var cases: Dictionary = {"glass_core_shield": func() -> void: model.fitting.parts["shield"] = "glass_core_shield",
		"arc_lance": func() -> void: model.fitting.primary[1] = "arc_lance",
		"mine_scanner": func() -> void: model.fitting.utility = ["", "mine_scanner"] as Array[String]}
	for id: String in cases:
		(cases[id] as Callable).call()
		var lines: Array[String] = HubCardCompare.lines(model, id)
		if lines.size() < 2 or lines[0] != same or lines[1].contains(words.row("compare_same")):
			return "%s fitted: the lines are %s, expected \"%s\" then a change from the default" % [id, lines, same]
	return ""


func test_the_caption_carries_the_lines_and_the_card_draws_them() -> String:
	var model: HubModel = _model()
	model.fitting.parts["shield"] = "lattice_shield"
	var caption: Dictionary = HubTreeCaption.of(model, "glass_core_shield")
	if caption.get("compare", []) != HubCardCompare.lines(model, "glass_core_shield"):
		return "the caption's compare is %s" % [caption.get("compare")]
	if HubTreeCaption.of_row([{"text": "Door", "action": {}, "selectable": true}], 0).get("compare", null) != []:
		return "a row that is no node has a comparison"
	var empty: Dictionary = HubCardCompare.changes(model, "no_such_upgrade")
	return "" if empty.is_empty() else "an unknown upgrade compares as %s" % empty


func test_numbers_read_short() -> String:
	var cases: Dictionary = {140.0: "140", 57.5: "57.5", 0.8: "0.8", 0.85: "0.85", 6.6667: "6.67", 12.34: "12.3"}
	for value: float in cases:
		if HubCardCompare.number(value) != cases[value]:
			return "%s reads \"%s\", not \"%s\"" % [value, HubCardCompare.number(value), cases[value]]
	if HubCardCompare.signed(-0.2) != "-0.2" or HubCardCompare.signed(20.0) != "+20":
		return "signed reads %s and %s" % [HubCardCompare.signed(-0.2), HubCardCompare.signed(20.0)]
	return ""
