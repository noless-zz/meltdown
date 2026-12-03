extends RefCounted

## The Fitting Bay's item list and the Parts Locker on the one station
## template (#1669, part 2 of playtest #1641, CRW-2, CRF-4, ARC-4, DEV-1,
## decision record 0012): with a list on the template the station screen's
## rows wrap at the template's picture side, from the drawing's data with no
## branch for a station; the rows, their icons and the drawing under them keep
## to that side; the highlighted item's card stands in the card box (the bay:
## what it does, the slot it takes, what is fitted now; the Locker: the
## component's name and count, where it comes from, what spends it); every
## selectable thing meets the template's `min_target_deg`; and a bare hub text
## and the drawn station get the same presses.

const Stations: GDScript = preload("res://tests/test_hub_stations.gd")
const Bay: GDScript = preload("res://tests/test_hub_fit_bay.gd")
const SLOT: String = "primary[0]"


## The bay on the built hub with slot `SLOT` chosen and the first item that
## mounts something highlighted: [hub, stations].
static func _on_the_list() -> Array:
	var hub: HubText = Bay._built_hub()
	hub.leave_station()
	var stations: HubStations = Stations._open(hub)
	Stations._use(stations, HubFitBay.STATION)
	Stations._press(stations, hub, {"action": HubFitBay.ACTION_SLOT, "slot": SLOT})
	for i: int in 20:
		if str(hub.selected().get("id", "")) != "":
			break
		Stations._tap(stations, DevMenuModel.DOWN)
	return [hub, stations]


## The Workbench on the built hub switched to its Parts Locker, on its first
## component: [hub, stations].
static func _in_the_locker() -> Array:
	var hub: HubText = Bay._built_hub()
	hub.leave_station()
	var stations: HubStations = Stations._open(hub)
	Stations._use(stations, HubLocker.STATION)
	Stations._press(stations, hub, HubLocker.switch_row(hub.model, HubLocker.TREE)["action"])
	Stations._tap(stations, DevMenuModel.DOWN)
	return [hub, stations]


func test_the_rows_wrap_at_the_picture_side_from_the_drawings_data() -> String:
	var screen: HubStationScreen = HubStationScreen.new(HubPanelLook.load_file(), 1)
	var template: Dictionary = HubStationTemplate.load_file()
	var rows: Array[String] = ["A row long enough to wrap on the narrower picture side of the face", "Short"]
	var result: String = ""
	var face: Vector2 = HubStationList.lay_rows(screen, {"on_template": true}, template)
	screen.show_rows("Title", rows, 0, "", "")
	if face != HubStationTemplate.picture_size(template, screen.face_size()):
		result = "a list on the template draws on %s" % face
	elif _lines(HubListMeasure.rows(screen)[0]) < 2:
		result = "the long row did not wrap at the picture side"
	else:
		for label: Label3D in HubListMeasure.rows(screen):
			var reach: Vector2 = HubListMeasure._reach(label, screen)
			if reach.x < float(template["picture_left_m"]) - 0.0005 or reach.y > float(template["picture_right_m"]) + 0.0005:
				result = "\"%s\" reaches %s" % [label.text, reach]
	var narrower: Dictionary = template.duplicate()
	narrower["picture_right_m"] = 0.0
	HubStationList.lay_rows(screen, {"on_template": true}, narrower)
	if result == "" and absf(screen.row_span().y) > 0.0001:
		result = "a narrower picture side in the data left the rows at %s" % screen.row_span()
	HubStationList.lay_rows(screen, {"kind": "tree"}, template)
	var whole: float = screen.face_size().x * 0.5 - HubStationScreen.MARGIN_M
	if result == "" and screen.row_span() != Vector2(-whole, whole):
		result = "a drawing off the template left the rows at %s" % screen.row_span()
	screen.free()
	return result


## The lines `label` takes in its wrap width.
static func _lines(label: Label3D) -> int:
	var font: Font = ThemeDB.fallback_font
	var size: Vector2 = font.get_multiline_string_size(label.text, HORIZONTAL_ALIGNMENT_LEFT, label.width, label.font_size,
		-1, TextServer.BREAK_MANDATORY | TextServer.BREAK_WORD_BOUND)
	return roundi(size.y / font.get_height(label.font_size))


func test_the_fitting_item_list_keeps_to_the_picture_side_with_the_items_card() -> String:
	var opened: Array = _on_the_list()
	var hub: HubText = opened[0]
	var stations: HubStations = opened[1]
	var view: HubFittingView = stations.view(HubFitBay.STATION)
	var words: HubWords = hub.model.config.words
	var result: String = HubListMeasure.problem(stations.screen(HubFitBay.STATION), view, HubStationTemplate.load_file())
	var card: HubItemCardView = HubStationList.card_of(view)
	var id: String = str(hub.selected().get("id", ""))
	if result == "" and (id == "" or view.row_icons.is_empty()):
		result = "the list highlights \"%s\" with %d row icons" % [id, view.row_icons.size()]
	if result == "":
		var shown: Array[String] = card.words()
		var held: String = HubFitRows.fitted(hub.model, HubFitBay.slot_of(hub.model, SLOT))
		if shown[0] != hub.model.tree.get_upgrade(id).display_name \
				or not shown.has(words.row("card_slot", {"slot": words.slot_name("primary", 0)})) \
				or not shown.has(words.row("card_fitted", {"fitted": held})):
			result = "the card of %s reads %s" % [id, shown]
	if result == "":
		var before: String = card.words()[0]
		Stations._tap(stations, DevMenuModel.DOWN)
		if card.words()[0] == before and str(hub.selected().get("id", "")) != id:
			result = "the card still reads %s on %s" % [before, hub.selected()]
	Stations._tap(stations, DevMenuModel.LEFT)
	if result == "" and (view.position.x != 0.0 or card.visible or not view.ship.visible):
		result = "back on the ship the view stands at %.3f with the list card %s" % [view.position.x, card.visible]
	Stations._free(stations)
	return result


func test_the_parts_locker_keeps_to_the_picture_side_with_the_components_card() -> String:
	var opened: Array = _in_the_locker()
	var hub: HubText = opened[0]
	var stations: HubStations = opened[1]
	var view: HubTreeView = stations.tree_view(HubLocker.STATION)
	var result: String = HubListMeasure.problem(stations.screen(HubLocker.STATION), view, HubStationTemplate.load_file())
	var chosen: String = view.board.selected_item
	if result == "" and (not chosen.begins_with(HubLocker.ITEM_PREFIX) or view.board.items.is_empty()):
		result = "the Locker draws %s with %s selected" % [view.board.items.keys(), chosen]
	if result == "":
		var id: String = chosen.trim_prefix(HubLocker.ITEM_PREFIX)
		var count: int = hub.model.profile.banked.get(id, 0)
		var name: String = hub.model.store().filter(func(kind: Dictionary) -> bool: return kind["id"] == id)[0]["name"]
		var wanted: Array[String] = [hub.model.config.words.row("store_row", {"name": name, "count": count}),
			HubLocker.from_line(hub.model, id), HubLocker.spent_line(hub.model, id)]
		var shown: Array[String] = HubStationList.card_of(view).words()
		if shown != wanted:
			result = "the card of %s reads %s, not %s" % [id, shown, wanted]
		elif stations.texts().has(HubLocker.from_line(hub.model, id)):
			result = "the screen says \"%s\" under the row as well as on the card" % HubLocker.from_line(hub.model, id)
	Stations._free(stations)
	return result


func test_every_selectable_thing_on_both_lists_meets_the_least_target_angle() -> String:
	var wanted: float = HubStationTemplate.load_file()["min_target_deg"]
	var result: String = ""
	for opened: Array in [_on_the_list(), _in_the_locker()]:
		var stations: HubStations = opened[1]
		var id: String = stations.in_use
		stations.advance(HubStations.SETTLE_SECONDS)
		var view: Node3D = stations.view(id) if id == HubFitBay.STATION else stations.tree_view(id)
		var least: float = HubListMeasure.least_target_deg(stations.screen(id), view, stations.get_parent())
		if result == "" and (least < wanted or least == INF):
			result = "on %s the smallest selectable thing reads %.2f°, the template asks %.2f°" % [id, least, wanted]
		Stations._free(stations)
	return result


## Scripts of presses for each station. On the bay: a slot, its items, back
## to the ship, the slot again and a mount. On the Workbench: its pages flipped
## to the Locker and back (#1771), and A on what they select. Stick left
## otherwise only steps back inside the bay, where the bare hub text has the
## same step (`HubText.back`).
const PRESSES: Dictionary[String, Array] = {
	"fit": [DevMenuModel.CONFIRM, DevMenuModel.DOWN, DevMenuModel.UP, DevMenuModel.LEFT, DevMenuModel.CONFIRM,
		DevMenuModel.DOWN, DevMenuModel.CONFIRM, DevMenuModel.DOWN, DevMenuModel.CONFIRM, DevMenuModel.DOWN],
	"craft": [DevMenuModel.RIGHT, DevMenuModel.RIGHT, DevMenuModel.CONFIRM, DevMenuModel.RIGHT, DevMenuModel.RIGHT,
		DevMenuModel.RIGHT, DevMenuModel.CONFIRM, DevMenuModel.LEFT, DevMenuModel.CONFIRM, DevMenuModel.DOWN],
}


## Presses `action` on a hub text with no stations, as `HubStations.update`
## turns it into hub text calls inside a station.
static func _bare(hub: HubText, action: String) -> String:
	if hub.flips_pages() and HubPanel.PAGE_STEPS.has(action):
		hub.flip(HubPanel.PAGE_STEPS[action])
		return ""
	if hub.flips_pages() and HubPanel.ROW_STEPS.has(action):
		return ""  # The Workbench's up and down select nothing (#1771).
	match action:
		DevMenuModel.DOWN:
			hub.move(1)
		DevMenuModel.UP:
			hub.move(-1)
		DevMenuModel.LEFT:
			hub.back()  # Scripted only inside the bay, where it steps back; a miss shows in the lines.
		DevMenuModel.CONFIRM:
			return hub.press()
	return ""


func test_a_bare_hub_text_and_the_drawn_station_get_the_same_presses() -> String:
	var bare: HubText = Bay._built_hub()
	var drawn: HubText = Bay._built_hub()
	drawn.leave_station()
	var stations: HubStations = Stations._open(drawn)
	var result: String = ""
	for station: String in [HubFitBay.STATION, HubLocker.STATION]:
		for i: int in 3:  # Out of the last station, wherever its list was left.
			if stations.in_use != "":
				Stations._tap(stations, DevMenuModel.LEFT)
		bare.choose_station(station)
		Stations._use(stations, station)
		var script: Array = PRESSES[station]
		for i: int in script.size():
			var said: String = _bare(bare, script[i])
			var got: Dictionary = Stations._tap(stations, script[i])
			var reason: String = str(got.get("reason", ""))
			if bare.lines() != drawn.lines() or bare.selected() != drawn.selected() or said != reason \
					or bare.drawing().get("card", {}) != drawn.drawing().get("card", {}):
				result = "on %s press %d (%s): bare %s \"%s\", drawn %s \"%s\"" % [station, i, script[i], bare.selected(), said,
					drawn.selected(), reason]
				break
		if result != "":
			break
	if result == "" and (bare.model.profile.to_json() != drawn.model.profile.to_json()
			or bare.model.fitting.to_json() != drawn.model.fitting.to_json()):
		result = "the same presses left a different profile or fitting"
	Stations._free(stations)
	return result


func test_an_items_card_says_what_it_does_the_slot_and_what_is_fitted() -> String:
	var hub: HubText = Bay._built_hub()
	var weapon: String = Bay._weapon(hub)
	var words: HubWords = hub.model.config.words
	var card: Dictionary = HubFitCaption.item_card(hub.model, SLOT, {"action": HubText.ACTION_FIT, "slot": SLOT, "id": weapon}, "")
	var upgrade: UpgradeDef = hub.model.tree.get_upgrade(weapon)
	if card.is_empty() or card["name"] != upgrade.display_name or (card["numbers"] as Array).is_empty() \
			or card["needs_text"] != words.row("card_slot", {"slot": words.slot_name("primary", 0)}) \
			or card["have_text"] != words.row("card_fitted", {"fitted": HubFitRows.fitted(hub.model, HubFitBay.slot_of(hub.model, SLOT))}):
		return "the card of %s reads %s" % [weapon, card]
	var clear: Dictionary = HubFitCaption.item_card(hub.model, SLOT, {"action": HubText.ACTION_FIT, "slot": SLOT, "id": ""}, "Empty it")
	if clear.get("name", "") != "Empty it" or not (clear.get("numbers", [1]) as Array).is_empty():
		return "the emptying row's card reads %s" % clear
	if not HubFitCaption.item_card(hub.model, SLOT, {}, "Primary 1").is_empty() \
			or not HubFitCaption.item_card(hub.model, "no_slot", {"action": HubText.ACTION_FIT, "id": weapon}, "").is_empty():
		return "a header row or an unknown slot has a card"
	return ""


func test_a_components_card_says_its_count_where_it_comes_from_and_what_spends_it() -> String:
	var hub: HubText = Bay._built_hub()
	var kind: Dictionary = HubLocker.kinds(hub.model)[0]
	var id: String = str(kind["id"])
	var card: Dictionary = HubLocker.card(hub.model, id)
	var words: HubWords = hub.model.config.words
	if card.get("name", "") != words.row("store_row", {"name": kind["name"], "count": kind["count"]}) \
			or card.get("needs_text", "") != HubLocker.from_line(hub.model, id) or not (card["costs"] as Array).is_empty():
		return "the card of %s reads %s" % [id, card]
	var spenders: Array[String] = HubLocker.spenders(hub.model, id)
	var spent: String = card["have_text"]
	if spenders.is_empty() != (spent == words.row("store_unused")):
		return "%s is spent by %s, its card says \"%s\"" % [id, spenders, spent]
	if not spenders.is_empty() and not spent.contains(HubCraftRows.upgrade_name(hub.model, spenders[0])):
		return "the card says \"%s\", the first spender is %s" % [spent, spenders[0]]
	if not HubLocker.card(hub.model, "not_a_component").is_empty():
		return "a kind the bank does not hold has a card"
	return ""
