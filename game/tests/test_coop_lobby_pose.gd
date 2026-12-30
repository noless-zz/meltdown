extends RefCounted

## How a pilot stands in a base, and the message that says so (#3296, MP-7, MP-10).

const HEADER_BYTES: int = 6


## The room the poses are held to is the one that is drawn, an arm's length wider.
func test_the_room_holds_the_whole_base() -> String:
	var spec: HubRoomSpec = HubRoomSpec.load_shipped()
	if spec.error != "" or spec.floor_areas.is_empty():
		return "the room was not read: %s" % spec.error
	var floor_y: float = -spec.eye_height
	var tall: float = spec.size.y
	for side: Dictionary in spec.side_rooms:
		tall = maxf(tall, (side["size"] as Vector3).y)
	var base: AABB = AABB()
	for area: Dictionary in spec.floor_areas:
		var rect: Rect2 = area["rect"]
		var box: AABB = AABB(Vector3(rect.position.x, floor_y, rect.position.y), Vector3(rect.size.x, tall, rect.size.y))
		base = box if base.size == Vector3.ZERO else base.merge(box)
	var room: AABB = CoopLobbyPose.ROOM
	if not room.encloses(base.grow(0.9)) or not base.grow(1.1).encloses(room):
		return "the base is %s, poses are held to %s" % [base, room]
	return ""


func test_a_pose_arrives_as_it_was_sent() -> String:
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = 3296
	for round_number: int in 300:
		var parts: Array[Transform3D] = []
		for part: int in CoopLobbyPose.PARTS:
			var turn: Quaternion = Quaternion(rng.randf_range(-1.0, 1.0), rng.randf_range(-1.0, 1.0),
				rng.randf_range(-1.0, 1.0), rng.randf_range(-1.0, 1.0)).normalized()
			parts.append(Transform3D(Basis(turn), Vector3(rng.randf_range(-28.0, 4.0), rng.randf_range(-2.0, 6.0),
				rng.randf_range(-15.0, 12.0))))
		var pose: CoopLobbyPose = CoopLobbyPose.of(parts[0], parts[1], parts[2])
		var bytes: PackedByteArray = CoopLobbyPoseMessages.encode(2, 1, round_number, pose)
		var message: Dictionary = CoopLobbyMessages.decode(bytes)
		if message.has("error") or bytes.size() != HEADER_BYTES + 30:
			return "%d bytes: %s" % [bytes.size(), message]
		if message["id"] != 2 or message["base"] != 1 or message["number"] != round_number:
			return "read as %s" % message
		for part: int in CoopLobbyPose.PARTS:
			var got: Transform3D = (message["pose"] as CoopLobbyPose).at(part)
			if got.origin.distance_to(parts[part].origin) > 0.001:
				return "part %d is at %s, not %s" % [part, got.origin, parts[part].origin]
			for axis: int in 3:
				if rad_to_deg(got.basis[axis].angle_to(parts[part].basis[axis])) > 0.25:
					return "part %d is turned %s, not %s" % [part, got.basis, parts[part].basis]
	return ""


func test_a_pose_not_finite_or_outside_is_none() -> String:
	var good: Transform3D = Transform3D()
	for bad: Transform3D in [Transform3D(Basis(), Vector3(NAN, 0.0, 0.0)), Transform3D(Basis(), Vector3(0.0, INF, 0.0)),
			Transform3D(Basis(Vector3(NAN, 0.0, 0.0), Vector3.UP, Vector3.BACK), Vector3.ZERO),
			Transform3D(Basis(Vector3.ZERO, Vector3.ZERO, Vector3.ZERO), Vector3.ZERO),
			Transform3D(Basis(), Vector3(5.0, 0.0, 0.0)), Transform3D(Basis(), Vector3(0.0, -3.0, 0.0))]:
		if CoopLobbyPose.of(bad, good, good) != null or CoopLobbyPose.of(good, bad, good) != null \
				or CoopLobbyPose.of(good, good, bad) != null:
			return "%s was taken" % bad
	return "" if CoopLobbyPose.of(good, good, good) != null else "a good pose was refused"


func test_a_turn_that_is_none_is_refused() -> String:
	var bytes: PackedByteArray = CoopLobbyPoseMessages.encode(2, 1, 1, CoopLobbyPose.new())
	bytes.encode_u32(bytes.size() - 4, 0x3FFFFFFF)  # Three parts at their most.
	return "" if CoopLobbyMessages.decode(bytes).has("error") else "it was read"


func test_a_trembling_hand_is_still_and_a_turned_head_is_not() -> String:
	var still: CoopLobbyPose = CoopLobbyPose.new()
	var near: Transform3D = Transform3D(Basis(Vector3.UP, 0.005), Vector3(0.002, 0.0, 0.002))
	if CoopLobbyPose.of(near, near, near).differs(still):
		return "trembling counts as moving"
	for moved: Transform3D in [Transform3D(Basis(Vector3.UP, 0.05), Vector3.ZERO), Transform3D(Basis(), Vector3(0.0, 0.01, 0.0))]:
		if not CoopLobbyPose.of(moved, Transform3D(), Transform3D()).differs(still) \
				or not CoopLobbyPose.of(Transform3D(), Transform3D(), moved).differs(still):
			return "%s counts as still" % moved
	return ""
