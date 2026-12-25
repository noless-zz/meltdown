extends RefCounted

## Nothing of the room stands in front of a station in use (#2739, CRW-2,
## DEV-7): seen from the pilot's eye at the station's place, on every comfort
## preset and through the screen's whole way forward, no prop or detail of
## `data/hub/room.json` is inside the screen or its card, or between them and
## the eye. Judged triangle by triangle as each piece is drawn, so a round
## bottle is round. `HubRoomSight` keeps the line from the seat clear; since
## the stations stand at places of their own (#1772) that line no longer says
## what the pilot sees there. The ship and its guns are judged in
## `test_hub_fit_bay_sight.gd` from the bay's place (#2777), and from the
## walking presets' spots in `test_hub_station_ship_sight.gd` (#2829).
## The stations' own parts are (#2808): the Crew station's pedestal once
## showed as a line across its screen in use, and the room's data never saw it.
## On presets 2 to 4 the eye is also put at the edge of the reach the pilot may
## stand in while he uses a station, in front, left and right (#2829,
## `hub_station_sight_spots.gd`).

const PLACES_TEST: GDScript = preload("res://tests/test_hub_places.gd")
const STATIONS_TEST: GDScript = preload("res://tests/test_hub_stations.gd")
const WALKING_TEST: GDScript = preload("res://tests/test_hub_walking.gd")
const SPOTS: GDScript = preload("res://tests/hub_station_sight_spots.gd")
const PRESETS: Array[int] = [1, 2, 3, 4]
## The screen is looked at this many times on its way forward, and once settled.
const STEPS_FORWARD: int = 8
const SCREEN: String = "screen"
const CARD: String = "card"
## Where the gas bottle stood when its top came through the Workbench's screen.
const BOTTLE: String = "tool_gas_bottle"
const BOTTLE_BEFORE: Vector3 = Vector3(3.15, -0.7, -0.9)
## The station's screen with everything hung on it; the rest of a station is its own parts.
const SCREEN_PART: String = "Screen"
## The pedestal whose top edge crossed the Crew screen in use, and where it stood
## in its station then: straight under the screen's centre (#2808).
const PEDESTAL: String = "Station_crew/Pedestal"
const PEDESTAL_BEFORE_Z: float = 0.0
## A spot for the bottle on the floor between the Workbench's screen and the
## edge of the reach on the pilot's right: in front of the screen from there
## only, not from the station's own place (#2829).
const BOTTLE_RIGHT: Vector3 = Vector3(2.6, -0.7, -0.4)
const WALKING_PRESETS: Array[int] = [2, 3, 4]


## The triangles of `piece` (a `HubRoomSpec` prop or detail) as drawn, in room space.
static func _triangles(piece: Dictionary) -> PackedVector3Array:
	if piece["shape"] == "frame":
		var frame: MeshInstance3D = HubRoomShell.frame(piece, null, HubRoom.LAYER_BIT)
		var bars: PackedVector3Array = frame.transform * frame.mesh.get_faces()
		frame.free()
		return bars
	return HubRoomDetails.placed(piece) * HubRoomParts.mesh(piece["shape"], piece["size"]).get_faces()


## Whether any of `triangles` reaches into the space between `eye` and the flat
## four-cornered sheet `corners`, or through the sheet.
static func _crosses(triangles: PackedVector3Array, eye: Vector3, corners: PackedVector3Array) -> bool:
	var inside: Vector3 = (eye + (corners[0] + corners[1] + corners[2] + corners[3]) * 0.25) * 0.5
	var planes: Array[Plane] = [Plane(corners[0], corners[1], corners[2])]
	for i: int in corners.size():
		planes.append(Plane(eye, corners[i], corners[(i + 1) % corners.size()]))
	for i: int in planes.size():
		if planes[i].is_point_over(inside):
			planes[i] = -planes[i]  # Every plane faces out of the space.
	for i: int in range(0, triangles.size(), 3):
		var left: PackedVector3Array = triangles.slice(i, i + 3)
		for plane: Plane in planes:
			left = Geometry3D.clip_polygon(left, plane)
			if left.is_empty():
				break
		if not left.is_empty():
			return true
	return false


## `rect` on the face of `screen` as four corners in the room's space. The gold
## frame round it is left out: it hides nothing when covered, and the
## Workbench's touches the bench's end by 3 mm.
static func _corners(screen: HubStationScreen, room: HubRoom, rect: Rect2) -> PackedVector3Array:
	var at: Transform3D = HubScreenMeasure.in_space_of(screen, room)
	var corners: PackedVector3Array = PackedVector3Array()
	for corner: Vector2 in [rect.position, Vector2(rect.end.x, rect.position.y), rect.end,
			Vector2(rect.position.x, rect.end.y)]:
		corners.append(at * Vector3(corner.x, corner.y, 0.0))
	return corners


## The triangles, in room space, of every drawn part of every station in
## `room` but its screen and what hangs on it: the pedestal, and any frame or
## stand a station grows. Keyed `Station_<id>/<part>`; a part named in
## `moved_z` stands that far along its station's z (towards the pilot) instead.
static func _station_parts(room: HubRoom,
		moved_z: Dictionary[String, float] = {}) -> Dictionary[String, PackedVector3Array]:
	var parts: Dictionary[String, PackedVector3Array] = {}
	for station: Node in room.get_children():
		if not station.name.begins_with("Station_"):
			continue
		for part: Node in station.find_children("*", "MeshInstance3D", true, false):
			var path: String = "%s/%s" % [station.name, station.get_path_to(part)]
			if path == "%s/%s" % [station.name, SCREEN_PART] or path.begins_with("%s/%s/" % [station.name, SCREEN_PART]):
				continue
			var mesh_part: MeshInstance3D = part as MeshInstance3D
			if mesh_part.mesh == null:
				continue
			var at: Transform3D = HubScreenMeasure.in_space_of(mesh_part, room)
			if moved_z.has(path):
				var local: Transform3D = mesh_part.transform
				local.origin.z = moved_z[path]
				at = HubScreenMeasure.in_space_of(mesh_part.get_parent() as Node3D, room) * local
			parts[path] = at * mesh_part.mesh.get_faces()
	return parts


## The first of `pieces` in front of or inside what `screen` shows, seen from `eye`, or "".
static func _in_the_way(pieces: Dictionary[String, PackedVector3Array], screen: HubStationScreen, room: HubRoom,
		eye: Vector3) -> String:
	var box: Vector2 = Vector2(HubRoomParts.SCREEN_SIZE_M.x, HubRoomParts.SCREEN_SIZE_M.y)
	var sheets: Dictionary[String, Rect2] = {SCREEN: Rect2(-box * 0.5, box),
		CARD: HubStationTemplate.panel_rect(HubStationTemplate.load_file())}
	for what: String in sheets:
		var corners: PackedVector3Array = _corners(screen, room, sheets[what])
		for id: String in pieces:
			if _crosses(pieces[id], eye, corners):
				return "%s is in front of the %s, or inside it" % [id, what]
	return ""


## What stands in the way at any station of the shipped room, on preset
## `number`, with `moved` (piece id to position) put elsewhere first and the
## stations' parts in `moved_z` (as `_station_parts`) moved; or "".
static func _problem(number: int, moved: Dictionary[String, Vector3] = {},
		moved_z: Dictionary[String, float] = {}) -> String:
	var opened: Array = PLACES_TEST._open_placed()
	var room: HubRoom = opened[0]
	var stations: HubStations = opened[1]
	var hop: HubHop = opened[2]
	var walking: HubWalking = WALKING_TEST._walking(number)
	var pieces: Dictionary[String, PackedVector3Array] = {}
	for piece: Dictionary in room.spec.props + room.spec.details:
		var put: Dictionary = piece.duplicate()
		put["position"] = moved.get(piece["id"], piece["position"])
		pieces[piece["id"]] = _triangles(put)
	pieces.merge(_station_parts(room, moved_z))
	var problem: String = ""
	var judged: int = 0
	for id: String in stations.ids:
		var screen: HubStationScreen = stations.screen(id)
		if screen == null:
			continue  # The hangar door's wall is the launch station's screen (#2753).
		STATIONS_TEST._use(stations, id)
		hop.open_at(id)
		WALKING_TEST._frames(walking, hop, stations, {}, 2)
		if stations.in_use != id or hop.places.places[hop.at]["station"] != id:
			problem = "%s was not taken into use at its place" % id
		var eyes: Dictionary[String, Vector3] = SPOTS.eyes(hop, number)
		for step: int in STEPS_FORWARD + 1:
			for where: String in eyes:
				if problem == "":
					problem = _in_the_way(pieces, screen, room, eyes[where])
					if problem != "":
						problem = "preset %d, %s, %s, %.0f%% forward: %s" % [number, id, where,
							screen.focus() * 100.0, problem]
			screen.advance(float(HubScreenLook.load_file()["focus_seconds"]) / STEPS_FORWARD)
		if problem == "" and screen.focus() < 1.0:
			problem = "%s's screen did not come fully forward (%.2f)" % [id, screen.focus()]
		judged += 1
		if problem != "":
			break
	room.free()
	return problem if problem != "" or judged > 0 else "no station has a screen"


func test_nothing_of_the_room_or_a_station_is_in_front_of_a_station_in_use() -> String:
	for number: int in PRESETS:
		var problem: String = _problem(number)
		if problem != "":
			return problem
	return ""


func test_the_bottle_where_it_stood_is_found_in_the_workbench_screen() -> String:
	for number: int in PRESETS:
		var problem: String = _problem(number, {BOTTLE: BOTTLE_BEFORE})
		if not problem.contains(", craft, ") or not problem.contains("%s is in front of the %s" % [BOTTLE, SCREEN]):
			return "preset %d: the bottle at %s gave \"%s\"" % [number, BOTTLE_BEFORE, problem]
	return ""


func test_the_bottle_seen_only_from_the_right_spot_is_found_on_walking_presets_only() -> String:
	var problem: String = _problem(1, {BOTTLE: BOTTLE_RIGHT})
	if problem != "":
		return "preset 1 sees the bottle at %s from the station's place: \"%s\"" % [BOTTLE_RIGHT, problem]
	for number: int in WALKING_PRESETS:
		problem = _problem(number, {BOTTLE: BOTTLE_RIGHT})
		if not problem.contains(", craft, right ") or not problem.contains("%s is in front of the " % BOTTLE):
			return "preset %d: the bottle at %s gave \"%s\"" % [number, BOTTLE_RIGHT, problem]
	return ""


func test_walking_presets_judge_the_edge_of_the_reach_in_front_left_and_right() -> String:
	var reach: float = BaseWalkSettings.load_file().use_reach
	var opened: Array = PLACES_TEST._open_placed()
	var room: HubRoom = opened[0]
	var stations: HubStations = opened[1]
	var hop: HubHop = opened[2]
	var problem: String = "" if hop.walk != null else "the base has no walk"
	for number: int in PRESETS:
		for id: String in stations.ids:
			if problem != "" or stations.screen(id) == null:
				continue
			hop.open_at(id)
			var eyes: Dictionary[String, Vector3] = SPOTS.eyes(hop, number)
			var want: int = 4 if BaseWalk.allowed(number) else 1
			var spot: Vector3 = hop.places.eye(hop.at).origin
			var farthest: float = 0.0
			for where: String in eyes:
				var out: float = Vector2(eyes[where].x - spot.x, eyes[where].z - spot.z).length()
				farthest = maxf(farthest, out)
				if out > reach + 0.0001 or not is_equal_approx(eyes[where].y, spot.y):
					problem = "preset %d, %s: %s stands %.2f m out at height %.2f" % [number, id, where, out, eyes[where].y]
				elif not hop.walk.floor_.can_stand(Vector2(eyes[where].x, eyes[where].z)) and where != SPOTS.AT_SPOT:
					problem = "preset %d, %s: %s is not on the floor" % [number, id, where]
			if problem == "" and eyes.size() != want:
				problem = "preset %d, %s: judged from %s" % [number, id, eyes.keys()]
			elif problem == "" and want > 1 and not is_equal_approx(farthest, reach):
				problem = "preset %d, %s: no side reaches the %.2f m of base_walk.json (%s)" % [number, id, reach, eyes.keys()]
	room.free()
	return problem


func test_every_station_has_its_own_parts_judged() -> String:
	var opened: Array = PLACES_TEST._open_placed()
	var room: HubRoom = opened[0]
	var stations: HubStations = opened[1]
	var parts: Dictionary[String, PackedVector3Array] = _station_parts(room)
	var problem: String = ""
	for station: Dictionary in room.spec.stations:
		var id: String = station["id"]
		if HubRoomWallStation.is_on(station) or HubRoomParts.is_free(station):
			continue  # On a wall (#2753, #3038) or floating (#3039), with no post.
		if problem == "" and stations.screen(id) != null and not parts.has("Station_%s/Pedestal" % id):
			problem = "%s's pedestal is not judged (parts: %s)" % [id, parts.keys()]
	for path: String in parts:
		if problem == "" and (path.contains("/%s/" % SCREEN_PART) or path.ends_with("/%s" % SCREEN_PART)):
			problem = "%s is the screen itself, judged as in its own way" % path
	room.free()
	return problem


func test_the_crew_pedestal_where_it_stood_is_found_in_the_crew_screen() -> String:
	for number: int in PRESETS:
		var problem: String = _problem(number, {}, {PEDESTAL: PEDESTAL_BEFORE_Z})
		if not problem.contains(", crew, ") or not problem.contains("%s is in front of the " % PEDESTAL):
			return "preset %d: the pedestal at z %.2f gave \"%s\"" % [number, PEDESTAL_BEFORE_Z, problem]
	return ""


func test_a_piece_is_found_between_the_eye_and_a_sheet_and_not_beside_or_behind_it() -> String:
	var sheet: PackedVector3Array = PackedVector3Array([Vector3(-0.5, -0.5, -2.0), Vector3(0.5, -0.5, -2.0),
		Vector3(0.5, 0.5, -2.0), Vector3(-0.5, 0.5, -2.0)])
	var cases: Array[Array] = [
		[Vector3(0.0, 0.0, -1.0), true],  # Between, smaller than the sheet's view.
		[Vector3(0.0, 0.0, -2.0), true],  # Through the sheet.
		[Vector3(0.3, 0.0, -1.0), true],  # Over the view's edge.
		[Vector3(0.4, 0.0, -1.0), false],  # Beside the view, yet nearer the middle than the sheet's edge.
		[Vector3(0.0, 0.0, -2.2), false],  # Behind.
		[Vector3(0.0, 0.0, 0.3), false],  # At the pilot's back.
	]
	for case: Array in cases:
		var piece: Dictionary = {"shape": "cylinder", "size": Vector3(0.2, 0.2, 0.2), "position": case[0],
			"rotation": Vector3.ZERO}
		for turned: bool in [false, true]:
			var corners: PackedVector3Array = sheet.duplicate()
			if turned:
				corners.reverse()  # Whichever way round the corners are given.
			if _crosses(_triangles(piece), Vector3.ZERO, corners) != case[1]:
				return "a piece at %s is %s in the way" % [case[0], "not found" if case[1] else "found"]
	return ""


func test_the_bottle_stands_on_the_floor_beside_the_bench_and_inside_the_room() -> String:
	var spec: HubRoomSpec = HubRoomSpec.load_shipped()
	for piece: Dictionary in spec.details:
		if piece["id"] != BOTTLE:
			continue
		var size: Vector3 = piece["size"]
		var at: Vector3 = piece["position"]
		if not is_equal_approx(at.y - size.y * 0.5, -spec.eye_height):
			return "its foot is at %.3f m, the floor at %.3f m" % [at.y - size.y * 0.5, -spec.eye_height]
		var inside: Vector2 = Vector2(spec.size.x - size.x, spec.size.z - size.z) * 0.5
		var off: Vector2 = (Vector2(at.x, at.z) - spec.centre).abs()
		return "" if off.x <= inside.x and off.y <= inside.y else "at %s it reaches through a wall" % at
	return "the room has no %s" % BOTTLE
