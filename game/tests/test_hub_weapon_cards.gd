extends RefCounted

## What a weapon's card says of a light and of a broad shell (#3304, CRF-3,
## CRF-4, CRW-2, CMB-5, ARC-4): a weapon that does no damage has no damage line
## and says how long it burns; one whose shot has a size says so; both are
## compared with what is fitted, and damage given up for a light is a loss. Held
## for every weapon file there is, at the Workbench and over the Fitting Bay's
## pins, in the numbers and on the cards as drawn.

const Stations: GDScript = preload("res://tests/test_hub_stations.gd")
const Fit: GDScript = preload("res://tests/test_hub_card_fit.gd")
const Bay: GDScript = preload("res://tests/test_hub_fit_bay.gd")
const LIGHT: String = "light_seconds"
const SIZE: String = "shot_radius"


static func _model() -> HubModel:
	var model: HubModel = Stations._hub(Profile.new()).model
	model.parts = HubPartInfo.load_shipped()
	return model


## Every upgrade that goes into a slot of `kind`, and "" for none.
static func _of_kind(model: HubModel, kind: String) -> Array[String]:
	var out: Array[String] = [""]
	for upgrade: UpgradeDef in model.tree.upgrades:
		if HubCardCompare.WEAPON_SLOTS.get(upgrade.kind, "") == kind:
			out.append(upgrade.id)
	return out


static func _fitted(model: HubModel, kind: String, id: String) -> void:
	if kind == Fitting.PRIMARY:
		model.fitting.primary[0] = id
	else:
		model.fitting.secondary[0] = id


## The row labelled as number `key` is in `rows` (`HubFitCompare.drawing`), or {}.
static func _row(words: HubWords, rows: Array, key: String) -> Dictionary:
	for row: Dictionary in rows:
		if row["label"] == words.effect_label(key):
			return row
	return {}


func test_every_weapon_says_the_numbers_its_file_has_and_no_zero() -> String:
	var model: HubModel = _model()
	var lights: int = 0
	var broad: int = 0
	for id: String in model.parts.weapons:
		var file: Dictionary = model.parts.weapons[id]
		var said: Dictionary[String, float] = {}
		for entry: Dictionary in model.parts.weapon_effects(id):
			said[entry["key"]] = entry["value"]
			if is_zero_approx(entry["value"]) or model.config.words.effect(entry["key"], "1") == "":
				return "%s says %s, a zero or a number without words" % [id, entry]
		for key: String in [HubPartInfo.DAMAGE, LIGHT, SIZE]:
			if not is_equal_approx(float(file.get(key, 0.0)), said.get(key, 0.0)):
				return "%s has %s %s in its file and says %s" % [id, key, file.get(key), said]
		lights += int(said.has(LIGHT))
		broad += int(said.has(SIZE))
		if not said.has(LIGHT) and not said.has(SIZE) and said.keys() != [HubPartInfo.DAMAGE, HubPartInfo.RATE]:
			return "%s, a plain gun, says %s" % [id, said]
	return "" if lights > 0 and broad > 0 else "%d lights and %d broad shots were read" % [lights, broad]


func test_the_words_are_plain_and_name_the_unit() -> String:
	var model: HubModel = _model()
	var dart: Array = HubTreeCaption.of(model, "lumen_dart")["numbers"]
	var mortar: Array = HubTreeCaption.of(model, "drift_mortar")["numbers"]
	if dart != ["Light 30 s", "1.3 shots/s"]:
		return "the Lumen Dart says %s" % [dart]
	return "" if mortar == ["Damage 50", "Shot size 0.4 m", "1 shots/s"] else "the Drift Mortar says %s" % [mortar]


func test_the_workbench_compares_both_numbers_gained_and_lost() -> String:
	var model: HubModel = _model()
	model.fitting.secondary[0] = "wisp_seeker"
	var dart: Array[String] = HubCardCompare.said(model.config.words, HubCardCompare.changes(model, "lumen_dart")[HubCardCompare.FITTED])
	if dart.slice(0, 2) != ["Damage 18 to 0 (-18)", "Light 0 to 30 (+30) s"]:
		return "the Dart over the Wisp Seeker says %s" % [dart]
	model.fitting.secondary[0] = "lumen_dart"
	var wisp: Array[String] = HubCardCompare.said(model.config.words, HubCardCompare.changes(model, "wisp_seeker")[HubCardCompare.FITTED])
	if wisp.slice(0, 2) != ["Damage 0 to 18 (+18)", "Light 30 to 0 (-30) s"]:
		return "the Wisp Seeker over the Dart says %s" % [wisp]
	model.fitting.primary[0] = "drift_mortar"
	var coil: Array[String] = HubCardCompare.said(model.config.words, HubCardCompare.changes(model, "ember_coil")[HubCardCompare.FITTED])
	return "" if coil.has("Shot size 0.4 to 0 (-0.4) m") else "the Ember Coil over the Mortar says %s" % [coil]


func test_over_an_empty_slot_a_light_gains_its_burn_and_no_damage() -> String:
	var model: HubModel = _model()
	var lines: Array[String] = HubCardCompare.lines(model, "lumen_dart")
	var words: HubWords = model.config.words
	if lines.is_empty() or lines[0] != words.row("compare_both", {"changes": "Light none to 30 s"}):
		return "the Dart over nothing says %s" % [lines]
	return "" if not "\n".join(lines).contains(words.effect_label(HubPartInfo.DAMAGE)) else "a light says damage: %s" % [lines]


## Every weapon over every other and over an empty slot, on the Workbench's card.
func test_no_workbench_card_marks_a_zero_as_a_gain() -> String:
	var model: HubModel = _model()
	var compared: int = 0
	for kind: String in HubCardCompare.WEAPON_SLOTS.values():
		for held: String in _of_kind(model, kind):
			_fitted(model, kind, held)
			for id: String in _of_kind(model, kind).slice(1):
				var found: Dictionary = HubCardCompare.changes(model, id)
				for entry: Dictionary in found[HubCardCompare.FITTED] + found[HubCardCompare.DEFAULT]:
					compared += 1
					if is_zero_approx(entry["after"]) and (not entry["had"] or float(entry["before"]) <= 0.0):
						return "%s over \"%s\" gains a zero: %s" % [id, held, entry]
	return "" if compared > 0 else "no weapon was compared"


## The same over the pins: a zero is a loss, and what is gained is not zero.
func test_no_dialog_over_a_pin_marks_a_zero_as_a_gain() -> String:
	var model: HubModel = Bay._built_hub().model
	var words: HubWords = model.config.words
	var compared: int = 0
	for kind: String in HubCardCompare.WEAPON_SLOTS.values():
		var slot: String = "%s[0]" % kind
		for held: String in _of_kind(model, kind):
			_fitted(model, kind, held)
			for id: String in _of_kind(model, kind):
				if id == held:
					continue
				for row: Dictionary in HubFitCompare._swap(model, HubFitBay.slot_of(model, slot), {"action": HubText.ACTION_FIT, "id": id})["rows"]:
					compared += 1
					if str(row["next"]).get_slice(" ", 0) == "0" and row["better"] != -1:
						return "%s over \"%s\" has the row %s" % [id, held, row]
	if compared == 0:
		return "no weapon was compared"
	_fitted(model, Fitting.SECONDARY, "wisp_seeker")
	var rows: Array = HubFitCompare._swap(model, HubFitBay.slot_of(model, "secondary[0]"), {"action": HubText.ACTION_FIT, "id": "lumen_dart"})["rows"]
	var damage: Dictionary = _row(words, rows, HubPartInfo.DAMAGE)
	var light: Dictionary = _row(words, rows, LIGHT)
	if damage.get("next", "") != "0 (-18)" or damage["better"] != -1 or light.get("now", "") != "0" \
			or light["next"] != "30 (+30)" or light["better"] != 1:
		return "the Dart over the Wisp Seeker is compared as %s" % [rows]
	return ""


func test_every_dialog_over_a_gun_pin_keeps_its_words_on_the_plate() -> String:
	var model: HubModel = Bay._built_hub().model
	var lay: HubFitDialogLay = HubFitDialogLay.new(HubScreenLook.load_file(), 1)
	var result: String = ""
	for kind: String in HubCardCompare.WEAPON_SLOTS.values():
		for held: String in _of_kind(model, kind):
			_fitted(model, kind, held)
			for id: String in _of_kind(model, kind):
				var drawing: Dictionary = HubFitCompare._swap(model, HubFitBay.slot_of(model, "%s[0]" % kind), {"action": HubText.ACTION_FIT, "id": id})
				lay.show_drawing(drawing, "")
				var problem: String = lay.problem()
				if result == "" and (problem != "" or (drawing["rows"] as Array).size() > HubFitDialogLay.MOST_ROWS):
					result = "%s over \"%s\": %s %s" % [id, held, problem, drawing["rows"]]
	lay.free()
	return result


## Every weapon's card as drawn, over every other, keeps inside its box: with
## everything built and, when the costs take most of the room, with nothing
## held. There too the Dart says how long it burns.
func test_every_weapons_card_fits_over_every_other() -> String:
	var problems: Array[String] = []
	for hub: HubText in [Fit._full_hub(), Fit._bare_hub()] as Array[HubText]:
		var bare: bool = hub.model.crafted().is_empty()
		var stations: HubStations = Stations._open(hub)
		Stations._use(stations, HubCraftTree.STATION)
		for kind: String in HubCardCompare.WEAPON_SLOTS.values():
			for held: String in _of_kind(hub.model, kind):
				_fitted(hub.model, kind, held)
				for id: String in _of_kind(hub.model, kind).slice(1):
					HubStationSelect.point_at(stations, id)
					stations.redraw()
					Fit._measure(stations, "%s over \"%s\"" % [id, held], problems)
					var card: HubItemCardView = stations.tree_view(HubCraftTree.STATION).picture.card
					var said: String = "\n".join(card.words())
					if not said.contains(hub.model.tree.get_upgrade(id).display_name):
						problems.append("pointing at %s shows the card %s" % [id, card.words()])
					elif id == "lumen_dart" and not said.contains("Light"):
						problems.append("over \"%s\" the Dart's card hides its light: %s" % [held, card.words()])
					elif id == "drift_mortar" and not bare and not said.contains("Shot size"):
						problems.append("over \"%s\" the Mortar's card hides its size: %s" % [held, card.words()])
		Stations._free(stations)
	return "" if problems.is_empty() else problems[0]
