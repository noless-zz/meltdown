extends RefCounted

## The free walk joined to the base's stations (#1774, part 7 of #1757; CMF-8,
## PLT-5, ARC-3, MP-2): walking up to a station's spot chooses it with no hop
## and no cover; while walking the turn stick never steps a station, on preset
## 1 it still does; the sticks go through the player's layout, so left-handed
## mode walks with the right stick; walking writes no profile or fitting; the
## vignette reads the walk's turn by the preset's own row.

const PLACES_TEST: GDScript = preload("res://tests/test_hub_places.gd")
const STATIONS_TEST: GDScript = preload("res://tests/test_hub_stations.gd")
const FRAME: float = 1.0 / 72.0


static func _walking(number: int, mapping: ThumbstickMapping = ThumbstickMapping.new()) -> HubWalking:
	var comfort: ComfortWiring = ComfortWiring.new(LatestInputSource.new(), mapping)
	comfort.set_preset(number)
	return HubWalking.new(comfort, mapping)


## Frames of the sticks held, through the walking and the hop as `HubWiring.update` runs them.
static func _frames(walking: HubWalking, hop: HubHop, stations: HubStations, values: Dictionary, count: int) -> float:
	var most_cover: float = 0.0
	for frame: int in count:
		walking.take(values)
		walking.step(hop, stations, FRAME, false)
		most_cover = maxf(most_cover, hop.follow(stations, FRAME))
	return most_cover


func test_walking_up_to_a_station_chooses_it_without_a_hop() -> String:
	var opened: Array = PLACES_TEST._open_placed()
	var room: HubRoom = opened[0]
	var stations: HubStations = opened[1]
	var hop: HubHop = opened[2]
	var walking: HubWalking = _walking(3)
	var problem: String = "" if hop.walk != null else "the base has no walk"
	if problem == "":
		var crew: int = hop.places.index_of("crew")
		var spot: Vector2 = hop.places.places[crew]["spot"]
		# Stand 1 m east of the Crew Quarters' spot, facing -x, and walk to it.
		hop.walk.stand_at(Transform3D(Basis(Vector3.UP, deg_to_rad(90.0)), Vector3(spot.x + 1.0, 0.0, spot.y)))
		var cover: float = _frames(walking, hop, stations, {"left_stick": Vector2(0.0, 1.0)}, 45)
		if stations.highlighted_id() != "crew":
			problem = "walking to the spot chose %s" % stations.highlighted_id()
		elif cover > 0.0 or hop.hopping():
			problem = "walking up to it hopped (cover %.2f)" % cover
		elif hop.eye().is_equal_approx(hop.places.eye(crew)):
			problem = "the view was put at the place instead of where the pilot walked"
	room.free()
	return problem


func test_the_turn_stick_never_steps_a_station_while_walking() -> String:
	var opened: Array = PLACES_TEST._open_placed()
	var room: HubRoom = opened[0]
	var stations: HubStations = opened[1]
	var hop: HubHop = opened[2]
	var problem: String = ""
	for number: int in [1, 2, 3, 4]:
		var actions: Dictionary = {DevMenuModel.RIGHT: true, HubStickRepeat.STICK_KEY: Vector2(1.0, 0.0)}
		var masked: Dictionary = _walking(number).mask(actions, hop, stations)
		var steps: bool = bool(masked[DevMenuModel.RIGHT]) or (masked[HubStickRepeat.STICK_KEY] as Vector2).x != 0.0
		if problem == "" and steps != (number == 1):
			problem = "on preset %d the turn stick %s" % [number, "steps stations" if steps else "no longer steps on preset 1"]
	room.free()
	return problem


func test_left_handed_mode_walks_with_the_right_stick() -> String:
	var opened: Array = PLACES_TEST._open_placed()
	var room: HubRoom = opened[0]
	var stations: HubStations = opened[1]
	var hop: HubHop = opened[2]
	var mapping: ThumbstickMapping = ThumbstickMapping.new()
	mapping.left_handed = true
	var walking: HubWalking = _walking(3, mapping)
	hop.walk.stand_at(Transform3D(Basis.IDENTITY, Vector3(0.0, 0.0, 0.7)))
	_frames(walking, hop, stations, {"right_stick": Vector2(0.0, 1.0)}, 20)
	var problem: String = "" if hop.walk.position.y < 0.5 else "the right stick did not walk: %s" % hop.walk.position
	hop.walk.stand_at(Transform3D(Basis.IDENTITY, Vector3(0.0, 0.0, 0.7)))
	_frames(walking, hop, stations, {"left_stick": Vector2(1.0, 0.0)}, 20)
	if problem == "" and (hop.walk.facing_deg >= 0.0 or not hop.walk.position.is_equal_approx(Vector2(0.0, 0.7))):
		problem = "the left stick did not turn alone: facing %.1f at %s" % [hop.walk.facing_deg, hop.walk.position]
	room.free()
	return problem


func test_walking_writes_no_profile_or_fitting() -> String:
	var opened: Array = PLACES_TEST._open_placed()
	var room: HubRoom = opened[0]
	var stations: HubStations = opened[1]
	var hop: HubHop = opened[2]
	var hub: Object = stations.hub
	var before: String = JSON.stringify(hub.call("lines"))
	_frames(_walking(3), hop, stations, {"left_stick": Vector2(0.4, 1.0), "right_stick": Vector2(0.8, 0.0)}, 200)
	var problem: String = "" if before == JSON.stringify(hub.call("lines")) else "walking changed the hub's text"
	room.free()
	return problem


func test_the_vignette_reads_the_walk_by_the_presets_row() -> String:
	var wiring: VignetteWiring = VignetteWiring.new()
	var guided: ComfortPreset = ComfortPresetFiles.load_number(2)
	wiring.advance_walk(guided, Vector2(deg_to_rad(60.0), 0.0), FRAME)
	if wiring.target <= 0.0:
		return "a 60 deg/s turn on preset 2 asked for no vignette"
	wiring.advance_walk(guided, Vector2.ZERO, FRAME)
	if wiring.target != 0.0:
		return "standing still asked for a vignette"
	wiring.advance_walk(ComfortPresetFiles.load_number(4), Vector2(deg_to_rad(90.0), 1.4), FRAME)
	return "" if wiring.shown == 0.0 else "preset 4 showed a vignette while walking"


func test_standing_by_a_station_does_not_undo_a_station_chosen_by_pointing() -> String:
	var opened: Array = PLACES_TEST._open_placed()
	var room: HubRoom = opened[0]
	var stations: HubStations = opened[1]
	var hop: HubHop = opened[2]
	var walking: HubWalking = _walking(3)
	_frames(walking, hop, stations, {}, 2)  # Standing at the opening place.
	var standing_by: String = stations.highlighted_id()
	var other: String = stations.ids[(stations.highlighted + 1) % stations.ids.size()]
	stations.highlighted = stations.ids.find(other)  # As the aim's pick does.
	_frames(walking, hop, stations, {}, 2)
	var problem: String = "" if stations.highlighted_id() == other else \
			"standing by %s took the choice back from %s" % [standing_by, other]
	room.free()
	return problem
