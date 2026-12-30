extends RefCounted

## Where the dock hatch and its sign stand (#3294; COOP-7, CRW-2, CMF-8, ARC-4):
## read from data and refused with the field when it is wrong, clear of every other
## station, sign and walk of the room, and readable where the pilot comes in.

const PLACES_TEST: GDScript = preload("res://tests/test_hub_places.gd")
const SIGHT_TEST: GDScript = preload("res://tests/test_hub_station_sight.gd")
const WALL_TEST: GDScript = preload("res://tests/test_hub_coop_wall.gd")
## What the hatch is made of in `data/hub/room.json`.
const HATCH: Array[String] = ["dock_board", "dock_rim", "dock_seal", "dock_door", "dock_hinge_high", "dock_hinge_low",
	"dock_latch"]
## The sign is this near to straight ahead of the pilot coming in, degrees.
const AHEAD_DEG: float = 30.0


func test_a_faulty_arrival_is_refused() -> String:
	var spec: HubRoomSpec = HubRoomSpec.load_shipped()
	for arrival: Variant in [1, {}, {"station": "nowhere", "facing_deg": 0.0}, {"station": "dock"},
			{"station": "dock", "facing_deg": 200.0}]:
		var data: Dictionary = PLACES_TEST._file()
		data["arrival"] = arrival
		if not HubPlaces.parse(JSON.stringify(data), spec).error.begins_with("\"arrival\""):
			return "%s is taken" % [arrival]
	var without: Dictionary = PLACES_TEST._file()
	without.erase("arrival")
	var plain: HubPlaces = HubPlaces.parse(JSON.stringify(without), spec)
	return "" if plain.error == "" and plain.arrival < 0 else "a file without one gave \"%s\"" % plain.error


func test_a_faulty_dock_file_is_refused_with_its_field() -> String:
	var shipped: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(HubDock.DEFAULT_FILE))
	if HubDock.new().error != "":
		return "the shipped file: %s" % HubDock.new().error
	for case: Array in [["notice_seconds", 0], ["base_sign", {}], ["words", []], ["words", {"title": "Dock"}],
			["base_sign", {"at_m": [0, 1], "pixel_size": 0.002, "width_m": 1.0}],
			["base_sign", {"at_m": [0, 1, 2], "pixel_size": 1.0, "width_m": 1.0}],
			["base_sign", {"at_m": [0, 1, 2], "pixel_size": 0.002, "width_m": 0}]]:
		var data: Dictionary = shipped.duplicate()
		data[case[0]] = case[1]
		var dock: HubDock = HubDock.new(JSON.stringify(data))
		if not dock.error.contains(case[0]) or not dock.words.is_empty():
			return "%s = %s: \"%s\"" % [case[0], case[1], dock.error]
	return ""


func test_the_hatch_covers_nothing_on_its_wall() -> String:
	var spec: HubRoomSpec = HubRoomSpec.load_shipped()
	var wall: float = spec.centre.y + spec.size.z * 0.5
	var hatch: Array[Rect2] = []
	for id: String in HATCH:
		var piece: Dictionary = WALL_TEST._piece(spec, id)
		if piece.is_empty():
			return "the room has no %s" % id
		hatch.append(_across(piece))
	for piece: Dictionary in spec.props + spec.details:
		var near: bool = piece["position"].z > wall - 0.3 and not HATCH.has(piece["id"]) and piece["position"].y < 1.0
		for part: Rect2 in hatch:
			if near and part.intersects(_across(piece)) and piece["size"].z < 1.0:
				return "the hatch covers part of %s" % piece["id"]
	return ""


## `piece`'s box on the wall; a cylinder here lies with its round face to the room.
static func _across(piece: Dictionary) -> Rect2:
	var size: Vector3 = piece["size"]
	var high: float = size.x if piece["shape"] == "cylinder" else size.y
	return Rect2(piece["position"].x - size.x * 0.5, piece["position"].y - high * 0.5, size.x, high)


## From every place, and the seat, the room's new sign stands before no other
## station's screen, sign or the Logbook.
func test_the_rooms_sign_hides_no_station_and_no_sign() -> String:
	var opened: Array = PLACES_TEST._open_placed()
	var room: HubRoom = opened[0]
	var stations: HubStations = opened[1]
	var hop: HubHop = opened[2]
	var dock: HubDock = HubDock.new()
	dock.hang(room)
	var box: Rect2 = Rect2(-Vector2(dock.sign.width * dock.sign.pixel_size, 0.5) * 0.5, Vector2(dock.sign.width * dock.sign.pixel_size, 0.5))
	var targets: Dictionary[String, Vector3] = room.station_points()
	targets["logbook"] = HubScreenMeasure.in_space_of(stations.billboard, room).origin
	for id: String in stations.ids:
		targets["the sign of %s" % id] = HubScreenMeasure.in_space_of(stations.signs.sign_of(id), room).origin
	targets["the tavern's sign"] = hop.places.stand.sign_at
	var problem: String = ""
	var eyes: Array[Vector3] = [Vector3.ZERO]
	for index: int in hop.places.places.size():
		eyes.append(hop.places.eye(index).origin)
	for eye: Vector3 in eyes:
		for what: String in targets:
			var met: Variant = Plane(Vector3.BACK, dock.sign.position.z).intersects_segment(eye, targets[what])
			if problem == "" and met != null and box.has_point(Vector2(met.x - dock.sign.position.x, met.y - dock.sign.position.y)):
				problem = "from %s it hides %s" % [eye, what]
	room.free()
	return problem


func test_the_sign_is_ahead_of_the_pilot_coming_in_and_reads_there() -> String:
	var opened: Array = PLACES_TEST._open_placed()
	var room: HubRoom = opened[0]
	var hop: HubHop = opened[2]
	var dock: HubDock = HubDock.new()
	dock.hang(room)
	dock.sign.say(str(dock.words["base_of"]).format({"name": "W".repeat(CoopLobbyMessages.MAX_NAME_BYTES)}))
	var eye: Transform3D = hop.places.arrival_eye()
	var to_sign: Vector3 = dock.sign.position - eye.origin
	var look: Dictionary = HubScreenLook.load_file()
	var cap: float = dock.sign.font_size * dock.sign.pixel_size * float(look["cap_height_ratio"])
	var problem: String = ""
	if rad_to_deg((-eye.basis.z).angle_to(to_sign)) > AHEAD_DEG:
		problem = "the sign is %.0f degrees off straight ahead" % rad_to_deg((-eye.basis.z).angle_to(to_sign))
	elif dock.sign.basis.z.dot(to_sign) >= 0.0:
		problem = "the sign shows him its back"
	elif rad_to_deg(cap / to_sign.length()) < float(look["min_text_deg"]):
		problem = "its letters are %.2f degrees high" % rad_to_deg(cap / to_sign.length())
	for piece: Dictionary in room.spec.props + room.spec.details:
		if problem == "" and HubRoomSight.segment_hits_box(HubRoomDetails.placed(piece).affine_inverse() * eye.origin,
				HubRoomDetails.placed(piece).affine_inverse() * dock.sign.position, piece["size"] * 0.5):
			problem = "%s stands before the sign" % piece["id"]
	room.free()
	return problem


func test_choosing_another_place_ends_the_arrival_and_the_hatch_itself_does_not() -> String:
	var opened: Array = PLACES_TEST._open_placed()
	var hop: HubHop = opened[2]
	hop.arrive()
	hop.settle(HubDock.STATION)
	var problem: String = "" if hop.arrived and hop.eye() == hop.places.arrival_eye() else "standing by the hatch turned him to it"
	hop.settle("coop")
	if problem == "" and (hop.arrived or hop.eye() != hop.places.eye(hop.places.index_of("coop"))):
		problem = "at the Co-op board his place is still the hatch's"
	(opened[0] as HubRoom).free()
	return problem


func test_the_walk_comes_to_the_hatch_and_past_it() -> String:
	var opened: Array = PLACES_TEST._open_placed()
	var hop: HubHop = opened[2]
	var spot: Vector2 = hop.places.places[hop.places.arrival]["spot"]
	var problem: String = ""
	# From the hatch to the Co-op board, to the tavern's doorway and into the room.
	for to: Vector2 in [Vector2(-0.1, 0.66), Vector2(-3.3, 0.7), Vector2(-1.65, -1.5)]:
		if problem == "" and not hop.walk.floor_.slide(spot, to).is_equal_approx(to):
			problem = "the walk from the hatch ends at %s, not at %s" % [hop.walk.floor_.slide(spot, to), to]
	(opened[0] as HubRoom).free()
	return problem
