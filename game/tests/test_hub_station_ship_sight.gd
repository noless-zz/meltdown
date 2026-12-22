extends RefCounted

## Nothing of the ship on the cradle stands in front of a station in use for a
## pilot who walks (#2829, CRW-2, CMF-3, DEV-7): on presets 2 to 4, from the
## station's place and from the edge of the reach in front, left and right
## (`hub_station_sight_spots.gd`), no piece of the hull, under each preset's
## canopy, and no gun or part that can stand in a slot is inside the station's
## screen or card, or between them and the eye. `test_hub_fit_bay_sight.gd`
## judges the ship from the Fitting Bay's own place only, and
## `test_hub_station_sight.gd` the room and the stations' own parts.
##
## The screen is judged on its whole way forward: it grows round a point seen
## from the place, so from a side spot the settled view does not hold the others.

const SIGHT: GDScript = preload("res://tests/test_hub_station_sight.gd")
const FIT_BAY: GDScript = preload("res://tests/test_hub_fit_bay_sight.gd")
const SPOTS: GDScript = preload("res://tests/hub_station_sight_spots.gd")
const PLACES_TEST: GDScript = preload("res://tests/test_hub_places.gd")
const STATIONS_TEST: GDScript = preload("res://tests/test_hub_stations.gd")
const WALKING_PRESETS: Array[int] = [2, 3, 4]
const GUN: String = "primary[0]: pulse_cannon"
## A middle for that gun between the Fitting Bay's screen and the edge of the
## reach on the pilot's left: in front of the screen from there only, not from
## the bay's own place or its other edges.
const GUN_LEFT: Vector3 = Vector3(2.25, -0.35, -3.8)


## The ship's pieces in room space: "hull, preset n" under each walking preset's
## canopy, and every item in every slot as `_fitted` of the bay's test names it.
static func _ship(room: HubRoom, hub: HubText) -> Dictionary[String, PackedVector3Array]:
	var pieces: Dictionary[String, PackedVector3Array] = FIT_BAY._fitted(room, hub)
	for number: int in WALKING_PRESETS:
		HubRoomShip.follow(room.ship(), ComfortPresetFiles.load_number(number).cockpit_file, HubRoom.LAYER_BIT)
		pieces["hull, preset %d" % number] = FIT_BAY._drawn(room.ship(), room, HubShipMounts.of(room))
	return pieces


## The middle of the box round `triangles`.
static func _middle(triangles: PackedVector3Array) -> Vector3:
	var box: AABB = AABB(triangles[0], Vector3.ZERO)
	for corner: Vector3 in triangles:
		box = box.expand(corner)
	return box.get_center()


## What of the ship is in the way at the stations with a screen, each as
## "station, where the eye stood: piece, sheet", once however far forward the
## screen is; `place` replaces fields of the Fitting Bay's shipped place, and
## the middle of each piece named in `moved` is put there, in room space, first.
static func _in_the_way(place: Dictionary = {}, moved: Dictionary[String, Vector3] = {}) -> Array[String]:
	var opened: Array = PLACES_TEST._open_placed()
	var room: HubRoom = opened[0]
	var stations: HubStations = opened[1]
	var hop: HubHop = opened[2]
	(hop.places.places[hop.places.index_of(HubFitBay.STATION)] as Dictionary).merge(place, true)
	hop.places.place_stations(room)
	var pieces: Dictionary[String, PackedVector3Array] = _ship(room, stations.hub as HubText)
	var found: Array[String] = []
	for id: String in pieces:
		if pieces[id].is_empty():
			found.append("%s draws nothing" % id)
		elif moved.has(id):
			pieces[id] = Transform3D(Basis.IDENTITY, moved[id] - _middle(pieces[id])) * pieces[id]
	for id: String in stations.ids:
		if stations.screen(id) != null:  # The launch station's screen is the hangar door's wall (#2753).
			STATIONS_TEST._use(stations, id)
			hop.open_at(id)
			_judge(id, stations, room, SPOTS.eyes(hop, WALKING_PRESETS[0]), pieces, found)
	room.free()
	return found


## Adds to `found` what of `pieces` is in the way at station `id`, in use, from each of `eyes`.
static func _judge(id: String, stations: HubStations, room: HubRoom, eyes: Dictionary[String, Vector3],
		pieces: Dictionary[String, PackedVector3Array], found: Array[String]) -> void:
	var screen: HubStationScreen = stations.screen(id)
	if stations.in_use != id or eyes.size() != 4:
		found.append("%s: in use is \"%s\", judged from %s" % [id, stations.in_use, eyes.keys()])
	for step: int in SIGHT.STEPS_FORWARD + 1:
		var sheets: Dictionary[String, PackedVector3Array] = FIT_BAY._sheets(stations, room, id)
		for where: String in eyes:
			for piece: String in pieces:
				for sheet: String in sheets:
					var problem: String = "%s, %s: %s, %s" % [id, where, piece, sheet]
					if not found.has(problem) and SIGHT._crosses(pieces[piece], eyes[where], sheets[sheet]):
						found.append(problem)
		screen.advance(float(HubScreenLook.load_file()["focus_seconds"]) / SIGHT.STEPS_FORWARD)
	if screen.focus() < 1.0:
		found.append("%s's screen did not come fully forward (%.2f)" % [id, screen.focus()])


func test_nothing_of_the_ship_is_in_front_of_a_station_in_use_from_a_walking_pilots_spots() -> String:
	var found: Array[String] = _in_the_way()
	return "" if found.is_empty() else "%d in the way: %s" % [found.size(), found.slice(0, 4)]


func test_the_bay_where_it_stood_is_found_behind_primary_ones_gun_from_every_spot() -> String:
	var found: Array[String] = _in_the_way(FIT_BAY.BEFORE)
	for where: String in [SPOTS.AT_SPOT, "front ", "left ", "right "]:
		var seen: bool = found.any(func(problem: String) -> bool:
			return problem.begins_with("%s, %s" % [HubFitBay.STATION, where]) and problem.ends_with(": %s, %s" % [GUN, SIGHT.SCREEN]))
		if not seen:
			return "from \"%s\" the gun was not found in front of the screen: %s" % [where, found]
	return ""


func test_a_gun_seen_only_from_the_left_spot_is_found_there_and_nowhere_else() -> String:
	var found: Array[String] = _in_the_way({}, {GUN: GUN_LEFT})
	var others: Array[String] = found.filter(func(problem: String) -> bool:
		return not problem.begins_with("%s, left " % HubFitBay.STATION) or not problem.contains(": %s, " % GUN))
	return "" if not found.is_empty() and others.is_empty() else "the gun at %s gave %s" % [GUN_LEFT, found]
