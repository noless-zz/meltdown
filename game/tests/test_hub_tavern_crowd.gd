extends RefCounted

## The rescued miners in the home base's tavern (#1769, part 2 of #1757;
## CRW-1, CRW-2, GFX-2, PRF-1, ARC-3, ARC-4, MP-2): one figure per miner,
## seated at the tables and bar first and then standing on the free floor, in
## an order fixed by the files, all in one draw call; the look and the places
## are data, and nothing here writes the profile or the simulation.

const CROWD_FILE: String = "res://view/hub_tavern_crowd.json"
const ROLES: Array[String] = ["surveyor", "shield_tech", "cargo_rigger", "reactor_hand"]
const VIEW_SCRIPTS: Array[String] = ["res://view/hub_tavern_crowd.gd", "res://view/hub_tavern_crowd_spec.gd",
	"res://view/hub_tavern_places.gd", "res://view/hub_tavern_groups.gd", "res://view/hub_tavern_figure_mesh.gd",
	"res://view/hub_tavern_keep_clear.gd", "res://view/hub_tavern_walkers.gd", "res://view/hub_tavern_walker.gd",
	"res://view/hub_tavern_walker_choices.gd", "res://view/hub_tavern_walk_floor.gd", "res://view/hub_tavern_gait.gd",
	"res://view/hub_tavern_motion_spec.gd", "res://view/hub_tavern_crowd_build.gd", "res://view/hub_tavern_crowd_split.gd"]


func _roles(count: int) -> Array[String]:
	var roles: Array[String] = []
	for i: int in count:
		roles.append(ROLES[(i * 7 + i / 3) % ROLES.size()])
	return roles


func _shipped() -> Dictionary:
	return JSON.parse_string(FileAccess.get_file_as_string(CROWD_FILE))


func test_the_shipped_files_seat_and_stand_at_least_sixty() -> String:
	var spec: HubTavernCrowdSpec = HubTavernCrowdSpec.load_shipped()
	if spec.error != "":
		return "the shipped crowd file is refused: %s" % spec.error
	var planned: Variant = HubTavernPlaces.plan(spec, HubRoomSpec.load_shipped())
	if planned is String:
		return "the shipped files give no places: %s" % planned
	var places: Array = planned
	if places.size() < 60:
		return "%d places, fewer than 60" % places.size()
	var tavern: Rect2 = HubRoomSpec.load_shipped().side_rooms[0]["rect"]
	var left_tavern: bool = false
	for i: int in places.size():
		var place: Dictionary = places[i]
		var seated: bool = float(place["seat"]) > 0.0
		if seated != (i < spec.seats.size()):
			return "place %d is %s; the %d seats come first" % [i, "seated" if seated else "standing", spec.seats.size()]
		var at: Vector2 = Vector2(place["position"].x, place["position"].z)
		if not is_equal_approx(float(place["position"].y), -HubRoomSpec.load_shipped().eye_height):
			return "place %d is not on the floor: %s" % [i, place["position"]]
		var inside: bool = tavern.has_point(at)
		if inside and left_tavern:
			return "place %d is back in the tavern after places outside it: the tavern fills first" % i
		left_tavern = left_tavern or not inside
	for i: int in spec.seats.size():
		if not tavern.has_point(Vector2(places[i]["position"].x, places[i]["position"].z)):
			return "seat %d is outside the tavern" % i
	return ""


func test_a_seat_faces_the_prop_it_names() -> String:
	var spec: HubTavernCrowdSpec = HubTavernCrowdSpec.load_shipped()
	var room: HubRoomSpec = HubRoomSpec.load_shipped()
	var places: Array = HubTavernPlaces.plan(spec, room)
	for i: int in spec.seats.size():
		var target: Vector2 = Vector2.ZERO
		var at: Vector2 = Vector2(places[i]["position"].x, places[i]["position"].z)
		for prop: Dictionary in room.props:
			if prop["id"] == spec.seats[i]["face"]:
				target = HubTavernPlaces.nearest(HubTavernPlaces.footprint(prop), at)
		var forward: Vector3 = Basis(Vector3.UP, float(places[i]["yaw"])) * Vector3.FORWARD
		var towards: Vector2 = (target - at).normalized()
		if Vector2(forward.x, forward.z).dot(towards) < 0.95:
			return "seat %d faces %s, away from %s" % [i, forward, spec.seats[i]["face"]]
	return ""


func test_standing_miners_keep_apart_and_off_the_furniture() -> String:
	var spec: HubTavernCrowdSpec = HubTavernCrowdSpec.load_shipped()
	var room: HubRoomSpec = HubRoomSpec.load_shipped()
	var places: Array = HubTavernPlaces.plan(spec, room)
	var apart: float = float(spec.standing["apart_m"]) - 0.001
	for i: int in places.size():
		var at: Vector2 = Vector2(places[i]["position"].x, places[i]["position"].z)
		for j: int in i:
			var other: Vector2 = Vector2(places[j]["position"].x, places[j]["position"].z)
			if at.distance_to(other) < apart:
				return "places %d and %d stand %.2f m apart" % [j, i, at.distance_to(other)]
		if i < spec.seats.size():
			continue
		for prop: Dictionary in room.props:
			if (str(prop["id"]).begins_with("tavern_table_") or prop["id"] == "tavern_bar") and HubTavernPlaces.footprint(prop).has_point(at):
				return "place %d stands inside %s" % [i, prop["id"]]
	return ""


func test_zero_one_eight_and_sixty_miners_give_that_many_figures() -> String:
	var room: HubRoom = HubRoom.new()
	var problem: String = ""
	if room.crowd == null:
		problem = "the shipped room has no tavern crowd"
	for count: int in [0, 1, 8, 60, 3]:
		if problem != "":
			break
		var roles: Array[String] = _roles(count)
		var seated: int = room.seat_crew(roles)
		room.crowd.settle()  # Seating draws over the next frames (#2584).
		if seated != count or room.crowd.shown() != count or room.crowd.multimesh.visible_instance_count != count:
			problem = "%d miners gave %d figures (%d shown)" % [count, seated, room.crowd.shown()]
		for i: int in count:
			var custom: Color = room.crowd.customs[i]
			var wanted: Color = room.crowd.spec.role_color(roles[i])
			if not Color(custom.r, custom.g, custom.b).is_equal_approx(wanted):
				problem = "figure %d of %d wears %s, not its role %s's %s" % [i, count, custom, roles[i], wanted]
				break
	room.free()
	return problem


func test_the_same_crew_gets_the_same_seating() -> String:
	var first: HubRoom = HubRoom.new()
	var second: HubRoom = HubRoom.new()
	var roles: Array[String] = _roles(60)
	first.seat_crew(roles)
	second.seat_crew(roles.duplicate())
	var problem: String = ""
	for i: int in 60:
		if first.crowd.placed(i) != second.crowd.placed(i):
			problem = "figure %d stands at %s, then at %s" % [i, first.crowd.placed(i), second.crowd.placed(i)]
			break
		if first.crowd.customs[i] != second.crowd.customs[i]:
			problem = "figure %d looks different the second time" % i
			break
	# Seating again, fewer, keeps the first miners where they were.
	if problem == "":
		var kept: Transform3D = first.crowd.placed(4)
		var kept_look: Color = first.crowd.customs[4]
		first.seat_crew(roles.slice(0, 5))
		if first.crowd.placed(4) != kept or first.crowd.customs[4] != kept_look:
			problem = "the fifth miner moved when the crew shrank"
	first.free()
	second.free()
	return problem


func test_a_crew_larger_than_the_places_shows_up_to_them() -> String:
	# The hall's cap (#2536) lifted past the places, so the places are the limit.
	var data: Dictionary = _shipped()
	data["hall"]["max_miners"] = 2000
	var crowd: HubTavernCrowd = HubTavernCrowd.build(HubRoomSpec.load_shipped(), HubRoom.LAYER_BIT,
		HubTavernCrowdSpec.parse(JSON.stringify(data)))
	var places: int = crowd.places.size()
	var seated: int = crowd.seat(_roles(places + 5))
	crowd.free()
	return "" if seated == places else "%d miners for %d places gave %d figures" % [places + 5, places, seated]


func test_sixty_miners_are_one_draw_call_made_with_the_room() -> String:
	var room: HubRoom = HubRoom.new()
	var problem: String = ""
	var before: Dictionary = room.cost()
	var many: MultiMesh = room.crowd.multimesh
	var mesh: Mesh = many.mesh
	var look: Material = room.crowd.material_override
	room.seat_crew(_roles(60))
	var after: Dictionary = room.cost()
	if before != after:
		problem = "seating sixty changed the room's cost from %s to %s" % [before, after]
	elif int(after["draw_calls"]) > HubRoom.MAX_DRAW_CALLS:
		problem = "%d draw calls, over the room's %d" % [after["draw_calls"], HubRoom.MAX_DRAW_CALLS]
	elif room.crowd.multimesh != many or many.mesh != mesh or room.crowd.material_override != look:
		problem = "seating made a new multimesh, mesh or material"
	elif mesh.get_surface_count() != 1 or not room.crowd.material_override is ShaderMaterial:
		problem = "the figure is %d surfaces" % mesh.get_surface_count()
	elif room.crowd.layers != HubRoom.LAYER_BIT or room.crowd.cast_shadow != GeometryInstance3D.SHADOW_CASTING_SETTING_OFF:
		problem = "the crowd is drawn on layers %d with shadows %d" % [room.crowd.layers, room.crowd.cast_shadow]
	room.free()
	return problem


func test_the_figure_mesh_carries_paint_and_part_codes() -> String:
	var spec: HubTavernCrowdSpec = HubTavernCrowdSpec.load_shipped()
	var arrays: Array = HubTavernFigureMesh.build(spec).surface_get_arrays(0)
	var parts: Dictionary[int, bool] = {}
	var role_painted: bool = false
	for uv: Vector2 in arrays[Mesh.ARRAY_TEX_UV] as PackedVector2Array:
		var paint: int = roundi(uv.x)
		if paint != HubTavernCrowdSpec.MAX_PAINTS and paint != HubTavernCrowdSpec.ROLE_DARK \
				and paint != HubTavernCrowdSpec.RANK \
				and (paint < 0 or paint >= spec.paints.size()):
			return "a vertex has paint %d" % paint
		role_painted = role_painted or paint == HubTavernCrowdSpec.MAX_PAINTS
		parts[roundi(uv.y)] = true
	if not role_painted:
		return "no piece wears the role's colour"
	if parts.keys().size() != HubTavernCrowdSpec.PARTS.size():
		return "the figure has parts %s, expected all of %s" % [parts.keys(), HubTavernCrowdSpec.PARTS]
	var vertices: int = (arrays[Mesh.ARRAY_VERTEX] as PackedVector3Array).size()
	if vertices > 1200:
		return "the figure has %d vertices; sixty of them must stay cheap" % vertices
	return ""


func test_bad_files_are_refused_with_the_field_named() -> String:
	var cases: Array[Array] = [
		[func(d: Dictionary) -> void: d.erase("seats"), "seats"],
		[func(d: Dictionary) -> void: d["extra"] = 1, "extra"],
		[func(d: Dictionary) -> void: d["figure"]["hip_m"] = 3.0, "figure.hip_m"],
		[func(d: Dictionary) -> void: d["figure"]["thigh_m"] = 0.95, "figure.thigh_m"],
		[func(d: Dictionary) -> void: d["figure"]["paints"]["role"] = [1, 1, 1], "figure.paints"],
		[func(d: Dictionary) -> void: d["figure"]["pieces"][0]["paint"] = "gold", "figure.pieces[0].paint"],
		[func(d: Dictionary) -> void: d["figure"]["pieces"][1]["part"] = "tail", "figure.pieces[1].part"],
		[func(d: Dictionary) -> void: d["figure"]["pieces"][2]["shape"] = "torus", "figure.pieces[2].shape"],
		[func(d: Dictionary) -> void: d["roles"]["surveyor"] = [2, 0, 0], "roles.surveyor"],
		[func(d: Dictionary) -> void: d["seats"][3]["seat_m"] = 0.0, "seats[3].seat_m"],
		[func(d: Dictionary) -> void: d["standing"]["keep_off"] = "bar", "standing.keep_off"],
		[func(d: Dictionary) -> void: d["standing"]["keep_clear_m"] = -1.0, "standing.keep_clear_m"],
		[func(d: Dictionary) -> void: d["standing"]["path_width_m"] = "wide", "standing.path_width_m"],
		[func(d: Dictionary) -> void: d["standing"]["stations_file"] = 3, "standing.stations_file"],
	]
	for case: Array in cases:
		var data: Dictionary = _shipped()
		(case[0] as Callable).call(data)
		var spec: HubTavernCrowdSpec = HubTavernCrowdSpec.parse(JSON.stringify(data))
		if spec.error == "" or not spec.error.contains(case[1]):
			return "a file breaking %s gave \"%s\"" % [case[1], spec.error]
	var room: HubRoomSpec = HubRoomSpec.load_shipped()
	var room_cases: Array[Array] = [
		[func(d: Dictionary) -> void: d["seats"][0]["face"] = "tavern_table_9", "seats[0].face"],
		[func(d: Dictionary) -> void: d["seats"][1]["position_m"] = [-29.0, 0.0], "seats[1]"],
		[func(d: Dictionary) -> void: d["standing"]["floor_areas"] = ["cellar"], "standing.floor_areas"],
		[func(d: Dictionary) -> void: d["min_places"] = 1900, "min_places"],
		[func(d: Dictionary) -> void: d["standing"]["stations_file"] = "res://xr/no_such_places.json", "standing.stations_file"],
	]
	for case: Array in room_cases:
		var data: Dictionary = _shipped()
		(case[0] as Callable).call(data)
		var planned: Variant = HubTavernPlaces.plan(HubTavernCrowdSpec.parse(JSON.stringify(data)), room)
		if not planned is String or not (planned as String).contains(case[1]):
			return "files breaking %s gave %s" % [case[1], "places" if not planned is String else planned]
	return ""


func test_a_room_without_a_tavern_has_no_crowd() -> String:
	var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(HubRoomSpec.DEFAULT_FILE))
	data.erase("side_rooms")
	data.erase("floor_areas")
	data["stations"][0]["on"] = "coop_board"  # The Crew's board goes with the tavern (#3065).
	for prop: Dictionary in (data["props"] as Array).duplicate():
		if str(prop["id"]).begins_with("tavern"):
			(data["props"] as Array).erase(prop)
	var spec: HubRoomSpec = HubRoomSpec.parse(JSON.stringify(data))
	if spec.error != "":
		return "the room without a tavern is refused: %s" % spec.error
	var room: HubRoom = HubRoom.new(spec)
	var problem: String = "" if room.crowd == null and room.seat_crew(_roles(4)) == 0 else "a room without a tavern shows miners"
	room.free()
	return problem


func test_showing_the_crew_writes_nothing_back() -> String:
	var profile: Profile = Profile.new()
	for i: int in 8:
		profile.crew.append({Profile.CREW_ID: "crew-%d" % (i + 1), Profile.CREW_ROLE: ROLES[i % ROLES.size()]})
	var before: String = profile.to_json()
	var roles: Array[String] = CrewRoster.roles_of(profile)
	var room: HubRoom = HubRoom.new()
	room.seat_crew(roles)
	room.free()
	if profile.to_json() != before:
		return "seating the crew changed the profile"
	# MP-2, ARC-3: the crowd's scripts name no simulation, profile or comfort class.
	for path: String in VIEW_SCRIPTS:
		var source: String = FileAccess.get_file_as_string(path)
		for name: String in ["Profile", "SimState", "LocalSession", "ShipState", "ComfortSettings", "CrewRoster"]:
			if RegEx.create_from_string("\\b%s\\b" % name).search(source) != null:
				return "%s names %s" % [path, name]
	return ""
