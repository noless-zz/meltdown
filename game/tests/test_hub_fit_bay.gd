extends RefCounted

## The Fitting Bay's two choices (#1366, #3039, CRF-4, CRF-5, CMB-1, CRW-2,
## ARC-3, ARC-4): fitting and removing by choosing a slot and then an item, a gun
## fitted in one slot offered again for the other of its kind, a module offered
## elsewhere as a move, and the same `HubModel` calls as the flat panel. The pins
## are `test_hub_fit_mounts.gd`'s, what floats round them
## `test_hub_fit_options.gd`'s, the card `test_hub_fitting_view.gd`'s.

const Stations: GDScript = preload("res://tests/test_hub_stations.gd")


## A hub on the fit station whose profile has built every weapon and part it can.
static func _built_hub() -> HubText:
	var hub: HubText = Stations._hub(Stations._rich_profile())
	hub.model.parts = HubPartInfo.load_shipped()  # As the hub wiring sets them, so fits have numbers.
	_build_all(hub)
	hub.choose_station(HubFitBay.STATION)
	return hub


## Has `hub`'s profile build everything the Workbench offers.
static func _build_all(hub: HubText) -> void:
	hub.model.profile.bank({"scrap_alloy": 400, "cell_salts": 400, "circuit_shards": 400, "core_glass": 400})
	var more: bool = true
	while more:
		more = false
		for id: String in hub.model.craftable():
			if hub.model.craft(id) == "":
				more = true


## A weapon the profile has built, or "".
static func _weapon(hub: HubText) -> String:
	for id: String in hub.model.crafted():
		if hub.model.tree.get_upgrade(id).kind == "weapon":
			return id
	return ""


## Selects the row whose action is `want`; false when none is.
static func _select(hub: HubText, want: Dictionary) -> bool:
	hub.move(-1000)
	for i: int in 300:
		if hub.selected() == want:
			return true
		var line: int = hub.selected_line()
		hub.move(1)
		if hub.selected_line() == line:
			return false
	return false


## Chooses `slot` on the ship, then presses the item row doing `want`.
static func _fit(hub: HubText, slot: String, want: Dictionary) -> String:
	if not _select(hub, {"action": HubFitBay.ACTION_SLOT, "slot": slot}):
		return "no row chooses %s: %s" % [slot, hub.lines()]
	hub.press()
	if hub.fit_slot != slot:
		return "pressing %s chose \"%s\"" % [slot, hub.fit_slot]
	if not _select(hub, want):
		return "%s does not offer %s: %s" % [slot, want, hub.lines()]
	return hub.press()


func test_fitting_is_a_slot_then_an_item_through_the_same_model() -> String:
	var hub: HubText = _built_hub()
	var weapon: String = _weapon(hub)
	var direct: HubModel = _built_hub().model
	if weapon == "" or direct.fit("primary[1]", weapon) != "":
		return "no weapon to fit"
	var reason: String = _fit(hub, "primary[1]", {"action": HubText.ACTION_FIT, "slot": "primary[1]", "id": weapon})
	if reason != "":
		return "mounting gave \"%s\"" % reason
	if hub.model.fitting.to_json() != direct.fitting.to_json():
		return "the bay fitted %s, the model's own fit %s" % [hub.model.fitting.to_json(), direct.fitting.to_json()]
	if hub.fit_slot != "" or str(hub.selected().get("slot", "")) != "primary[1]":
		return "after the mount the bay is on \"%s\" with %s selected" % [hub.fit_slot, hub.selected()]
	var drawn: Dictionary = _pin(hub, "primary[1]")
	if drawn.get("item", "") != weapon or not drawn.get("selected", false):
		return "the ship shows primary[1] as %s" % [drawn]
	return ""


func test_removing_goes_back_to_an_empty_mark() -> String:
	var hub: HubText = _built_hub()
	var weapon: String = _weapon(hub)
	hub.model.fit("primary[1]", weapon)
	hub.choose_station(HubFitBay.STATION)
	var reason: String = _fit(hub, "primary[1]", {"action": HubText.ACTION_FIT, "slot": "primary[1]", "id": ""})
	if reason != "" or hub.model.fitting.primary[1] != "":
		return "emptying gave \"%s\", leaving %s" % [reason, hub.model.fitting.primary]
	if _pin(hub, "primary[1]").get("filled", true):
		return "the emptied slot still shows %s" % [_pin(hub, "primary[1]")]
	return ""


func test_a_module_fitted_in_one_slot_is_offered_elsewhere_as_a_move() -> String:
	var hub: HubText = _built_hub()
	hub.model.fit("utility[0]", "look_aim")
	hub.choose_station(HubFitBay.STATION)
	_select(hub, {"action": HubFitBay.ACTION_SLOT, "slot": "utility[1]"})
	hub.press()
	if _select(hub, {"action": HubText.ACTION_FIT, "slot": "utility[1]", "id": "look_aim"}):
		return "a fitted module is offered as a second mount"
	hub.choose_station(HubFitBay.STATION)
	var move: Dictionary = {"action": HubText.ACTION_MOVE, "slot": "utility[1]", "id": "look_aim"}
	var words: HubWords = hub.model.config.words
	var card: Dictionary = HubFitCaption.item_card(hub.model, "utility[1]", move, "")
	if card["status"] != words.row("move_note", {"from": words.slot_name("utility", 0)}):
		return "the card of a move says \"%s\" of where it is now" % card["status"]
	var reason: String = _fit(hub, "utility[1]", move)
	if reason != "" or hub.model.fitting.utility != (["", "look_aim"] as Array[String]):
		return "the move gave \"%s\", leaving %s" % [reason, hub.model.fitting.utility]
	return ""


## Decision record 0022 (#3041): "A same gun can go on both pri".
func test_a_gun_fitted_in_one_slot_is_fitted_again_in_the_other() -> String:
	var hub: HubText = _built_hub()
	var weapon: String = _weapon(hub)
	hub.model.fit("primary[0]", weapon)
	hub.choose_station(HubFitBay.STATION)
	var reason: String = _fit(hub, "primary[1]", {"action": HubText.ACTION_FIT, "slot": "primary[1]", "id": weapon})
	if reason != "" or hub.model.fitting.primary != ([weapon, weapon] as Array[String]):
		return "the second mount gave \"%s\", leaving %s" % [reason, hub.model.fitting.primary]
	return ""


func test_stick_left_steps_back_to_the_ship_on_the_chosen_slot() -> String:
	var hub: HubText = _built_hub()
	if hub.back():
		return "back() on the ship claims to have stepped back"
	_select(hub, {"action": HubFitBay.ACTION_SLOT, "slot": "utility[0]"})
	hub.press()
	if hub.fit_slot != "utility[0]" or not hub.back() or hub.fit_slot != "" \
			or str(hub.selected().get("slot", "")) != "utility[0]":
		return "back from utility[0] left \"%s\" with %s selected" % [hub.fit_slot, hub.selected()]
	return ""


func test_at_most_five_choices_show_and_the_rest_scroll() -> String:
	var hub: HubText = _built_hub()
	_select(hub, {"action": HubFitBay.ACTION_SLOT, "slot": "primary[0]"})
	hub.press()
	var offered: int = 0
	for entry: Dictionary in HubFitBay.rows(hub.model, "primary[0]"):
		offered += 1 if entry["selectable"] else 0
	if offered <= 5:
		return "the profile offers only %d weapons, too few to scroll" % offered
	if hub.rows_shown() > 5:
		return "the item list shows %d rows" % hub.rows_shown()
	for i: int in offered:
		var first: int = hub.first_shown()
		var at: int = hub.selected_line() - 1
		if at < first or at >= first + hub.rows_shown():
			return "item %d is selected but rows %d..%d show" % [i, first, first + hub.rows_shown() - 1]
		hub.move(1)
	return ""


func test_the_highlighted_item_shows_its_before_and_after() -> String:
	var hub: HubText = _built_hub()
	var engine: String = ""
	var changes: Array[Dictionary] = []
	for id: String in hub.model.crafted():
		if engine == "" and hub.model.tree.get_upgrade(id).kind == "engine":
			changes = hub.model.preview({"action": HubText.ACTION_FIT, "slot": "engine", "id": id})
			engine = id if not changes.is_empty() else ""
	var mount: Dictionary = {"action": HubText.ACTION_FIT, "slot": "engine", "id": engine}
	if engine == "" or changes.is_empty():
		return "no engine part changes anything"
	hub.model.config.fit_bars = HubFitBars.new()  # As words; the bars are `test_hub_fit_board.gd`'s (#1385).
	_select(hub, {"action": HubFitBay.ACTION_SLOT, "slot": "engine"})
	hub.press()
	_select(hub, mount)
	var shown: Array[String] = []
	shown.assign(hub.lines().slice(1 + hub.first_shown(), 1 + hub.first_shown() + hub.rows_shown()))
	var want: String = HubSummaryRows.change_text(hub.model.config.words, changes[0])
	if not shown.has(want):
		return "with %s highlighted the screen shows %s, not \"%s\"" % [engine, shown, want]
	if hub.model.fitting.parts["engine"] != "":
		return "highlighting fitted the part"
	return ""


## What the ship shows at the pin of `slot` (`HubFitMounts.drawing`), or {}.
static func _pin(hub: HubText, slot: String) -> Dictionary:
	for each: Dictionary in hub.ship_mounts()["mounts"]:
		if each["slot"] == slot:
			return each
	return {}
