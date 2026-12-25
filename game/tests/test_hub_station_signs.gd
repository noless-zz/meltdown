extends RefCounted

## The station name signs over an open panel (#1713, CRW-2, GFX-2, ARC-3):
## while any station is in use no other station's sign is drawn over its
## panel (the signs hide; every word on the other stations' screens keeps its
## depth test), the open station is named once, by its panel, and the signs
## come back when the pilot chooses again or the base closes.

const Stations: GDScript = preload("res://tests/test_hub_stations.gd")
const Bay: GDScript = preload("res://tests/test_hub_fit_bay.gd")


static func _opened() -> HubStations:
	var hub: HubText = Bay._built_hub()
	hub.leave_station()
	return Stations._open(hub)


func test_every_station_has_a_sign_shown_while_choosing() -> String:
	var stations: HubStations = _opened()
	var result: String = ""
	for id: String in stations.ids:
		var sign: Label3D = stations.signs.sign_of(id)
		if sign == null:
			result = "station %s has no name sign" % id
		elif not sign.visible:
			result = "the sign over %s is hidden while choosing" % id
		if result != "":
			break
	if result == "" and stations.ids.size() != Stations.ORDER.size():
		result = "the room has %d stations, not %d" % [stations.ids.size(), Stations.ORDER.size()]
	Stations._free(stations)
	return result


func test_no_other_sign_draws_over_an_open_station() -> String:
	var stations: HubStations = _opened()
	var result: String = ""
	for id: String in stations.ids:
		Stations._use(stations, id)
		if stations.in_use != id:
			result = "station %s did not come into use" % id
			break
		for other: String in stations.ids:
			if other == id:
				continue
			var sign: Label3D = stations.signs.sign_of(other)
			if sign.is_visible_in_tree() and sign.no_depth_test:
				result = "with %s open, the sign over %s draws through it" % [id, other]
			for found: Node in stations.front(other).find_children("*", "Label3D", true, false):
				if result == "" and (found as Label3D).no_depth_test:
					result = "with %s open, %s on %s's screen draws through it" % [id, found.name, other]
			if result == "" and sign.visible:
				result = "with %s open, the sign over %s is still shown" % [id, other]
		if result != "":
			break
	Stations._free(stations)
	return result


func test_the_open_station_is_named_once() -> String:
	var stations: HubStations = _opened()
	var result: String = ""
	for id: String in stations.ids:
		Stations._use(stations, id)
		if stations.signs.sign_of(id).visible:
			result = "the sign over %s shows while its panel, which names it, is open" % id
			break
		if id != HubFitBay.STATION and not stations.texts().has(stations._labels[id]):  # The bay's dialog names the pin (#3089).
			result = "the open panel of %s does not say its name: %s" % [id, stations.texts()]
			break
	Stations._free(stations)
	return result


func test_the_signs_come_back_when_choosing_and_after_closing() -> String:
	var stations: HubStations = _opened()
	var result: String = ""
	Stations._use(stations, HubBoard.CREW_STATION)
	Stations._tap(stations, DevMenuModel.LEFT)  # Back to choosing.
	for id: String in stations.ids:
		if stations.in_use != "" or not stations.signs.sign_of(id).visible:
			result = "back to choosing, the sign over %s stays hidden" % id
			break
	Stations._use(stations, "craft")
	stations.close()
	for id: String in stations.ids:
		if result == "" and not stations.signs.sign_of(id).visible:
			result = "after closing, the sign over %s stays hidden" % id
	Stations._free(stations)
	return result


## The face is inset from the screen's box; a screen come forward leaves its
## box behind, so a sheet of the face's colour closes that strip, or the
## stations behind show their words between the face and the frame.
func test_a_screen_come_forward_has_no_strip_round_its_face() -> String:
	var stations: HubStations = _opened()
	var result: String = ""
	var screen: HubStationScreen = stations.screen(HubCraftTree.STATION)
	var back: MeshInstance3D = screen.get_node_or_null(HubScreenFace.BACK_NAME) as MeshInstance3D
	if back == null or back.visible:
		result = "a screen at rest shows a back sheet: %s" % back
	Stations._use(stations, HubCraftTree.STATION)
	stations.advance(HubStations.SETTLE_SECONDS)
	if result == "" and not back.visible:
		result = "the screen in use has no back sheet behind its face"
	var size: Vector2 = (back.mesh as QuadMesh).size if back != null else Vector2.ZERO
	var box: Vector3 = HubRoomParts.SCREEN_SIZE_M
	if result == "" and (size.x < box.x - 0.0001 or size.y < box.y - 0.0001):
		result = "the back sheet is %s, smaller than the box's %s" % [size, Vector2(box.x, box.y)]
	if result == "" and back.position.z >= 0.0:
		result = "the back sheet stands in front of the face"
	Stations._tap(stations, DevMenuModel.LEFT)
	stations.advance(HubStations.SETTLE_SECONDS)
	if result == "" and back.visible:
		result = "the back sheet stays once the screen is back in its box"
	Stations._free(stations)
	return result


func test_a_room_without_signs_is_left_alone() -> String:
	var signs: HubStationSigns = HubStationSigns.new(null, ["crew"])
	signs.show_for("crew")
	return "" if signs.sign_of("crew") == null else "a missing room gave a sign"
