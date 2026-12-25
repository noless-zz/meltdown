extends RefCounted

## What fits the pin chosen at the Fitting Bay, as the hub text names it for the
## ship (#3039, CRF-4, CRF-5, CMB-1, CRW-2, MP-2; the owner: "Fitting is via ship
## it self on the pins able to choose"): one choice per row that fits something,
## one more that empties a filled slot, none before a pin is chosen, pointing at a
## choice selects its row, and the press fits it through the bay's own rows. How
## they float is `test_hub_fit_float.gd`'s.

const Bay: GDScript = preload("res://tests/test_hub_fit_bay.gd")


static func _choose(hub: HubText, slot: String) -> void:
	hub.point_mount(slot)
	hub.press()


static func _keys(hub: HubText) -> Array[String]:
	var keys: Array[String] = []
	for option: Dictionary in hub.fit_options()["options"]:
		keys.append(option["key"])
	return keys


func test_nothing_floats_until_a_pin_is_chosen() -> String:
	var hub: HubText = Bay._built_hub()
	if hub.fit_options()["slot"] != "" or not _keys(hub).is_empty() or hub.point_option("needle_gun") != "":
		return "with no pin chosen: %s" % hub.fit_options()
	_choose(hub, "primary[0]")
	if hub.fit_options()["slot"] != "primary[0]" or _keys(hub).is_empty():
		return "primary[0] chosen on \"%s\": %s" % [hub.fit_slot, hub.fit_options()]
	hub.leave_station()
	return "" if _keys(hub).is_empty() else "away from the bay: %s" % hub.fit_options()


## Every slot: a choice for each built item of its kind and no other.
func test_each_pin_offers_what_is_built_of_its_kind_and_nothing_else() -> String:
	var hub: HubText = Bay._built_hub()
	for slot: Dictionary in hub.model.fit_slots():
		var want: Array[String] = []
		for id: String in hub.model.crafted():
			if hub.model.tree.get_upgrade(id).kind == HubText.FITS[slot["kind"]]:
				want.append(id)
		_choose(hub, slot["slot"])
		if want.is_empty() or _keys(hub) != want or hub.fit_options()["kind"] != slot["kind"]:
			return "%s offers %s, built are %s" % [slot["slot"], hub.fit_options(), want]
		hub.back()
	return ""


func test_a_filled_slot_offers_to_empty_it_and_does() -> String:
	var hub: HubText = Bay._built_hub()
	var weapon: String = Bay._weapon(hub)
	hub.model.fit("primary[1]", weapon)
	hub.choose_station(HubFitBay.STATION)
	_choose(hub, "primary[1]")
	if _keys(hub).has(weapon) or _keys(hub).count(HubFitOptions.EMPTY) != 1:
		return "primary[1] holding %s offers %s" % [weapon, _keys(hub)]
	if hub.point_option(HubFitOptions.EMPTY) != HubFitOptions.EMPTY or hub.press() != "":
		return "the choice that empties the slot was refused"
	return "" if hub.model.fitting.primary[1] == "" else "primary[1] still holds %s" % hub.model.fitting.primary[1]


func test_pointing_at_a_choice_selects_it_and_the_press_fits_it() -> String:
	var hub: HubText = Bay._built_hub()
	_choose(hub, "primary[0]")
	var last: String = _keys(hub)[-1]
	if hub.point_option("no_such_gun") != "" or hub.point_option(last) != last:
		return "pointing at %s picked nothing" % last
	var ringed: Array = (hub.fit_options()["options"] as Array).filter(
		func(option: Dictionary) -> bool: return option["selected"])
	if ringed.size() != 1 or ringed[0]["key"] != last or ringed[0]["name"] != hub.model.tree.get_upgrade(last).display_name:
		return "pointing at %s selected %s" % [last, ringed]
	if hub.press() != "" or hub.model.fitting.primary[0] != last:
		return "the press left primary %s" % [hub.model.fitting.primary]
	return "" if hub.fit_slot == "" else "after the fit %s is still chosen" % hub.fit_slot


## Decision record 0022 (#3041): the same gun for both slots of its kind, never across.
func test_a_gun_in_one_slot_is_offered_for_the_other_of_its_kind_only() -> String:
	var hub: HubText = Bay._built_hub()
	for first: String in ["primary[0]", "secondary[0]"]:
		var other: String = first.replace("[0]", "[1]")
		_choose(hub, first)
		var gun: String = _keys(hub)[0]
		hub.point_option(gun)
		hub.press()
		_choose(hub, other)
		if hub.point_option(gun) != gun or hub.press() != "":
			return "%s in %s is refused in %s" % [gun, first, other]
		if FittingSlots.get_id(hub.model.fitting, first) != gun or FittingSlots.get_id(hub.model.fitting, other) != gun:
			return "%s in both gave %s" % [gun, hub.model.fitting.to_json()]
		var across: String = "secondary[0]" if first.begins_with("primary") else "primary[0]"
		_choose(hub, across)
		if _keys(hub).has(gun):
			return "%s offers %s of the other kind" % [across, gun]
		hub.back()
	return ""
