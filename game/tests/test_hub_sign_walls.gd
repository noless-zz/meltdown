extends RefCounted

## No wall of the base hides a station's name sign from the seat (#3115,
## CRW-2, DEV-3): the lines from the seated eye to the middle of every sign
## shown there and to both ends of its word, the "Tavern" of preset 1
## included, meet no triangle of the walls as the room builds them, so a
## doorway is as open here as it is drawn. The Reviewer of #3068 took the
## Crew sign's `at_m` out: it then hung in the tavern behind the wall, and no
## test saw it. What else of the room may stand before that sign is judged in
## `test_hub_crew_sign.gd`.

const PLACES_TEST: GDScript = preload("res://tests/test_hub_places.gd")
const DOOR_WALL_TEST: GDScript = preload("res://tests/test_hub_door_wall.gd")
## The seated eye is the room's origin.
const SEAT: Vector3 = Vector3.ZERO
## The parts of a sign that are looked at, as shares of its word's width from the middle.
const LOOKED_AT: Dictionary[String, float] = {"middle": 0.0, "left end": -0.5, "right end": 0.5}


## The base as preset 1 opens it, choosing a station, with a run that waits or none:
## [HubRoom, HubStations]; the caller frees the room.
static func _open(waiting: bool) -> Array:
	var opened: Array = PLACES_TEST._open_placed()
	var stations: HubStations = opened[1]
	stations.open(DOOR_WALL_TEST._hub(waiting))
	stations.offer_stand((opened[2] as HubHop).places.stand)
	stations.update({})
	return [opened[0], stations]


## The signs the pilot sees while choosing, by station id, the stand's included.
static func _shown(stations: HubStations) -> Dictionary[String, Label3D]:
	var shown: Dictionary[String, Label3D] = {}
	for id: String in stations.ids:
		var sign: Label3D = stations.signs.sign_of(id)
		if sign != null and sign.visible:
			shown[id] = sign
	if stations.stand.sign.visible:
		shown[stations.stand.id] = stations.stand.sign
	return shown


## The triangles of every wall of `room`, by the wall's node name, in room space.
static func _walls(room: HubRoom) -> Dictionary[String, PackedVector3Array]:
	var walls: Dictionary[String, PackedVector3Array] = {}
	for name: String in HubRoomShell.WALL_NODES.values():
		var wall: MeshInstance3D = room.get_node_or_null(name) as MeshInstance3D
		if wall != null:
			walls[name] = wall.transform * wall.mesh.get_faces()
	return walls


## The first wall the line from the seat to `target` crosses, or "".
static func _wall_before(walls: Dictionary[String, PackedVector3Array], target: Vector3) -> String:
	for name: String in walls:
		var faces: PackedVector3Array = walls[name]
		for i: int in range(0, faces.size(), 3):
			if Geometry3D.segment_intersects_triangle(SEAT, target, faces[i], faces[i + 1], faces[i + 2]) != null:
				return name
	return ""


## Which wall hides which part of `sign` from the seat, or "".
static func _hidden(sign: Label3D, room: HubRoom, walls: Dictionary[String, PackedVector3Array]) -> String:
	var width: float = ThemeDB.fallback_font.get_string_size(sign.text, HORIZONTAL_ALIGNMENT_LEFT, -1,
		sign.font_size).x * sign.pixel_size
	var placed: Transform3D = HubScreenMeasure.in_space_of(sign, room)
	for part: String in LOOKED_AT:
		var at: Vector3 = placed * Vector3(width * LOOKED_AT[part], 0.0, 0.0)
		var wall: String = _wall_before(walls, at)
		if wall != "":
			return "%s hides the %s of \"%s\" at %s from the seat" % [wall, part, sign.text, at]
	return ""


func test_no_wall_hides_a_sign_from_the_seat() -> String:
	var problem: String = ""
	for waiting: bool in [false, true]:  # The Launch sign names the run that waits, which is a longer word.
		var opened: Array = _open(waiting)
		var room: HubRoom = opened[0]
		var stations: HubStations = opened[1]
		var walls: Dictionary[String, PackedVector3Array] = _walls(room)
		var shown: Dictionary[String, Label3D] = _shown(stations)
		if problem == "" and walls.size() != HubRoomShell.WALL_NODES.size():
			problem = "only the walls %s were found" % [walls.keys()]
		if problem == "" and shown.size() != room.spec.stations.size() + 1:
			problem = "only the signs of %s show" % [shown.keys()]
		for id: String in shown:
			if problem == "":
				problem = _hidden(shown[id], room, walls)
		room.free()
	return problem


## The fault the Reviewer of #3068 put in: without `at_m` the Crew's sign hangs
## over its board, on the tavern's side of the wall.
func test_the_crew_sign_over_its_board_would_be_hidden() -> String:
	var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(HubStationSignLift.DEFAULT_FILE))
	var crew: Dictionary = data["lifted"][HubBoard.CREW_STATION]
	if not crew.erase("at_m"):
		return "the Crew's sign has no \"at_m\" to take out"
	var lift: HubStationSignLift = HubStationSignLift.parse(JSON.stringify(data))
	if lift.error != "":
		return "the file without \"at_m\" is refused: %s" % lift.error
	var opened: Array = _open(false)
	var room: HubRoom = opened[0]
	var signs: HubStationSigns = HubStationSigns.new(room, [HubBoard.CREW_STATION], lift)
	var hidden: String = _hidden(signs.sign_of(HubBoard.CREW_STATION), room, _walls(room))
	room.free()
	return "" if hidden != "" else "the Crew's sign over its board counts as seen from the seat"


## The way into the tavern is open below its frame and closed above and beside it.
func test_a_line_through_the_doorway_crosses_no_wall() -> String:
	var room: HubRoom = HubRoom.new()
	var walls: Dictionary[String, PackedVector3Array] = _walls(room)
	var opening: Dictionary = room.spec.side_rooms[0]["opening"]
	var across: float = HubRoomSide.wall_plane(room.spec, opening["wall"])
	var middle: float = (float(opening["from"]) + float(opening["to"])) * 0.5
	var head: float = float(opening["height"]) - room.spec.eye_height
	room.free()
	const BEYOND: float = 1.5  # As far behind the wall as this share of the way to it.
	if _wall_before(walls, Vector3(across, 0.0, middle) * BEYOND) != "":
		return "the open doorway counts as a wall"
	if _wall_before(walls, Vector3(across, head + 0.1, middle) * BEYOND) == "":
		return "the wall over the doorway lets the line through"
	if _wall_before(walls, Vector3(across, 0.0, float(opening["to"]) + 0.2) * BEYOND) == "":
		return "the wall beside the doorway lets the line through"
	return ""
