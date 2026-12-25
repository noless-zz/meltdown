extends RefCounted

## The dialog over the pins of the cradle ship (#3089, CRF-4, CRF-5, CMB-1,
## CRW-2, ARC-3, MP-2; the owner: "Fitting still has a screen and no a dialog
## over the pin with the replacement module and comperisance between them"): no
## screen stands at the Fitting Bay, chosen or in use; the dialog says the pin
## picked and, with it chosen, what is fitted beside its replacement; it stands
## over its pin with what fits under it, in the view of the bay's place; every word reads from there and keeps to the plate; and
## stick left or B goes back to the pins before it leaves. What it says is
## `test_hub_fit_compare.gd`'s.

const Stations: GDScript = preload("res://tests/test_hub_stations.gd")
const Bay: GDScript = preload("res://tests/test_hub_fit_bay.gd")
const Sight: GDScript = preload("res://tests/test_hub_fit_bay_sight.gd")
const VIEW_FILES: Array[String] = ["res://xr/hub_fit_dialog.gd", "res://xr/hub_fit_dialog_lay.gd", "res://xr/hub_fit_float.gd"]
const SLOT: String = "primary[0]"


static func _on_the_bay() -> Array:
	var hub: HubText = Bay._built_hub()
	hub.leave_station()
	var stations: HubStations = Stations._open(hub)
	Stations._use(stations, HubFitBay.STATION)
	return [hub, stations]


## The bay's eye in the room's space.
static func _eye(stations: HubStations) -> Vector3:
	var mounts: HubShipMounts = HubShipMounts.of(stations.room())
	return HubScreenMeasure.in_space_of(mounts, stations.room()) * (mounts.bay_eye as Vector3)


func test_no_screen_stands_at_the_bay_chosen_or_in_use() -> String:
	var hub: HubText = Bay._built_hub()
	hub.leave_station()
	var stations: HubStations = Stations._open(hub)
	var station: Node = stations.room().get_node("Station_%s" % HubFitBay.STATION)
	var result: String = ""
	if stations.screen(HubFitBay.STATION) != null or not station.find_children("*", "MeshInstance3D", true, false).is_empty():
		result = "a screen or console stands at the ship"
	elif stations.highlighted_id() == HubFitBay.STATION or stations.dialog().visible or stations.framed(HubFitBay.STATION):
		result = "the dialog shows before the bay is chosen"
	Stations._use(stations, HubFitBay.STATION)
	if result == "" and not stations.dialog().visible:
		result = "no dialog shows with the bay in use"
	Stations._tap(stations, HubStickRepeat.LEAVE)
	if result == "" and (stations.highlighted_id() != HubFitBay.STATION or not stations.framed(HubFitBay.STATION) \
			or stations.dialog().texts()[0] != "Fitting"):
		result = "left, the chosen bay is not named: %s" % [stations.dialog().texts()]
	Stations._tap(stations, DevMenuModel.RIGHT)
	if result == "" and stations.dialog().visible:
		result = "the dialog still shows with %s highlighted" % stations.highlighted_id()
	Stations._free(stations)
	return result


func test_it_says_the_pin_picked_then_what_is_fitted_beside_its_replacement() -> String:
	var opened: Array = _on_the_bay()
	var hub: HubText = opened[0]
	var stations: HubStations = opened[1]
	hub.point_mount(SLOT)
	stations.redraw()
	var held: String = hub.model.parts.weapon_name(HubFitBay.slot_of(hub.model, SLOT)["part"])
	var result: String = ""
	var picked: Array[String] = stations.texts()
	if held == "" or picked.slice(0, 2) != ["Primary 1", held] or stations.dialog().slot != SLOT:
		result = "with %s picked the dialog says %s" % [SLOT, picked]
	Stations._tap(stations, DevMenuModel.CONFIRM)
	for i: int in 3:
		var id: String = str(hub.selected().get("id", ""))
		var shown: Array[String] = stations.texts()
		if result == "" and (id == "" or shown.slice(0, 3) != ["Primary 1", held, hub.model.tree.get_upgrade(id).display_name]):
			result = "on %s the dialog says %s" % [hub.selected(), shown]
		elif result == "" and (stations.dialog().lay.marked.size() != 2 or not shown.has("Damage")):
			result = "%s is compared by %s, marked %s" % [id, shown, stations.dialog().lay.marked]
		Stations._tap(stations, DevMenuModel.DOWN)
	Stations._free(stations)
	return result


func test_the_buttons_are_the_templates_for_both_hands_and_back_alone_where_a_does_nothing() -> String:
	var opened: Array = _on_the_bay()
	var stations: HubStations = opened[1]
	var template: Dictionary = HubStationTemplate.load_file()
	var screen: Dictionary = HubScreenLook.load_file()
	var result: String = ""
	for hand: String in [AimHand.RIGHT, AimHand.LEFT]:
		HubFitDialog.draw_in(stations, "Fitting", "", hand, screen, template)
		var last: String = stations.dialog().texts()[-1]
		if result == "" and last != "%s   %s" % [HubStationCues.confirm_words(template, hand), template["cue_back_text"]]:
			result = "%s-handed the dialog's foot says \"%s\"" % [hand, last]
	HubFitDialog.draw_in(stations, "Fitting", "No such part", AimHand.RIGHT, screen, template)
	if result == "" and not stations.dialog().texts().has("No such part"):
		result = "a refusal is not said: %s" % [stations.dialog().texts()]
	Stations._free(stations)
	return result


## For every slot, picked and then chosen, with every item: the words read and
## keep to the plate, and the plate stands over the pin and clear of the pins
## and choices shown, not far above the eye. The ship is `test_hub_fit_bay_sight.gd`'s.
func test_at_every_pin_the_dialog_stands_over_it_and_reads() -> String:
	var opened: Array = Sight._at_the_bay()
	var room: HubRoom = opened[0]
	var stations: HubStations = opened[1]
	var hub: HubText = stations.hub as HubText
	Bay._build_all(hub)
	hub.move(0)
	stations.redraw()
	var problem: String = ""
	for slot: Dictionary in hub.model.fit_slots():
		hub.point_mount(slot["slot"])
		stations.redraw()
		problem = _stands(stations, slot["slot"])
		Stations._tap(stations, DevMenuModel.CONFIRM)
		for option: Dictionary in hub.fit_options()["options"]:
			if problem != "":
				break
			hub.point_option(option["key"])
			stations.redraw()
			problem = _stands(stations, slot["slot"])
		if problem != "":
			break
		hub.back()
		stations.redraw()
	room.free()
	return problem


## What is wrong with the dialog drawn over `slot` now, or "".
static func _stands(stations: HubStations, slot: String) -> String:
	var room: HubRoom = stations.room()
	var mounts: HubShipMounts = HubShipMounts.of(room)
	var dialog: HubFitDialog = stations.dialog()
	var where: String = "%s, %s" % [slot, dialog.texts()]
	var found: String = dialog.problem(room, HubScreenLook.load_file())
	if found == "":
		found = dialog.lay.problem()
	if found != "":
		return "%s: %s" % [where, found]
	var eye: Vector3 = _eye(stations)
	var corners: PackedVector3Array = Sight._plate(stations, room)
	var top: float = -90.0
	var foot: float = 90.0
	for corner: Vector3 in corners:
		var pitch: float = rad_to_deg(asin((corner - eye).normalized().y))
		top = maxf(top, pitch)
		foot = minf(foot, pitch)
	var pin: Vector3 = mounts.place(slot, room) - eye
	if dialog.slot != slot or not dialog.visible or foot < rad_to_deg(asin(pin.normalized().y)):
		return "%s: the dialog's foot is at %.1f degrees, not over the pin" % [where, foot]
	if top > 40.0:
		return "%s: the dialog's top is at %.1f degrees" % [where, top]
	for other: String in mounts.marks:
		if mounts.marks[other].visible and Sight._behind(eye, mounts.place(other, room), corners):
			return "%s: the dialog hides %s's pin" % [where, other]
	var choices: HubFitFloat = HubFitFloat.of(room)
	for key: String in choices.spots:
		if choices.visible and Sight._behind(eye, eye + (choices.at(key, room) - eye) * 4.0, corners):
			return "%s: the dialog stands over the choice %s" % [where, key]
	return ""


func test_a_pin_the_dialog_would_hide_lifts_it() -> String:
	var pin: Vector3 = Vector3(0.0, -0.4, -2.5)
	var size: Vector2 = Vector2(0.4, 0.2)
	var alone: float = HubFitDialog.place(pin, [] as Array[Vector3], 0.1, Vector3.ZERO, size, 1.0).origin.y
	var beside: float = HubFitDialog.place(pin, [Vector3(2.0, -0.1, -2.5)] as Array[Vector3], 0.1, Vector3.ZERO, size, 1.0).origin.y
	var over: float = HubFitDialog.place(pin, [Vector3(0.1, 0.0, -2.5)] as Array[Vector3], 0.1, Vector3.ZERO, size, 1.0).origin.y
	if not is_equal_approx(alone, beside) or over <= alone + 0.05:
		return "the dialog stands %.2f high alone, %.2f with a pin beside it, %.2f with one behind it" % [alone, beside, over]
	return ""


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
		if result == "" and (stations.in_use != "" or stations.dialog().texts().has("Primary 2")):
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
