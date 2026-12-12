extends "res://tests/hub_text_checks.gd"

## The hub text's Fitting Bay (CRW-2, CRF-4, MP-2, #1058, #1336): fitting and
## launching return the model's loadout, a refused or moved mount passes the
## model's result through, and each slot offers only parts of its kind.
## Separate from `test_hub_text.gd`, which keeps the page, row and craft cases,
## so each file stays under the 300-line limit (issue #2123).


func test_fit_then_launch_returns_the_models_loadout() -> String:
	var profile: Profile = Profile.new()
	profile.bank({"scrap_alloy": 20, "cell_salts": 20, "circuit_shards": 20, "core_glass": 20})
	var hub: HubText = _hub(profile)
	for id: String in ["needle_gun", "look_aim"]:
		if hub.model.craft(id) != "":
			return "could not craft %s" % id
	_to_page(hub, HubConfig.FIT)
	if not _select(hub, "id", "needle_gun", HubText.ACTION_FIT) or hub.selected()["slot"] != "primary[0]":
		return "no row fits needle_gun in primary[0]: %s" % [hub.lines()]
	if hub.press() != "":
		return "fitting needle_gun refused"
	if not _select(hub, "id", "look_aim", HubText.ACTION_FIT) or hub.press() != "":
		return "fitting look_aim failed: %s" % [hub.lines()]
	if not _select(hub, "action", HubText.ACTION_LAUNCH) or hub.press() != "":
		return "launch refused"
	var expected: Dictionary = hub.model.launch()
	if hub.launched != expected or hub.launched.get("primary") != ["needle_gun", ""] or hub.launched.get("utility") != ["look_aim"]:
		return "launch gave %s, the model %s" % [hub.launched, expected]
	# The slot row now shows the fitted name, and a strip row empties it again.
	if not _select(hub, "id", "", HubText.ACTION_FIT) or hub.press() != "" or hub.model.fitting.primary[0] != "":
		return "stripping primary[0] failed: %s" % [hub.model.fitting.to_json()]
	return ""


## A mounted weapon is offered for the other primary slot only as a move
## (#1336), so the old refused second mount no longer exists; a refused mount
## still passes the model's reason through.
func test_a_refused_fit_passes_the_reason_through() -> String:
	var profile: Profile = Profile.new()
	profile.crafted.append("needle_gun")
	var hub: HubText = _hub(profile)
	_to_page(hub, HubConfig.FIT)
	if not _select(hub, "id", "needle_gun", HubText.ACTION_FIT) or hub.press() != "":
		return "first fit failed"
	if not _select(hub, "id", "needle_gun", HubText.ACTION_MOVE) or hub.selected()["slot"] != "primary[1]":
		return "no needle_gun move row for primary[1]: %s" % [hub.lines()]
	var expected: Fitting = FittingSlots.copy(hub.model.fitting)
	expected.move("needle_gun", "primary[1]")
	if hub.press() != "" or hub.model.fitting.to_json() != expected.to_json():
		return "the move press left %s" % hub.model.fitting.to_json()
	var direct: String = hub.model.fit("primary[0]", "needle_gun")
	if direct == "" or hub.model.fitting.to_json() != expected.to_json():
		return "a second mount passed the model: \"%s\"" % direct
	return ""

func test_the_fitting_bay_offers_only_parts_of_each_slots_kind() -> String:
	var profile: Profile = Profile.new()
	profile.bank({"scrap_alloy": 20, "cell_salts": 20, "circuit_shards": 20, "core_glass": 20})
	var hub: HubText = _hub(profile)
	for id: String in ["shield_capacitor", "layered_plating"]:
		if hub.model.craft(id) != "":
			return "could not craft %s" % id
	_to_page(hub, HubConfig.FIT)
	var words: HubWords = hub.model.config.words
	var stock: String = words.row("slot_row", {"slot": words.slot_name("shield", 0), "fitted": words.row("slot_stock")})
	if not hub.lines().has(stock) or words.slot_name("engine", 0) != "Engine":
		return "no stock shield row on %s" % [hub.lines()]
	if not _select(hub, "id", "shield_capacitor", HubText.ACTION_FIT) or hub.selected()["slot"] != "shield":
		return "shield_capacitor is not offered for the shield slot: %s" % [hub.selected()]
	if hub.press() != "" or hub.model.fitting.parts["shield"] != "shield_capacitor":
		return "pressing did not fit the shield"
	if not _select(hub, "id", "layered_plating", HubText.ACTION_FIT) or hub.selected()["slot"] != "hull":
		return "layered_plating is not offered for the hull slot: %s" % [hub.selected()]
	# Walk every fit row: each part is offered only for its own slot.
	hub.move(-1000)
	for i: int in 200:
		var picked: Dictionary = hub.selected()
		if picked.get("action") == HubText.ACTION_FIT and picked["id"] != "":
			var kind: String = hub.model.tree.get_upgrade(picked["id"]).kind
			if Fitting.PART_KEYS.has(kind) and picked["slot"] != kind:
				return "%s offered for %s" % [picked["id"], picked["slot"]]
		var before: int = hub.selected_line()
		hub.move(1)
		if hub.selected_line() == before:
			break
	return ""
