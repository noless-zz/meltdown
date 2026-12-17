extends RefCounted

## The larger tavern (#2418, for #2297; CRW-1, CRW-2, GFX-2, PRF-1, ARC-4):
## every rescued miner stands or sits inside the tavern, none in the main room
## where they hid the Co-op station's panel, and a full tavern is still the
## one instanced draw call it was at sixty.

## The fewest miners the tavern must hold on its own.
const HOLDS: int = 200


func test_every_place_is_inside_the_tavern() -> String:
	var room: HubRoomSpec = HubRoomSpec.load_shipped()
	var planned: Variant = HubTavernPlaces.plan(HubTavernCrowdSpec.load_shipped(), room)
	if planned is String:
		return "the shipped files give no places: %s" % planned
	var places: Array = planned
	if places.size() < HOLDS:
		return "the tavern holds %d miners, fewer than %d" % [places.size(), HOLDS]
	var tavern: Rect2 = room.side_rooms[0]["rect"]
	var main: Rect2 = HubRoomSide.main_rect(room)
	for i: int in places.size():
		var at: Vector2 = Vector2(places[i]["position"].x, places[i]["position"].z)
		if not tavern.has_point(at) or main.has_point(at):
			return "place %d at %s is outside the tavern" % [i, at]
	return ""


func test_the_crowd_stands_only_on_the_tavern_floor() -> String:
	var spec: HubTavernCrowdSpec = HubTavernCrowdSpec.load_shipped()
	var room: HubRoomSpec = HubRoomSpec.load_shipped()
	for area: Dictionary in spec.standing["areas"]:
		for floor: Dictionary in room.floor_areas:
			if floor["id"] == area["floor_area"] and floor["room"] != "tavern":
				return "the crowd stands on \"%s\", in the %s room" % [floor["id"], floor["room"]]
	return ""


func test_a_full_tavern_costs_what_an_empty_one_does() -> String:
	var room: HubRoom = HubRoom.new()
	var before: Dictionary = room.cost()
	var roles: Array[String] = []
	for i: int in room.crowd.places.size() + 10:
		roles.append(["surveyor", "shield_tech", "cargo_rigger", "reactor_hand"][i % 4])
	var shown: int = room.seat_crew(roles)
	var after: Dictionary = room.cost()
	# A full hall shows up to the crowd file's cap (#2536).
	var places: int = mini(room.crowd.places.size(), room.crowd.spec.hall.max_miners)
	room.free()
	if shown != places:
		return "a crew of %d showed %d figures among %d places" % [roles.size(), shown, places]
	return "" if before == after else "a full tavern changed the room's cost from %s to %s" % [before, after]
