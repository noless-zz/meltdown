extends RefCounted

## The Fitting Bay's picture filling its screen (#1555, CRW-2, GFX-2, ARC-3,
## ARC-4, MP-2): the drawing's share of the face against the look file, the
## caption against the icon it describes, words on the selected slot only, an
## empty slot as a socket with no word, the icons' size from the seat, the
## bay as before on rows that are no slot, and the same hub text results as a
## bare one given the same presses.

const Stations: GDScript = preload("res://tests/test_hub_stations.gd")
const View: GDScript = preload("res://tests/test_hub_fitting_view.gd")
const Bay: GDScript = preload("res://tests/test_hub_fit_bay.gd")
const CHECK: GDScript = preload("res://acceptance/checks/fitting_look_check.gd")
const FACE: Vector2 = Vector2(0.344, 0.224)
const XR_FILES: Array[String] = ["res://xr/hub_fitting_picture.gd", "res://xr/hub_fitting_fill.gd",
	"res://xr/hub_fitting_caption.gd", "res://xr/hub_fitting_look.gd"]


## Each slot of the bay in turn with the stick, calling `each(hub, stations, view, picture)`
## until it returns a problem.
static func _on_each_slot(each: Callable) -> String:
	var opened: Array = View._on_the_bay()
	var hub: HubText = opened[0]
	var stations: HubStations = opened[1]
	stations.advance(HubStations.SETTLE_SECONDS)
	var view: HubFittingView = stations.view(HubFitBay.STATION)
	var result: String = ""
	var seen: int = 0
	for i: int in hub.model.fit_slots().size():
		if view.selected_slot == "":
			break
		seen += 1
		result = each.call(hub, stations, view, HubFittingPicture.of(view))
		if result != "":
			result = "%s: %s" % [view.selected_slot, result]
			break
		Stations._tap(stations, DevMenuModel.DOWN)
	if result == "" and seen != hub.model.fit_slots().size():
		result = "the stick reached %d of %d slots" % [seen, hub.model.fit_slots().size()]
	Stations._free(stations)
	return result


func test_the_ship_covers_the_look_files_share_on_every_slot() -> String:
	return _on_each_slot(func(_hub: HubText, _stations: HubStations, view: HubFittingView, picture: HubFittingPicture) -> String:
		if picture == null:
			return "the view has no picture"
		if picture.problem() != "":
			return picture.problem()
		var whole: Rect2 = Rect2(-FACE * 0.5, FACE)
		if not whole.encloses(picture.planned["picture"]):
			return "the drawing %s runs off the face" % [picture.planned["picture"]]
		if view.ship.scale.x <= 1.0 or view.ship.scale.y <= 1.0:
			return "the ship is drawn at %s of the hub file's size" % [view.ship.scale]
		return "")


func test_a_share_below_the_look_files_least_is_a_problem() -> String:
	var opened: Array = View._on_the_bay()
	var stations: HubStations = opened[1]
	var hub: HubText = opened[0]
	var view: HubFittingView = stations.view(HubFitBay.STATION)
	var tight: Dictionary = HubFittingLook.load_file().duplicate()
	tight["side_margin_m"] = 0.09
	var small: HubFittingPicture = HubFittingPicture.new(HubScreenLook.load_file(), 1, tight)
	small.fit(view, hub.drawing(), FACE)
	var result: String = ""
	if not small.problem().contains("covers"):
		result = "with wide margins the picture said \"%s\" at share %.2f" % [small.problem(), small.picture_share]
	small.free()
	Stations._free(stations)
	return result


func test_a_caption_taller_than_its_icon_is_a_problem() -> String:
	var opened: Array = View._on_the_bay()
	var stations: HubStations = opened[1]
	var hub: HubText = opened[0]
	var view: HubFittingView = stations.view(HubFitBay.STATION)
	var tiny: Dictionary = HubFittingLook.load_file().duplicate()
	tiny["slot_icon_m"] = 0.015
	var small: HubFittingPicture = HubFittingPicture.new(HubScreenLook.load_file(), 1, tiny)
	small.fit(view, hub.drawing(), FACE)
	var result: String = ""
	if not small.problem().contains("taller"):
		result = "with 15 mm icons the picture said \"%s\"" % small.problem()
	small.free()
	Stations._free(stations)
	return result


func test_only_the_selected_slot_has_words_and_the_rows_give_way() -> String:
	return _on_each_slot(func(hub: HubText, stations: HubStations, view: HubFittingView, picture: HubFittingPicture) -> String:
		var words: Dictionary = HubFitCaption.of(hub.model, view.selected_slot)
		var named: String = words["name"] if words["name"] != "" else words["slot_name"]
		var problem: String = CHECK.screen_problem(stations, view, named)
		if problem != "":
			return problem
		var lines: Array[String] = picture.caption.lines()
		if lines.size() > 2 or (lines.size() == 2) != (not (words["numbers"] as Array).is_empty()):
			return "the caption reads %s for %s" % [lines, words]
		var plate: Rect2 = picture.caption.plate()
		if not (picture.planned["box"] as Rect2).grow(0.0001).encloses(plate):
			return "the caption %s leaves the face's box" % [plate]
		var ring: Rect2 = HubFittingFill.around(picture.planned["slots"][view.selected_slot], picture.icon_m * HubFittingView.SELECTED_RING)
		if plate.intersects(ring):
			return "the caption lies over its own slot"
		return "")


func test_an_empty_slot_is_a_socket_without_the_word() -> String:
	var empty_word: String = HubConfig.load_shipped().words.row("slot_empty")
	return _on_each_slot(func(hub: HubText, stations: HubStations, view: HubFittingView, picture: HubFittingPicture) -> String:
		var slot: Dictionary = HubFitBay.slot_of(hub.model, view.selected_slot)
		var drawn: HubIcon = view.slot_nodes[view.selected_slot].get_child(0) as HubIcon
		if HubFitBay.slot_icon(hub.model, slot).is_empty() and (drawn == null or drawn.part_count() != 1):
			return "an empty slot draws %s, not one ring" % [drawn]
		for line: String in stations.texts() + picture.caption.lines():
			if line.to_lower().contains(empty_word.to_lower()):
				return "\"%s\" is written for the slot" % line
		return "")


func test_a_weapon_caption_gives_its_name_and_a_number() -> String:
	var opened: Array = View._on_the_bay()
	var hub: HubText = opened[0]
	var stations: HubStations = opened[1]
	var weapon: String = Bay._weapon(hub)
	Stations._press(stations, hub, {"action": HubText.ACTION_FIT, "slot": "primary[1]", "id": weapon})
	var picture: HubFittingPicture = HubFittingPicture.of(stations.view(HubFitBay.STATION))
	var lines: Array[String] = picture.caption.lines()
	var words: Dictionary = HubFitCaption.of(hub.model, "primary[1]")
	var result: String = ""
	if hub.model.fitting.primary[1] != weapon or not picture.filled:
		result = "%s was not mounted through the picture: %s" % [weapon, hub.model.fitting.primary]
	elif lines.size() != 2 or lines[0] != hub.model.tree.get_upgrade(weapon).display_name \
			or not lines[1].begins_with(str(words["numbers"][0])):
		result = "the caption reads %s for %s" % [lines, words]
	elif lines[1].split(str(HubFittingLook.load_file()["number_join"])).size() > int(HubFittingLook.load_file()["max_numbers"]):
		result = "the caption gives more numbers than the look file allows: %s" % [lines]
	Stations._free(stations)
	return result


func test_slot_icons_are_large_enough_from_the_seat() -> String:
	var opened: Array = View._on_the_bay()
	var stations: HubStations = opened[1]
	stations.advance(HubStations.SETTLE_SECONDS)
	var view: HubFittingView = stations.view(HubFitBay.STATION)
	var seen: Dictionary = CHECK.icon_view(view, stations.get_parent())
	var picture: HubFittingPicture = HubFittingPicture.of(view)
	var result: String = ""
	if float(seen["deg"]) < float(seen["min_deg"]):
		result = "a slot icon is %.2f° from the seat, the look file asks %.2f°" % [seen["deg"], seen["min_deg"]]
	elif picture.icon_m <= float(hub_slot_size()):
		result = "the filled picture draws icons at %.3f m, the hub file's size is %.3f m" % [picture.icon_m, hub_slot_size()]
	Stations._free(stations)
	return result


static func hub_slot_size() -> float:
	return HubConfig.load_shipped().fit_layout.slot_size_m


func test_the_selected_ring_is_in_front_of_the_hull() -> String:
	return _on_each_slot(func(_hub: HubText, _stations: HubStations, view: HubFittingView, _picture: HubFittingPicture) -> String:
		var ring: Node3D = view.slot_nodes[view.selected_slot].get_node_or_null(HubFittingPicture.RING_NAME) as Node3D
		if ring == null:
			return "the selected slot has no ring"
		var depth: float = HubScreenMeasure.in_space_of(ring, view).origin.z
		if depth <= HubFittingView.HULL_Z_M or depth >= HubFittingView.ICON_Z_M:
			return "the ring is %.4f m out; the hull is at %.4f m and the icon at %.4f m" % [
				depth, HubFittingView.HULL_Z_M, HubFittingView.ICON_Z_M]
		return "")


func test_a_row_that_is_no_slot_and_the_item_list_keep_the_bay_as_it_was() -> String:
	var opened: Array = View._on_the_bay()
	var hub: HubText = opened[0]
	var stations: HubStations = opened[1]
	var view: HubFittingView = stations.view(HubFitBay.STATION)
	var picture: HubFittingPicture = HubFittingPicture.of(view)
	var result: String = ""
	Stations._press(stations, hub, {"action": HubFitBay.ACTION_SLOT, "slot": "primary[0]"})
	if picture.filled or picture.caption.visible or stations.texts().size() < 2:
		result = "choosing an item kept the picture: filled %s, screen %s" % [picture.filled, stations.texts()]
	Stations._tap(stations, DevMenuModel.LEFT)
	if result == "" and (not picture.filled or stations.texts().size() != 1):
		result = "back on the ship the picture is not filled: %s" % [stations.texts()]
	for i: int in 40:
		if str(hub.selected().get("slot", "")) == "" and view.selected_slot == "":
			break
		Stations._tap(stations, DevMenuModel.DOWN)
	if result == "" and (picture.filled or picture.caption.visible or stations.texts().size() < 2):
		result = "on a row that is no slot the picture stayed: filled %s, screen %s" % [picture.filled, stations.texts()]
	if result == "" and view.ship.visible and view.ship.scale != Vector3.ONE:
		result = "the ship kept the picture's scale %s beside the rows" % [view.ship.scale]
	Stations._free(stations)
	return result


func test_the_picture_changes_nothing_the_hub_text_does() -> String:
	var opened: Array = View._on_the_bay()
	var drawn: HubText = opened[0]
	var stations: HubStations = opened[1]
	var bare: HubText = Bay._built_hub()
	var weapon: String = Bay._weapon(bare)
	var presses: Array[String] = [DevMenuModel.DOWN, DevMenuModel.DOWN, DevMenuModel.UP, DevMenuModel.CONFIRM,
		DevMenuModel.DOWN, DevMenuModel.CONFIRM, DevMenuModel.DOWN, DevMenuModel.DOWN, DevMenuModel.DOWN,
		DevMenuModel.CONFIRM, DevMenuModel.LEFT, DevMenuModel.DOWN, DevMenuModel.DOWN, DevMenuModel.DOWN,
		DevMenuModel.DOWN, DevMenuModel.DOWN, DevMenuModel.DOWN, DevMenuModel.DOWN, DevMenuModel.DOWN,
		DevMenuModel.UP, DevMenuModel.CONFIRM, DevMenuModel.CONFIRM]
	var problem: String = ""
	for action: String in presses:
		Stations._tap(stations, action)
		match action:
			DevMenuModel.DOWN:
				bare.move(1)
			DevMenuModel.UP:
				bare.move(-1)
			DevMenuModel.CONFIRM:
				bare.press()
			DevMenuModel.LEFT:
				bare.back()
		if drawn.lines() != bare.lines() or drawn.selected() != bare.selected() or drawn.fit_slot != bare.fit_slot \
				or drawn.selected_line() != bare.selected_line() \
				or drawn.model.fitting.to_json() != bare.model.fitting.to_json():
			problem = "after %s the drawn bay is on %s (line %d, slot \"%s\"), the bare hub text on %s (line %d, slot \"%s\")" % [
				action, drawn.selected(), drawn.selected_line(), drawn.fit_slot, bare.selected(), bare.selected_line(), bare.fit_slot]
			break
	if problem == "" and drawn.model.fitting.is_empty():
		problem = "the presses fitted nothing (weapon %s), so the comparison proved little" % weapon
	Stations._free(stations)
	return problem


func test_the_aim_still_picks_every_slot_on_the_filled_ship() -> String:
	var opened: Array = View._on_the_bay()
	var hub: HubText = opened[0]
	var stations: HubStations = opened[1]
	stations.advance(HubStations.SETTLE_SECONDS)
	var room: Node = stations.get_parent()
	var view: HubFittingView = stations.view(HubFitBay.STATION)
	var result: String = ""
	for slot: Dictionary in hub.model.fit_slots():
		var spot: Transform3D = HubScreenMeasure.in_space_of(view.slot_nodes[slot["slot"]], room)
		var facing: Vector3 = spot.basis.z.normalized()
		var picked: String = stations.point(spot.origin + facing * 0.6, -facing)
		if picked != slot["slot"] or view.selected_slot != slot["slot"]:
			result = "aiming at %s picked \"%s\" and ringed \"%s\"" % [slot["slot"], picked, view.selected_slot]
			break
	Stations._free(stations)
	return result


func test_the_look_file_is_read_and_a_bad_one_is_named() -> String:
	var shipped: Dictionary = HubFittingLook.parse(FileAccess.get_file_as_string(HubFittingLook.DEFAULT_FILE))
	if shipped.has("error"):
		return "the shipped look: %s" % shipped["error"]
	if shipped != HubFittingLook.FALLBACK:
		return "the built-in look differs from the shipped file: %s" % [shipped]
	var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(HubFittingLook.DEFAULT_FILE))
	for case: Array in [["min_picture_share", 1.5, "within"], ["max_numbers", 1.5, "whole"], ["slot_icon_m", true, "number"],
			["number_join", 3, "text"], ["nope", 1, "unknown key"]]:
		var bad: Dictionary = data.duplicate()
		bad[case[0]] = case[1]
		var read: Dictionary = HubFittingLook.parse(JSON.stringify(bad))
		if not str(read.get("error", "")).contains(case[2]):
			return "%s = %s gave %s" % [case[0], case[1], read]
	var short: Dictionary = data.duplicate()
	short.erase("max_stretch")
	if not str(HubFittingLook.parse(JSON.stringify(short)).get("error", "")).contains("missing"):
		return "a file without max_stretch was read"
	return ""


func test_the_fill_keeps_the_ships_stretch_within_the_look_files() -> String:
	var look: Dictionary = HubFittingLook.load_file().duplicate()
	var drawing: Dictionary = {"outline": [Vector2(-0.1, -0.01), Vector2(0.1, -0.01), Vector2(0.1, 0.01), Vector2(-0.1, 0.01)],
		"slots": [{"slot": "a", "at": Vector2.ZERO, "selected": true}]}
	var planned: Dictionary = HubFittingFill.plan(drawing, FACE, look)
	var scale: Vector2 = planned["scale"]
	if scale.y > scale.x * float(look["max_stretch"]) + 0.0001:
		return "a thin ship is stretched %s, more than %s" % [scale, look["max_stretch"]]
	if not is_equal_approx(HubFittingFill.area(drawing["outline"]), 0.004):
		return "a 0.2 by 0.02 m outline has area %s" % HubFittingFill.area(drawing["outline"])
	return ""


func test_the_picture_files_write_nothing_and_read_no_comfort() -> String:
	for path: String in XR_FILES:
		var source: String = FileAccess.get_file_as_string(path)
		if source.split("\n").size() > 300:
			return "%s has more than 300 lines" % path
		for banned: String in ["Profile", "Fitting.", "ComfortSettings", "Input.", "HubModel"]:
			if source.find(banned) >= 0:
				return "%s names %s" % [path, banned]
	return ""
