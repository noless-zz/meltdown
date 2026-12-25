extends RefCounted

## The Fitting Bay's card beside the ship (#1366, #3039, CRF-4, CRW-2, ARC-3,
## MP-2): no console stands there and no card shows until the bay is chosen or in
## use; while a pin is picked the card says that pin and the ship's numbers, once
## one is chosen the item and what it would change, never a list; and stick left
## or B goes back to the pins before it leaves the station.

const Stations: GDScript = preload("res://tests/test_hub_stations.gd")
const Bay: GDScript = preload("res://tests/test_hub_fit_bay.gd")
const VIEW_FILES: Array[String] = ["res://xr/hub_fitting_view.gd", "res://xr/hub_fit_float.gd"]


static func _on_the_bay() -> Array:
	var hub: HubText = Bay._built_hub()
	hub.leave_station()
	var stations: HubStations = Stations._open(hub)
	Stations._use(stations, HubFitBay.STATION)
	return [hub, stations]


## The words on the bay's card, the name first; [] while none shows.
static func _card_words(stations: HubStations) -> Array[String]:
	var card: HubItemCardView = HubStationList.card_of(stations.view(HubFitBay.STATION))
	var none: Array[String] = []
	return card.words() if card != null and card.visible else none


func test_no_console_stands_at_the_ship_and_no_card_shows_until_it_is_used() -> String:
	var hub: HubText = Bay._built_hub()
	hub.leave_station()
	var stations: HubStations = Stations._open(hub)
	var station: Node = stations.get_parent().get_node("Station_%s" % HubFitBay.STATION)
	var screen: HubStationScreen = stations.screen(HubFitBay.STATION)
	var result: String = ""
	if station.has_node("Pedestal") or station.get_node("Screen") is MeshInstance3D:
		result = "a console still stands at the ship"
	elif stations.highlighted_id() == HubFitBay.STATION or screen.visible:
		result = "the card shows before the bay is chosen"
	Stations._use(stations, HubFitBay.STATION)
	if result == "" and not screen.visible:
		result = "the card is hidden while the bay is in use"
	Stations._tap(stations, HubStickRepeat.LEAVE)
	if result == "" and (stations.highlighted_id() != HubFitBay.STATION or not screen.visible or not screen.framed()):
		result = "left, the bay is highlighted without its card"
	Stations._tap(stations, DevMenuModel.RIGHT)
	if result == "" and screen.visible:
		result = "the card still shows with %s highlighted" % stations.highlighted_id()
	Stations._free(stations)
	return result


func test_picking_a_pin_the_card_says_it_beside_the_ships_numbers() -> String:
	var opened: Array = _on_the_bay()
	var hub: HubText = opened[0]
	var stations: HubStations = opened[1]
	var view: HubFittingView = stations.view(HubFitBay.STATION)
	var named: String = HubFitCaption.card(hub.model, str(hub.selected()["slot"]))["name"]
	var result: String = ""
	if view == null or not view.visible or not view.board.visible or view.board.fills.is_empty():
		result = "the card shows no bars"
	elif _card_words(stations).is_empty() or _card_words(stations)[0] != named:
		result = "the card says %s, the pin is %s" % [_card_words(stations), named]
	elif stations.texts().size() != 1:
		result = "a list is written beside the ship: %s" % [stations.texts()]
	Stations._free(stations)
	return result


func test_with_a_pin_chosen_the_card_says_the_item_and_no_list() -> String:
	var opened: Array = _on_the_bay()
	var hub: HubText = opened[0]
	var stations: HubStations = opened[1]
	Stations._press(stations, hub, {"action": HubFitBay.ACTION_SLOT, "slot": "primary[0]"})
	var result: String = ""
	if hub.fit_slot != "primary[0]":
		result = "after choosing primary[0] the bay is on \"%s\"" % hub.fit_slot
	for i: int in 3:
		var id: String = str(hub.selected().get("id", ""))
		if result == "" and (id == "" or _card_words(stations).is_empty() \
				or _card_words(stations)[0] != hub.model.tree.get_upgrade(id).display_name):
			result = "on %s the card says %s" % [hub.selected(), _card_words(stations)]
		elif result == "" and stations.texts().size() != 1:
			result = "a list is written beside the ship: %s" % [stations.texts()]
		Stations._tap(stations, DevMenuModel.DOWN)
	Stations._free(stations)
	return result


func test_stick_left_or_b_goes_back_to_the_pins_then_leaves() -> String:
	var result: String = ""
	for back: String in [DevMenuModel.LEFT, HubStickRepeat.LEAVE]:
		var opened: Array = _on_the_bay()
		var hub: HubText = opened[0]
		var stations: HubStations = opened[1]
		Stations._press(stations, hub, {"action": HubFitBay.ACTION_SLOT, "slot": "primary[1]"})
		Stations._tap(stations, back)
		if result == "" and (stations.in_use != HubFitBay.STATION or hub.fit_slot != "" \
				or str(hub.selected().get("slot", "")) != "primary[1]"):
			result = "the first %s left \"%s\" in use on \"%s\"" % [back, stations.in_use, hub.fit_slot]
		Stations._tap(stations, back)
		if result == "" and (stations.in_use != "" or stations.view(HubFitBay.STATION).visible):
			result = "the second %s stayed in the station" % back
		Stations._free(stations)
	return result


func test_the_views_write_nothing_and_read_no_comfort() -> String:
	for path: String in VIEW_FILES:
		var source: String = FileAccess.get_file_as_string(path)
		for banned: String in ["Profile", "Fitting.", "ComfortSettings", "Input.", "HubModel"]:
			if source.find(banned) >= 0:
				return "%s names %s" % [path, banned]
	return ""
