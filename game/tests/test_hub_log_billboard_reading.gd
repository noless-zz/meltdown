extends RefCounted

## The Logbook billboard reads from the seat and from every place preset 1
## hops to (#2589, after #2529 removed the Logbook's station; CRW-2, CMF-6,
## DEV-7): its smallest letters reach #1359's 0.90° and 15 px from each, the
## board grown past its prop to hold them covers no station console, station
## sign or the tavern doorway from the seat, and nothing in the room (the
## wall's rib, rail and cable) stands through its face. Each line of gauges gives a gauge the room its words need.

const Stations: GDScript = preload("res://tests/test_hub_stations.gd")
const Board: GDScript = preload("res://tests/test_hub_log_billboard.gd")


static func _places(room: HubRoom) -> HubPlaces:
	return HubPlaces.load_for(room.spec)


func test_the_smallest_letters_read_from_the_seat_and_every_place_preset_1_reaches() -> String:
	var result: String = ""
	for profile: Profile in [Board._flown(), Profile.new()]:  # Parts' words when flown, the empty note when not.
		var stations: HubStations = Stations._open(Stations._hub(profile))
		var room: HubRoom = stations.room()
		var places: HubPlaces = _places(room)
		var screen: Dictionary = HubScreenLook.load_file()
		if places.error != "" or places.places.size() != stations.ids.size():
			result = "the places do not cover the stations: %s" % places.error
		var eyes: Dictionary[String, Vector3] = HubLogBillboardReading.eyes(places)
		for id: String in stations.ids:
			var inside: bool = str(places.places[places.index_of(id)]["room"]) == HubRoomFloor.MAIN
			if result == "" and eyes.has(id) != inside:  # The tavern's board is in another room (#3065).
				result = "the measure %s the %s place" % ["skips" if inside else "asks for", id]
		var table: Dictionary = HubLogBillboardReading.table(stations.billboard, room, places)
		for name: String in table:
			var worst: Dictionary = table[name]
			print("  log billboard from the %s: \"%s\" %.2f° %.1f px at %.2f m" % [name, worst["text"], worst["deg"],
				worst["px"], worst["distance_m"]])
		if result == "":
			result = HubLogBillboardReading.problem(stations.billboard, room, places, screen)
		Stations._free(stations)
	return result


func test_the_measure_fails_a_board_read_from_further_off() -> String:
	var stations: HubStations = Stations._open(Stations._hub(Board._flown()))
	var room: HubRoom = stations.room()
	var places: HubPlaces = _places(room)
	var far: Vector2 = places.places[0]["spot"]
	places.places[0]["spot"] = far + (far - Vector2(-3.4, -1.3)).normalized() * 6.0
	var result: String = HubLogBillboardReading.problem(stations.billboard, room, places, HubScreenLook.load_file())
	Stations._free(stations)
	return "a place 6 m further off still passes" if result == "" else ""


func test_from_the_seat_the_board_covers_no_console_sign_or_doorway() -> String:
	var stations: HubStations = Stations._open(Stations._hub(Board._flown()))
	var room: HubRoom = stations.room()
	var kept: Dictionary[String, Vector3] = HubLogBillboardReading.kept_in_sight(room)
	var result: String = HubLogBillboardReading.covered(stations.billboard, room)
	for id: String in stations.ids:
		if result == "" and not (kept.has("Station_%s" % id) and kept.has("Station_%s sign" % id)):
			result = "the cover check skips station %s or its sign: %s" % [id, kept.keys()]
	if result == "" and not kept.has("doorway"):
		result = "the cover check skips the tavern doorway"
	Stations._free(stations)
	return result


func test_the_cover_check_sees_a_board_hung_in_front_of_the_doorway() -> String:
	var stations: HubStations = Stations._open(Stations._hub(Board._flown()))
	var room: HubRoom = stations.room()
	var face: Node3D = stations.billboard.get_node(HubLogBillboard.FACE) as Node3D
	var doorway: Vector3 = HubLogBillboardReading.kept_in_sight(room)["doorway"]
	var to_face: Transform3D = HubScreenMeasure.in_space_of(face, room).affine_inverse()
	var at: Vector3 = to_face * doorway
	face.position += Vector3(at.x, at.y, 0.0)  # Slid along the wall over the doorway.
	var result: String = HubLogBillboardReading.covered(stations.billboard, room)
	Stations._free(stations)
	return "a board over the doorway is not seen covering it" if result == "" else ""


func test_the_grown_board_covers_its_prop_and_nothing_in_the_room_stands_through_its_face() -> String:
	var stations: HubStations = Stations._open(Stations._hub(Board._flown()))
	var room: HubRoom = stations.room()
	var board: HubLogBillboard = stations.billboard
	var face: Node3D = board.get_node(HubLogBillboard.FACE) as Node3D
	var from_face: Transform3D = HubScreenMeasure.in_space_of(face, room).affine_inverse()
	var own: Rect2 = Rect2(-board.face_m * 0.5, board.face_m)
	var result: String = ""
	if board.get_node_or_null(HubLogBillboard.BACKING) == null:
		result = "the grown board has no backing"
	var pieces: Array[Dictionary] = room.spec.props.duplicate()
	pieces.append_array(room.spec.details)  # The wall's ribs, rail and cable too (#2589).
	for piece: Dictionary in pieces:
		var box: AABB = _in_face(piece, from_face)
		var flat: Rect2 = Rect2(Vector2(box.position.x, box.position.y), Vector2(box.size.x, box.size.y))
		if result != "":
			break
		if piece["id"] == HubLogBillboard.PROP:
			if not own.grow(0.0001).encloses(flat):
				result = "the prop's face %s shows past the board's %s" % [flat, own]
		elif box.end.z > -0.001 and box.position.z < 0.5 and own.grow(-0.001).intersects(flat):
			result = "%s stands through or in front of the board's face" % piece["id"]
	var half: Vector3 = room.spec.size * 0.5
	var centre: Vector3 = Vector3(room.spec.centre.x, room.spec.size.y * 0.5 - room.spec.eye_height, room.spec.centre.y)
	var to_room: Transform3D = from_face.affine_inverse()
	for corner: Vector2 in [own.position, own.end, Vector2(own.position.x, own.end.y), Vector2(own.end.x, own.position.y)]:
		var at: Vector3 = to_room * Vector3(corner.x, corner.y, 0.0) - centre
		if result == "" and (absf(at.x) > half.x or absf(at.y) > half.y or absf(at.z) > half.z):
			result = "the board's corner %s stands outside the room" % (at + centre)
	Stations._free(stations)
	return result


func test_a_line_gives_a_gauge_with_a_part_the_room_its_words_need() -> String:
	var board: HubLogBillboard = HubLogBillboard.new(HubIcons.load_file(), HubScreenLook.load_file(),
		HubLogBillboardLook.load_file(), 1)
	var plain: Dictionary = {"figure": "8", "caption": "Runs", "fill": -1.0, "part": ""}
	var part: Dictionary = {"figure": "2", "caption": "Won", "fill": 0.25, "part": "2 of 8 runs"}
	var icon: float = 0.2
	var widths: Array[float] = board.line_widths([plain, part], 2.5, icon)
	var result: String = ""
	if widths.size() != 2 or not is_equal_approx(widths[0] + widths[1], 2.5):
		result = "the line's widths %s do not share its 2.5 m" % [widths]
	elif widths[1] <= widths[0]:
		result = "the gauge with a part got %.3f m, its plain neighbour %.3f m" % [widths[1], widths[0]]
	elif not is_equal_approx(widths[1] - board.gauge_need(part, icon), widths[0] - board.gauge_need(plain, icon)):
		result = "the spare room is not shared evenly: %s" % [widths]
	var tight: Array[float] = board.line_widths([plain, part], 0.5, icon)
	if result == "" and (not is_equal_approx(tight[0], 0.25) or not is_equal_approx(tight[1], 0.25)):
		result = "a line too narrow for its words is not shared evenly: %s" % [tight]
	board.free()
	return result


static func _in_face(prop: Dictionary, from_face: Transform3D) -> AABB:
	var placed: Transform3D = from_face * HubRoomDetails.placed(prop)
	var half: Vector3 = (prop["size"] as Vector3) * 0.5
	var box: AABB = AABB(placed.origin, Vector3.ZERO)
	for x: float in [-1.0, 1.0]:
		for y: float in [-1.0, 1.0]:
			for z: float in [-1.0, 1.0]:
				box = box.expand(placed * (half * Vector3(x, y, z)))
	return box
