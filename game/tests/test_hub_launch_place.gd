extends RefCounted

## One place in front of the hangar door's wall, and no Launch or Resume
## console (#2753, part 2 of 2; CRW-2, RUN-8, CMF-3, CMF-8): the base has one
## launch station and every way into the mine is on its wall; nothing stands
## between the pilot and a button; the hops and the walk find nothing where the
## consoles stood; the sign over the door names the run that waits; and the
## wall shows that it is chosen and which button does what.

const Stations: GDScript = preload("res://tests/test_hub_stations.gd")
const Wall: GDScript = preload("res://tests/test_hub_door_wall.gd")
const Places: GDScript = preload("res://tests/test_hub_places.gd")
const LaunchAsk: GDScript = preload("res://tests/test_hub_launch_ask.gd")
## Where the two consoles stood, in plan.
const OLD_CONSOLES: Array[Vector2] = [Vector2(0.6, 1.4), Vector2(1.6, 1.4)]
## Eye heights above and below the seat's that the wall is judged from, metres.
const EYE_RISES_M: Array[float] = [-0.2, 0.0, 0.25, 0.5]


static func _launch_eye(room: HubRoom) -> Vector3:
	return Wall._eye(room)


func test_the_base_has_one_launch_station_with_every_action_of_both() -> String:
	if HubRoomSpec.STATION_IDS.has("resume") or HubStationPages.STATIONS.has("resume"):
		return "a Resume station is still named"
	if HubRoomSpec.STATION_IDS.count(HubDoor.STATION) != 1:
		return "the stations are %s" % [HubRoomSpec.STATION_IDS]
	for waiting: bool in [false, true]:
		var hub: HubText = Wall._hub(waiting)
		var stations: HubStations = Stations._open(hub)
		var room: HubRoom = stations.room()
		var drawn: bool = room.find_child("Station_launch", false, false).find_children("*", "MeshInstance3D", true, false).is_empty()
		Stations._use(stations, HubDoor.STATION)
		var at_wall: Array[Dictionary] = []
		for id: String in HubDoorAim.choices(stations.door):
			at_wall.append(HubDoorAim.action_of(stations.door, id))
		Stations._free(stations)
		if not drawn:
			return "the launch station still draws a console"
		# The Fitting Bay page holds both stations' rows: launch, resume and the cards.
		for row: Dictionary in HubFitRows.rows(hub.model):
			var action: Dictionary = row.get("action", {})
			if str(row.get("group", "")) != "" and not action.is_empty() and not at_wall.has(action):
				return "run waiting %s: %s is not on the wall: %s" % [waiting, action, at_wall]
		if at_wall.has({"action": HubText.ACTION_RESUME}) != waiting:
			return "run waiting %s: the wall offers %s" % [waiting, at_wall]
	return ""


## From the launch place, and from everywhere a walking pilot is taken to be at
## it, at several eye heights, the line to each corner of each button is clear.
func test_nothing_stands_between_the_launch_place_and_any_button() -> String:
	var opened: Array = Places._open_placed()
	var room: HubRoom = opened[0]
	var stations: HubStations = opened[1]
	var hop: HubHop = opened[2]
	stations.open(Wall._hub(true))
	Stations._use(stations, HubDoor.STATION)
	var problem: String = ""
	var eyes: Array[Vector3] = _eyes(hop)
	var boxes: Array[Dictionary] = _solid(room)
	if eyes.size() < 20 or boxes.size() < 20:
		problem = "only %d eyes and %d pieces were judged" % [eyes.size(), boxes.size()]
	var out: Transform3D = HubScreenMeasure.in_space_of(stations.door, room)
	for id: String in HubDoorAim.choices(stations.door):
		var rect: Rect2 = HubDoorAim.rect_of(stations.door, id)
		for corner: Vector2 in [rect.position, rect.end, Vector2(rect.position.x, rect.end.y), Vector2(rect.end.x, rect.position.y)]:
			var target: Vector3 = out * Vector3(corner.x, corner.y, HubDoorPanel.CARDS_Z_M)
			for eye: Vector3 in eyes:
				for box: Dictionary in boxes:
					var into: Transform3D = (box["at"] as Transform3D).affine_inverse()
					if problem == "" and HubRoomSight.segment_hits_box(into * eye, into * target, box["half"]):
						problem = "%s stands between %s and the wall's %s" % [box["name"], eye, id]
	room.free()
	return problem


## The launch place's eyes: its spot, and round it as near as a walking pilot
## chooses the station, at each height.
static func _eyes(hop: HubHop) -> Array[Vector3]:
	var out: Array[Vector3] = []
	var spot: Vector2 = hop.places.places[hop.places.index_of(HubDoor.STATION)]["spot"]
	for ring: float in [0.0, 0.5, 1.0]:
		for i: int in 8:
			var at: Vector2 = spot + Vector2.from_angle(TAU * i / 8.0) * hop.walk.settings.near_station * ring
			if hop.walk.floor_.can_stand(at):
				for rise: float in EYE_RISES_M:
					out.append(Vector3(at.x, rise, at.y))
	return out


## Every prop and detail but the door itself, and every mesh and sign of the stations, as boxes.
static func _solid(room: HubRoom) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for piece: Dictionary in room.spec.props + room.spec.details:
		# The stripe is painted on the door, behind the buttons.
		if piece["id"] not in [HubDoorPanel.PROP, "hangar_door_stripe"] and piece["shape"] != "frame":
			out.append({"name": piece["id"], "at": HubRoomDetails.placed(piece), "half": (piece["size"] as Vector3) * 0.5})
	for child: Node in room.get_children():
		if not child.name.begins_with("Station_"):
			continue
		for part: Node in child.get_children():
			var bounds: AABB = AABB()
			if part is MeshInstance3D:
				bounds = (part as MeshInstance3D).get_aabb()
			elif part is Label3D:
				bounds = _sign_box(part as Label3D)
			var at: Transform3D = HubScreenMeasure.in_space_of(part as Node3D, room)
			out.append({"name": "%s/%s" % [child.name, part.name], "at": at * Transform3D(Basis(), bounds.get_center()),
				"half": bounds.size * 0.5})
	return out


static func _sign_box(sign: Label3D) -> AABB:
	var size: Vector2 = ThemeDB.fallback_font.get_string_size(sign.text, HORIZONTAL_ALIGNMENT_LEFT, -1, sign.font_size) * sign.pixel_size
	return AABB(Vector3(-size.x * 0.5, -size.y * 0.5, -0.001), Vector3(size.x, size.y, 0.002))


func test_the_hops_stop_at_the_door_once_and_the_walk_is_free_where_the_consoles_stood() -> String:
	var opened: Array = Places._open_placed()
	var room: HubRoom = opened[0]
	var stations: HubStations = opened[1]
	var hop: HubHop = opened[2]
	var seen: Array[String] = []
	var problem: String = ""
	for i: int in stations.ids.size():
		for frame: int in 200:
			hop.follow(stations, Places.FRAME)
		seen.append(str(hop.places.places[hop.at]["station"]))
		if problem == "" and stations.front(seen[-1]) == null:
			problem = "the hop to %s stands at nothing" % seen[-1]
		Stations._tap(stations, DevMenuModel.RIGHT)
	if problem == "" and (seen.count(HubDoor.STATION) != 1 or seen.size() != Stations.ORDER.size()):
		problem = "the hops visit %s" % [seen]
	for place: Dictionary in hop.places.places:
		if problem == "" and not stations.ids.has(place["station"]):
			problem = "%s is a place without a station" % place["station"]
	for at: Vector2 in OLD_CONSOLES:
		if problem == "" and not hop.walk.floor_.can_stand(at):
			problem = "the walk stops at %s, where a console stood" % at
	for block: String in hop.walk.floor_.block_ids:
		if problem == "" and block in ["console_launch", "console_resume"]:
			problem = "%s still blocks the walk" % block
	room.free()
	return problem


func test_the_sign_over_the_door_names_the_run_that_waits() -> String:
	var opened: Array = Places._open_placed()
	var room: HubRoom = opened[0]
	var stations: HubStations = opened[1]
	var hub: HubText = Wall._hub(true)
	stations.open(hub)
	var sign: Label3D = stations.signs.sign_of(HubDoor.STATION)
	var want: String = hub.model.config.words.row("resume_row", hub.model.waiting())
	var problem: String = "" if sign.visible and sign.text == want else "with a run waiting the sign says \"%s\"" % sign.text
	if problem == "":
		problem = _sign_problem(room, sign)
	hub.model.set_waiting(null)  # The run would not resume and was dropped.
	hub.move(0)
	stations.redraw()
	if problem == "" and sign.text != hub.model.config.words.row("launch_row"):
		problem = "with no run waiting the sign says \"%s\"" % sign.text
	room.free()
	return problem


## Why the sign does not read from the seat: too small, something before it,
## or part of it in the wall, the ceiling or the door's frame.
static func _sign_problem(room: HubRoom, sign: Label3D) -> String:
	var look: Dictionary = HubScreenLook.load_file()
	var at: Transform3D = HubScreenMeasure.in_space_of(sign, room)
	var half: Vector3 = _sign_box(sign).size * 0.5
	var cap: float = HubScreenMeasure.cap_height_m(sign.font_size, sign.pixel_size, look["cap_height_ratio"])
	if HubScreenMeasure.angle_deg(cap, at.origin.length()) < float(look["min_text_deg"]):
		return "the sign is too small from the seat"
	if at.basis.z.dot(-at.origin) <= 0.0:
		return "the sign faces away from the seat"
	var back: float = room.spec.centre.y + room.spec.size.z * 0.5
	for side: float in [-1.0, 1.0]:
		for rise: float in [-1.0, 1.0]:
			var corner: Vector3 = at * Vector3(half.x * side, half.y * rise, 0.0)
			if corner.z >= back or corner.y >= room.spec.size.y - room.spec.eye_height:
				return "the sign's corner %s is in the wall or the ceiling" % corner
			for piece: Dictionary in room.spec.props + room.spec.details:
				var into: Transform3D = HubRoomDetails.placed(piece).affine_inverse()
				if HubRoomSight.segment_hits_box(into * Vector3.ZERO, into * corner, (piece["size"] as Vector3) * 0.5):
					return "%s stands between the seat and the sign" % piece["id"]
	return ""


func test_the_aim_anywhere_on_the_wall_chooses_it_and_a_console_still_wins_its_own() -> String:
	var opened: Array = Places._open_placed()
	var room: HubRoom = opened[0]
	var stations: HubStations = opened[1]
	var eye: Vector3 = _launch_eye(room) + Vector3(0.2, -0.4, 0.0)
	var out: Transform3D = HubScreenMeasure.in_space_of(stations.door, room)
	var half: Vector2 = stations.door.face_m * 0.5
	var problem: String = ""
	for spot: Vector2 in [Vector2.ZERO, half * 0.95, -half * 0.95, Vector2(half.x, -half.y) * 0.95]:
		stations.point(eye, Vector3.UP)
		stations.highlighted = 0
		if problem == "" and stations.point(eye, out * Vector3(spot.x, spot.y, 0.0) - eye) != HubDoor.STATION:
			problem = "the aim at %s on the wall chooses %s" % [spot, stations.highlighted_id()]
	if problem == "" and stations.aimed(eye, out * Vector3(half.x + 0.3, 0.0, 0.0) - eye) == HubDoor.STATION:
		problem = "the aim beside the door chooses it"
	if problem == "" and stations.aimed(eye, eye - out.origin) != "":
		problem = "the aim away from the door chooses a station"
	for id: String in stations.ids:
		var from: Vector3 = Vector3(0.0, 0.2, 0.0)
		if problem == "" and stations.aimed(from, room.station_points()[id] - from) != id:
			problem = "the aim at %s chooses %s" % [id, stations.aimed(from, room.station_points()[id] - from)]
	room.free()
	return problem


func test_the_wall_is_framed_when_chosen_and_says_its_buttons_under_the_choices() -> String:
	var hub: HubText = Wall._hub(true)
	var stations: HubStations = Stations._open(hub)
	var marks: HubDoorMarks = stations.door.marks()
	var template: Dictionary = HubStationTemplate.load_file()
	var problem: String = "the wall is marked while %s is chosen" % stations.highlighted_id() if marks.framed() or marks.cue() != "" else ""
	for i: int in Stations.ORDER.find(HubDoor.STATION):
		Stations._tap(stations, DevMenuModel.RIGHT)
	var confirm: String = HubStationCues.confirm_words(template, AimHand.RIGHT)
	if problem == "" and (not marks.framed() or marks.cue() != confirm):
		problem = "chosen, the wall is framed %s and says \"%s\"" % [marks.framed(), marks.cue()]
	Stations._tap(stations, DevMenuModel.CONFIRM)
	if problem == "" and not (marks.framed() and marks.cue().begins_with(confirm) and marks.cue().ends_with(str(template["cue_back_text"]))):
		problem = "in use, the wall says \"%s\"" % marks.cue()
	var box: Rect2 = marks.cue_box()
	if problem == "" and not Rect2(-stations.door.face_m * 0.5, stations.door.face_m).encloses(box):
		problem = "the words %s run past the wall" % box
	if problem == "" and box.intersects(HubDoorAim.rect_of(stations.door, HubDoor.FIRST_MINE)):
		problem = "the words %s lie over the cards" % box
	if problem == "":
		problem = stations.door.problem(stations.room(), _launch_eye(stations.room()))
	if problem == "" and stations.front(HubDoor.STATION) != stations.door:
		problem = "the launch station's sounds do not come from the wall"
	Stations._use(stations, "crew")
	if problem == "" and (marks.framed() or marks.cue() != ""):
		problem = "with the crew in use the wall is still marked"
	Stations._free(stations)
	return problem


func test_a_faulty_wall_station_or_place_is_refused_with_its_field() -> String:
	var room: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(HubRoomSpec.DEFAULT_FILE))
	for change: Array in [["on", "hangar_dor"], ["on", "tavern_doorway"], ["position_m", [1.0, 0.0, -1.0]]]:
		var data: Dictionary = room.duplicate(true)
		for station: Dictionary in data["stations"]:
			if station["id"] == HubDoor.STATION:
				station[change[0]] = change[1]
		var error: String = HubRoomSpec.parse(JSON.stringify(data)).error
		if not error.contains("\"%s\"" % change[0]):
			return "%s = %s gave \"%s\"" % [change[0], change[1], error]
	var places: Dictionary = Places._file()
	for place: Dictionary in places["places"]:
		if place["station"] == HubDoor.STATION:
			place["console_m"] = [1.6, 1.4]
	var read: HubPlaces = HubPlaces.parse(JSON.stringify(places), HubRoomSpec.load_shipped())
	return "" if read.error.contains("\"console_m\"") else "a console for the wall gave \"%s\"" % read.error
