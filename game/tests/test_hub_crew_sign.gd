extends RefCounted

## The Crew station's sign is found from the seat, through the tavern's doorway
## since its board stands on the bar (#2530, #3065, CRW-1, CRW-2, DEV-7): with the stations at their places it hangs at least 2.3 m above the
## floor, above a standing miner's helmet, turned to the seat, and the line
## from the seated eye to its centre meets no prop or detail of the room. The
## signs file is checked. On the shipped room, places and tavern crowd.

## The least height above the floor the issue asks for.
const MIN_FLOOR_HEIGHT_M: float = 2.3
## Room round the sight line, half the lifted sign's letters' height.
const SIGHT_CLEARANCE_M: float = 0.09


## The shipped room with its stations at their places and their signs found,
## as the hub wiring builds them; the caller frees the room.
static func _placed() -> Array:
	var room: HubRoom = HubRoom.new()
	var places: HubPlaces = HubPlaces.load_for(room.spec)
	places.place_stations(room)
	var ids: Array[String] = []
	for station: Dictionary in room.spec.stations:
		ids.append(station["id"])
	return [room, HubStationSigns.new(room, ids), places.error]


## The sign's centre and facing in room space.
static func _in_room(sign: Label3D) -> Transform3D:
	return (sign.get_parent() as Node3D).transform * sign.transform


func test_the_crew_sign_hangs_above_a_standing_miner() -> String:
	var built: Array = _placed()
	var room: HubRoom = built[0]
	var result: String = "" if str(built[2]) == "" else "the places file was rejected: %s" % built[2]
	var sign: Label3D = (built[1] as HubStationSigns).sign_of(HubBoard.CREW_STATION)
	var helmet_top: float = _helmet_top()
	if result == "" and sign == null:
		result = "the Crew station has no sign"
	if result == "":
		var height: float = _in_room(sign).origin.y + room.spec.eye_height
		if height < MIN_FLOOR_HEIGHT_M:
			result = "the Crew sign hangs %.2f m above the floor, under %.2f m" % [height, MIN_FLOOR_HEIGHT_M]
		elif height - sign.font_size * sign.pixel_size * 0.5 <= helmet_top:
			result = "the Crew sign's letters reach down to %.2f m, a miner's helmet is %.2f m" % [
				height - sign.font_size * sign.pixel_size * 0.5, helmet_top]
		elif _in_room(sign).origin.y + sign.font_size * sign.pixel_size * 0.5 >= room.spec.size.y - room.spec.eye_height:
			result = "the Crew sign reaches the ceiling"
	room.free()
	return result


func test_the_crew_sign_faces_the_seat_with_nothing_between() -> String:
	var built: Array = _placed()
	var room: HubRoom = built[0]
	var sign: Label3D = (built[1] as HubStationSigns).sign_of(HubBoard.CREW_STATION)
	var placed: Transform3D = _in_room(sign)
	var result: String = ""
	var to_seat: Vector3 = -placed.origin
	to_seat.y = 0.0
	var face: Vector3 = placed.basis.z
	face.y = 0.0
	if face.normalized().dot(to_seat.normalized()) < 0.99:
		result = "the Crew sign faces %s, not the seat (%s)" % [face.normalized(), to_seat.normalized()]
	for key: String in ["props", "details"]:
		var pieces: Array[Dictionary] = room.spec.props if key == "props" else room.spec.details
		for piece: Dictionary in pieces:
			if piece["shape"] == "frame":
				continue  # The doorway, which one looks through: judged below.
			if result == "" and HubRoomSight.blocks(piece, placed.origin, SIGHT_CLEARANCE_M):
				result = "%s %s stands between the seat and the Crew sign" % [key, piece["id"]]
	for target: Vector3 in [placed.origin, (room.get_node("Station_crew") as Node3D).position]:
		for side: Dictionary in room.spec.side_rooms:
			var at_wall: Vector3 = target * (HubRoomSide.wall_plane(room.spec, side["wall"]) / target.x)
			var opening: Dictionary = side["opening"]
			if result == "" and (at_wall.z - SIGHT_CLEARANCE_M < float(opening["from"]) or at_wall.z + SIGHT_CLEARANCE_M > float(opening["to"]) \
					or at_wall.y + room.spec.eye_height + SIGHT_CLEARANCE_M > float(opening["height"])):
				result = "from the seat the wall hides %s: the line passes at %s, the opening is %s" % [target, at_wall, opening]
	room.free()
	return result


func test_the_other_signs_keep_their_place_over_their_screens() -> String:
	var built: Array = _placed()
	var room: HubRoom = built[0]
	var signs: HubStationSigns = built[1]
	var result: String = ""
	for station: Dictionary in room.spec.stations:
		var sign: Label3D = signs.sign_of(station["id"])
		# A station on a wall has its sign over its prop (#2753, #3038).
		if station["id"] != HubBoard.CREW_STATION and not HubRoomWallStation.is_on(station) and sign != null \
				and not sign.position.is_equal_approx(Vector3(0.0, HubRoomParts.LABEL_RISE_M, 0.0)):
			result = "the %s sign moved to %s" % [station["id"], sign.position]
	room.free()
	return result


func test_the_signs_file_is_checked() -> String:
	if HubStationSignLift.load_file().error != "":
		return "the shipped signs file is rejected: %s" % HubStationSignLift.load_file().error
	var bad: Dictionary[String, String] = {
		"": "an empty file",
		"{\"lifted\": []}": "a list",
		"{\"lifted\": {\"crew\": {\"floor_height_m\": 4.0, \"pixel_size\": 0.001}}}": "a sign over the ceiling",
		"{\"lifted\": {\"crew\": {\"floor_height_m\": 2.4, \"pixel_size\": 1.0}}}": "a huge sign",
		"{\"lifted\": {\"crew\": {\"floor_height_m\": 2.4}}}": "a missing size",
		"{\"lifted\": {\"crew\": {\"floor_height_m\": 2.4, \"pixel_size\": 0.001, \"tilt\": 3}}}": "an unknown key",
	}
	for text: String in bad:
		var read: HubStationSignLift = HubStationSignLift.parse(text)
		if read.error == "" or not read.lifted.is_empty():
			return "%s was accepted" % bad[text]
	return ""


## The top of a standing miner's helmet, from the tavern crowd's figure.
static func _helmet_top() -> float:
	var data: Variant = JSON.parse_string(FileAccess.get_file_as_string("res://view/hub_tavern_crowd.json"))
	var top: float = 0.0
	for piece: Variant in (data as Dictionary)["figure"]["pieces"]:
		if str(piece.get("paint", "")) == "helmet":
			top = maxf(top, float(piece["centre_m"][1]) + float(piece["size_m"][1]) * 0.5)
	return top
