extends RefCounted

## Where the dev menu opens at the home base (#1548, CRW-2, CMF-8, ARC-4):
## above the stations on the head's heading (it follows the view, owner's
## request); looking along the seat, clear of every station screen at rest and in use,
## with its tallest list, at every comfort preset; its row text reads at the
## base screens' limit and the whole plate sits within the view straight
## ahead. Elsewhere it still opens where the head looks.

## A seat turned and raised, so a placement that ignored it would be caught.
const SEAT: Transform3D = Transform3D(Basis(Vector3.UP, deg_to_rad(25.0)), Vector3(0.3, 1.1, -0.2))
## A head looking well down and to the side, at the stations.
static var HEAD: Transform3D = Transform3D(Basis.from_euler(Vector3(deg_to_rad(-35.0), deg_to_rad(40.0), 0.0)), Vector3(0.3, 1.1, -0.2))
## A head on the seat's heading, looking well down at the stations.
static var LOOK_DOWN: Transform3D = Transform3D(SEAT.basis * Basis(Vector3.RIGHT, deg_to_rad(-35.0)), SEAT.origin)
const PRESETS: Array[int] = [1, 2, 3, 4]


## A rig with the room at `SEAT`, its stations, and a menu with its Info lines.
static func _base() -> Node3D:
	var rig: Node3D = Node3D.new()
	var room: HubRoom = HubRoom.new()
	rig.add_child(room)
	room.transform = SEAT
	room.visible = true
	var stations: HubStations = HubStations.new(room)
	rig.add_child(stations)
	var menu: DevMenu = DevMenu.new()
	menu.add_child(DevMenuInfo.new())
	rig.add_child(menu)
	return rig


static func _menu(rig: Node3D) -> DevMenu:
	return rig.get_node(DevMenu.NODE_NAME) as DevMenu


static func _open(menu: DevMenu, place: String, preset: int, head: Transform3D = LOOK_DOWN) -> void:
	menu.model.place = place
	menu.place(head)
	menu.open("", "", false, false, preset)


## Opens the Comfort section, the first row: its six entries and Back fill every line.
static func _tallest(menu: DevMenu) -> void:
	menu.update({DevMenuModel.CONFIRM: true})
	menu.update({})


## Why the plate overlaps a station screen at rest or fully in use; "" when clear.
static func _overlap(rig: Node3D) -> String:
	var stations: HubStations = rig.get_node(HubStations.NODE_NAME) as HubStations
	for state: String in ["at rest", "in use"]:
		for id: String in stations.ids:
			if stations.screen(id) == null:
				continue  # The hangar door's wall has no screen to come forward (#2753).
			if state == "in use":
				stations.screen(id).show_rows("Station", ["Row"], 0, "", "")
			else:
				stations.screen(id).show_title(id, false)
			stations.screen(id).advance(HubStations.SETTLE_SECONDS)
		var problem: String = DevMenuBaseView.overlap(_menu(rig), stations, rig, SEAT.origin)
		if problem != "":
			return "%s %s" % [problem, state]
	return ""


func test_the_shipped_place_reads_without_error() -> String:
	var place: DevMenuBasePlace = DevMenuBasePlace.load_file()
	if place.error != "":
		return place.error
	return ""


func test_a_bad_file_names_its_field_and_keeps_the_built_in_place() -> String:
	var built_in: DevMenuBasePlace = DevMenuBasePlace.new()
	for text: String in ['{"distance_m": 0}', '{"offset_m": [1]}', '{"max_view_deg": 120}', '{"where": 1}', '[1]', '{']:
		var place: DevMenuBasePlace = DevMenuBasePlace.parse(text)
		if place.error == "":
			return "%s was accepted" % text
		if place.distance_m != built_in.distance_m or place.offset_m != built_in.offset_m:
			return "%s changed the place: %.2f %s" % [text, place.distance_m, place.offset_m]
	var good: DevMenuBasePlace = DevMenuBasePlace.parse('{"distance_m": 1.3, "offset_m": [0.1, 0.2]}')
	if good.error != "" or good.distance_m != 1.3 or good.offset_m != Vector2(0.1, 0.2):
		return "a good file read as %.2f %s (%s)" % [good.distance_m, good.offset_m, good.error]
	return ""


func test_at_the_base_the_menu_opens_on_the_heads_heading_whatever_its_pitch() -> String:
	var rig: Node3D = _base()
	var menu: DevMenu = _menu(rig)
	_open(menu, DevMenuPlaces.BASE, 2)
	var want: Transform3D = menu.base_place.placement(SEAT)
	var got: Transform3D = menu.transform
	_open(menu, DevMenuPlaces.BASE, 2, HEAD)  # Turned 15 degrees off the seat, looking down.
	var turned_want: Transform3D = menu.base_place.placement(Transform3D(Basis(Vector3.UP, deg_to_rad(40.0)), SEAT.origin))
	var turned: Transform3D = menu.transform
	rig.free()
	if not got.is_equal_approx(want):
		return "on the seat's heading the menu is at %s, not %s in front of the seat" % [got, want]
	if not turned.is_equal_approx(turned_want):
		return "turned, the menu is at %s, not %s on the head's heading" % [turned, turned_want]
	var ahead: Vector3 = SEAT.affine_inverse() * want.origin
	if ahead.z >= 0.0:
		return "the base place is not ahead of the seat: %s" % ahead
	return ""


func test_elsewhere_or_without_a_room_it_opens_where_the_head_looks() -> String:
	for place: String in [DevMenuPlaces.MINE, DevMenuPlaces.SHAFT, DevMenuPlaces.END, DevMenuPlaces.BASE]:
		var rig: Node3D = _base()
		if place == DevMenuPlaces.BASE:
			rig.get_node(HubRoom.NODE_NAME).visible = false  # The room did not show.
		var menu: DevMenu = _menu(rig)
		_open(menu, place, 2, HEAD)
		var want: Transform3D = DevMenu.placement(HEAD, menu.model.spec.distance_m, menu.model.spec.offset_m)
		var got: Transform3D = menu.transform
		rig.free()
		if not got.is_equal_approx(want):
			return "at %s the menu did not open where the head looks" % place
	return ""


func test_the_plate_is_clear_of_every_station_screen_at_rest_and_in_use_at_every_preset() -> String:
	for preset: int in PRESETS:
		var rig: Node3D = _base()
		var menu: DevMenu = _menu(rig)
		_open(menu, DevMenuPlaces.BASE, preset)
		var top: String = _overlap(rig)
		_tallest(menu)
		var rows: int = menu.shown_rows().size()
		var most: int = menu.model.spec.max_rows_visible
		var tallest: String = _overlap(rig)
		rig.free()
		if rows < most:
			return "the Comfort section showed %d rows, not the tallest list of %d" % [rows, most]
		if top != "" or tallest != "":
			return "preset %d: %s" % [preset, top if top != "" else tallest + " with the tallest list"]
	return ""


func test_row_text_reads_from_the_seat_and_the_plate_fits_the_view() -> String:
	var look: Dictionary = HubScreenLook.load_file()
	var min_deg: float = float(look["min_text_deg"])
	for preset: int in PRESETS:
		var rig: Node3D = _base()
		var menu: DevMenu = _menu(rig)
		_open(menu, DevMenuPlaces.BASE, preset)
		_tallest(menu)
		var problem: String = DevMenuBaseView.problem(menu, rig, SEAT, min_deg, float(look["cap_height_ratio"]))
		rig.free()
		if problem != "":
			return "preset %d: %s" % [preset, problem]
	return ""
