extends RefCounted

## A full tavern hall (#2536, part of #2520; CRW-1, CRW-2, PRF-1, PRF-2, PRF-4,
## ARC-4): with 1000 crew the hall places 1000 miners, none overlapping, none
## off the tavern's floor or in its barrels and pillars, the same every time;
## the crowd stays inside the draw calls its file allows at any size, the
## miners far from the viewer drawn as the file's low-detail stand-in; and the
## cap and the stand-in are data.

const CROWD_FILE: String = "res://view/hub_tavern_crowd.json"
const ROLES: Array[String] = ["surveyor", "shield_tech", "cargo_rigger", "reactor_hand"]
const FULL: int = 1000


func _roles(count: int) -> Array[String]:
	var roles: Array[String] = []
	for i: int in count:
		roles.append(ROLES[(i * 5 + i / 7) % ROLES.size()])
	return roles


func _shipped() -> Dictionary:
	return JSON.parse_string(FileAccess.get_file_as_string(CROWD_FILE))


func test_a_thousand_crew_get_a_thousand_places_apart_on_the_floor() -> String:
	var spec: HubTavernCrowdSpec = HubTavernCrowdSpec.load_shipped()
	var room: HubRoomSpec = HubRoomSpec.load_shipped()
	if spec.error != "" or spec.hall.max_miners < FULL:
		return "the shipped file caps the hall at %d (%s)" % [spec.hall.max_miners if spec.hall else 0, spec.error]
	var planned: Variant = HubTavernPlaces.plan(spec, room)
	if planned is String:
		return "the shipped files give no places: %s" % planned
	var places: Array = planned
	if places.size() < FULL:
		return "the hall offers %d places, fewer than %d" % [places.size(), FULL]
	var blocks: Array[Rect2] = []
	for piece: Dictionary in room.props + room.details:
		for prefix: String in ["tavern_barrel_", "tavern_pillar_", "tavern_backbar", "tavern_bar", "tavern_table_"]:
			if str(piece["id"]).begins_with(prefix) and not str(piece["id"]).begins_with("tavern_bar_rail"):
				blocks.append(HubTavernPlaces.footprint(piece))
	var tavern_floor: Array[Rect2] = []
	for area: Dictionary in room.floor_areas:
		if area["room"] == "tavern":
			tavern_floor.append(area["rect"])
	var apart: float = float(spec.standing["spacing_m"]) * 0.7
	var spots: Array[Vector2] = []
	for i: int in FULL:
		var at: Vector2 = Vector2(places[i]["position"].x, places[i]["position"].z)
		if not tavern_floor.any(func(rect: Rect2) -> bool: return rect.has_point(at)):
			return "place %d at %s is off the tavern's floor" % [i, at]
		if i >= spec.seats.size():
			for rect: Rect2 in blocks:
				if rect.has_point(at):
					return "place %d at %s stands inside a prop at %s" % [i, at, rect]
		for j: int in spots.size():
			if spots[j].distance_to(at) < apart:
				return "places %d and %d stand %.2f m apart" % [j, i, spots[j].distance_to(at)]
		spots.append(at)
	var again: Variant = HubTavernPlaces.plan(HubTavernCrowdSpec.load_shipped(), HubRoomSpec.load_shipped())
	if not again is Array or (again as Array).size() != places.size():
		return "planning again gave a different number of places"
	for i: int in places.size():
		if places[i] != again[i]:
			return "place %d is %s, then %s" % [i, places[i], again[i]]
	return ""


func test_the_crowd_stays_in_its_draw_calls_at_ten_two_hundred_and_a_thousand() -> String:
	var room: HubRoom = HubRoom.new()
	var problem: String = ""
	var budget: int = room.crowd.spec.hall.max_draw_calls
	var before: Dictionary = room.cost()
	for count: int in [10, 200, FULL]:
		var shown: int = room.seat_crew(_roles(count))
		room.crowd.settle()  # Seating draws over the next frames (#2584).
		var drawing: int = 0
		var instances: int = 0
		for node: Node in [room.crowd as Node] + room.crowd.get_children():
			if node is MultiMeshInstance3D:
				drawing += 1
				instances += (node as MultiMeshInstance3D).multimesh.visible_instance_count
			elif node is GeometryInstance3D:
				drawing += 1
		if shown != count or instances != count:
			problem = "%d crew gave %d figures, %d instances drawn" % [count, shown, instances]
		elif drawing > budget or room.crowd.draw_calls() > budget:
			problem = "%d crew are drawn in %d draw calls, over the file's %d" % [count, drawing, budget]
		elif room.crowd.near_count > room.crowd.spec.hall.max_near:
			problem = "%d full figures, over max_near %d" % [room.crowd.near_count, room.crowd.spec.hall.max_near]
		elif room.cost() != before:
			problem = "%d crew changed the room's cost from %s to %s" % [count, before, room.cost()]
		if problem != "":
			break
	if problem == "" and room.crowd.far_count == 0:
		problem = "a full hall draws no stand-ins"
	elif problem == "" and room.crowd.far.material_override != room.crowd.material_override:
		problem = "the stand-ins have a material of their own"
	room.free()
	return problem


func test_the_far_miners_are_the_cheap_stand_in_and_near_ones_full_figures() -> String:
	var spec: HubTavernCrowdSpec = HubTavernCrowdSpec.load_shipped()
	var figure: int = (HubTavernFigureMesh.build(spec).surface_get_arrays(0)[Mesh.ARRAY_VERTEX] as PackedVector3Array).size()
	var stand_in: int = (HubTavernFigureMesh.build(spec, spec.hall.stand_in).surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
		as PackedVector3Array).size()
	if stand_in * 3 > figure:
		return "the stand-in has %d vertices, the figure %d: not a cheap stand-in" % [stand_in, figure]
	var room: HubRoom = HubRoom.new()
	var problem: String = ""
	if room.crowd.far.multimesh.mesh == room.crowd.multimesh.mesh:
		problem = "the far miners use the full figure"
	room.seat_crew(_roles(FULL))
	# The viewer walks deep into the hall: the full figures follow it.
	var viewer: Vector3 = Vector3(-20.0, 0.0, 0.0)
	room.crowd.split(viewer)
	var reach: float = room.crowd.spec.hall.near
	for slot: int in room.crowd.near_count:
		if problem != "":
			break
		var at: Vector3 = room.crowd.places[room.crowd.near_places[slot]]["position"]
		if Vector2(at.x - viewer.x, at.z - viewer.z).length() > reach + 0.2:
			problem = "full figure %d stands %.1f m from the viewer, past near_m %.1f" % [
				slot, Vector2(at.x - viewer.x, at.z - viewer.z).length(), reach]
	if problem == "" and (room.crowd.near_count == 0 or room.crowd.near_count + room.crowd.far_count != FULL):
		problem = "deep in the hall %d full figures and %d stand-ins for %d" % [
			room.crowd.near_count, room.crowd.far_count, FULL]
	room.free()
	return problem


## A crowded hall has far more than `max_near` miners within `near_m`: the
## full figures must be the nearest ones, never a stand-in at the viewer's
## elbow while full figures stand across the room (Reviewer on #2559).
func test_no_stand_in_stands_nearer_the_viewer_than_a_full_figure() -> String:
	var room: HubRoom = HubRoom.new()
	room.seat_crew(_roles(FULL))
	var crowd: HubTavernCrowd = room.crowd
	var problem: String = ""
	for x: float in [-10.0, -15.0, -20.0]:
		var viewer: Vector3 = Vector3(x, 0.0, 0.0)
		crowd.split(viewer)
		var first: PackedInt32Array = crowd.near_places.duplicate()
		var farthest_full: float = 0.0
		for slot: int in crowd.near_count:
			farthest_full = maxf(farthest_full, _gap(crowd, crowd.near_places[slot], viewer))
		var nearest_stand_in: float = INF
		for slot: int in crowd.far_count:
			nearest_stand_in = minf(nearest_stand_in, _gap(crowd, crowd.far_places[slot], viewer))
		if crowd.near_count != mini(crowd.spec.hall.max_near, FULL):
			problem = "at x %.0f only %d full figures in a full hall" % [x, crowd.near_count]
		elif nearest_stand_in < farthest_full:
			problem = "at x %.0f a stand-in is %.2f m away while a full figure is %.2f m away" % [
				x, nearest_stand_in, farthest_full]
		else:
			crowd.split(viewer)
			if crowd.near_places != first:
				problem = "at x %.0f splitting twice chose different full figures" % x
		if problem != "":
			break
	room.free()
	return problem


func _gap(crowd: HubTavernCrowd, place: int, viewer: Vector3) -> float:
	var at: Vector3 = crowd.places[place]["position"]
	return Vector2(at.x - viewer.x, at.z - viewer.z).length()


func test_a_crew_over_the_cap_shows_the_cap() -> String:
	var data: Dictionary = _shipped()
	data["hall"]["max_miners"] = 300
	var spec: HubTavernCrowdSpec = HubTavernCrowdSpec.parse(JSON.stringify(data))
	var crowd: HubTavernCrowd = HubTavernCrowd.build(HubRoomSpec.load_shipped(), HubRoom.LAYER_BIT, spec)
	var shown: int = crowd.seat(_roles(500))
	crowd.settle()
	var drawn: int = crowd.multimesh.visible_instance_count + crowd.far.multimesh.visible_instance_count
	crowd.free()
	return "" if shown == 300 and drawn == 300 else "a crew of 500 under a cap of 300 showed %d (%d drawn)" % [shown, drawn]


func test_bad_hall_files_are_refused_with_the_field_named() -> String:
	var cases: Array[Array] = [
		[func(d: Dictionary) -> void: d.erase("hall"), "hall"],
		[func(d: Dictionary) -> void: d["hall"]["max_draw_calls"] = 1, "hall.max_draw_calls"],
		[func(d: Dictionary) -> void: d["hall"]["max_miners"] = 5000, "hall.max_miners"],
		[func(d: Dictionary) -> void: d["hall"]["near_m"] = -1.0, "hall.near_m"],
		[func(d: Dictionary) -> void: d["hall"]["stand_in"] = [], "hall.stand_in"],
		[func(d: Dictionary) -> void: d["hall"]["stand_in"][0]["paint"] = "gold", "hall.stand_in[0].paint"],
		[func(d: Dictionary) -> void: d["standing"]["areas"][1]["spacing_m"] = 0.1, "standing.areas[1].spacing_m"],
		[func(d: Dictionary) -> void: d["standing"]["keep_off"] = "barrels", "standing.keep_off"],
		[func(d: Dictionary) -> void: d["standing"]["areas"][1]["colour"] = 1, "standing.areas[1].colour"],
	]
	for case: Array in cases:
		var data: Dictionary = _shipped()
		(case[0] as Callable).call(data)
		var spec: HubTavernCrowdSpec = HubTavernCrowdSpec.parse(JSON.stringify(data))
		if spec.error == "" or not spec.error.contains(case[1]):
			return "a file breaking %s gave \"%s\"" % [case[1], spec.error]
	var data: Dictionary = _shipped()
	data["standing"]["areas"][1].erase("optional")
	data["standing"]["areas"][1]["floor_area"] = "cellar"
	var planned: Variant = HubTavernPlaces.plan(HubTavernCrowdSpec.parse(JSON.stringify(data)), HubRoomSpec.load_shipped())
	if not planned is String or not (planned as String).contains("standing.areas[1].floor_area"):
		return "a hall area on a missing floor gave %s" % ("places" if not planned is String else planned)
	return ""
