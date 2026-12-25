extends RefCounted

## The Co-op station on the wall beside the hangar door (#3038, CRW-2, MP-4,
## ARC-4), the first of the base's consoles to go for good: "can start with coop
## to be next to launch door". It has no post, its board is by the door and
## covers nothing of it, its screen is upright before the pilot at its place and
## stays on the board when it grows, and nothing stops him where the console was.

const Places: GDScript = preload("res://tests/test_hub_places.gd")
const Stations: GDScript = preload("res://tests/test_hub_stations.gd")
const STATION: String = "coop"
const BOARD: String = "coop_board"
## Where its console stood, in plan.
const OLD_CONSOLE: Vector2 = Vector2(-0.4, 1.4)
## The most wall between the board and the door's frame, metres.
const NEXT_TO_M: float = 0.6
## No screen stands lower or higher than this beside the eye, metres.
const EYE_LEVEL_M: float = 0.2


static func _piece(spec: HubRoomSpec, id: String) -> Dictionary:
	for piece: Dictionary in spec.props + spec.details:
		if piece["id"] == id:
			return piece
	return {}


## `piece`'s box across the wall: x and y, metres.
static func _across(piece: Dictionary) -> Rect2:
	var size: Vector3 = piece["size"]
	var at: Vector3 = piece["position"]
	return Rect2(at.x - size.x * 0.5, at.y - size.y * 0.5, size.x, size.y)


func test_the_board_hangs_next_to_the_door_and_covers_nothing_of_it() -> String:
	var spec: HubRoomSpec = HubRoomSpec.load_shipped()
	if spec.error != "":
		return spec.error
	var board: Dictionary = _piece(spec, BOARD)
	var post: Dictionary = _piece(spec, "hangar_door_post_left")
	if board.is_empty() or post.is_empty():
		return "the room has no Co-op board or no door post"
	for id: String in ["hangar_door", "hangar_door_post_left", "hangar_door_post_right", "hangar_door_head", "hangar_door_buttons"]:
		if _across(board).intersects(_across(_piece(spec, id))):
			return "the board covers part of %s" % id
	var gap: float = _across(post).position.x - _across(board).end.x
	return "" if gap <= NEXT_TO_M else "the board is %.2f m from the door's frame, over %.2f" % [gap, NEXT_TO_M]


func test_the_station_has_a_screen_and_no_post() -> String:
	var opened: Array = Places._open_placed()
	var room: HubRoom = opened[0]
	var stations: HubStations = opened[1]
	var hop: HubHop = opened[2]
	var node: Node3D = room.get_node("Station_%s" % STATION) as Node3D
	var problem: String = ""
	if node.get_node_or_null("Pedestal") != null:
		problem = "the station still has its post"
	elif stations.screen(STATION) == null:
		problem = "the station has no screen"
	elif not hop.walk.floor_.can_stand(OLD_CONSOLE):
		problem = "the walk stops where the console stood"
	room.free()
	return problem


func test_in_use_the_screen_faces_the_pilot_at_eye_level_and_keeps_to_the_board() -> String:
	var opened: Array = Places._open_placed()
	var room: HubRoom = opened[0]
	var stations: HubStations = opened[1]
	var hop: HubHop = opened[2]
	Stations._use(stations, STATION)
	stations.advance(HubStations.SETTLE_SECONDS)
	var screen: HubStationScreen = stations.screen(STATION)
	var at: Transform3D = HubScreenMeasure.in_space_of(screen, room)
	var eye: Vector3 = hop.places.eye(hop.places.index_of(STATION)).origin
	var board: Rect2 = _across(_piece(room.spec, BOARD))
	var half: Vector2 = Vector2(HubRoomParts.SCREEN_SIZE_M.x, HubRoomParts.SCREEN_SIZE_M.y) * 0.5
	var problem: String = ""
	if at.basis.z.normalized().angle_to((eye - at.origin) * Vector3(1.0, 0.0, 1.0)) > deg_to_rad(1.0):
		problem = "the screen faces %s, not the pilot at %s" % [at.basis.z, eye]
	elif absf(at.origin.y - eye.y) > EYE_LEVEL_M:
		problem = "the screen is %.2f m off the eye's height" % (at.origin.y - eye.y)
	for side: Vector2 in [half, -half]:
		var corner: Vector3 = at * Vector3(side.x, side.y, 0.0)
		if problem == "" and not board.has_point(Vector2(corner.x, corner.y)):
			problem = "in use the screen's corner %s is off the board %s" % [corner, board]
	room.free()
	return problem


func test_every_word_reads_from_its_place_at_rest_and_in_use() -> String:
	var opened: Array = Places._open_placed()
	var room: HubRoom = opened[0]
	var stations: HubStations = opened[1]
	var hop: HubHop = opened[2]
	var look: Dictionary = HubScreenLook.load_file()
	room.pilot_eye = hop.places.eye(hop.places.index_of(STATION))
	var problem: String = ""
	for used: bool in [false, true]:
		if used:
			Stations._use(stations, STATION)
			stations.advance(HubStations.SETTLE_SECONDS)
		var sizes: Array[Dictionary] = HubScreenMeasure.label_sizes(room.get_node("Station_%s" % STATION), room,
			look["cap_height_ratio"], look["vertical_fov_deg"], look["eye_height_px"])
		if problem == "" and sizes.is_empty():
			problem = "in use %s: no words were measured" % used
		for sized: Dictionary in sizes:
			if problem == "" and (float(sized["deg"]) < float(look["min_text_deg"]) or float(sized["px"]) < float(look["min_text_px"])):
				problem = "in use %s: \"%s\" is %.2f deg, %.1f px from its place" % [used, sized["text"], sized["deg"], sized["px"]]
	room.free()
	return problem


func test_an_unknown_screen_material_is_refused() -> String:
	var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(HubRoomSpec.DEFAULT_FILE))
	for station: Dictionary in data["stations"]:
		if station["id"] == STATION:
			station["screen"] = "no_such_material"
	var error: String = HubRoomSpec.parse(JSON.stringify(data)).error
	return "" if error.contains("\"screen\"") else "an unknown material gave \"%s\"" % error
