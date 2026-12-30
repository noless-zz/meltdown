extends RefCounted

## What the co-op lobby's poses do with one headset's own and with those that come
## (#3296, MP-7, MP-10), without a network; `test_coop_lobby_poses` has that.


func test_a_pose_to_blend_from_but_none_after_a_break() -> String:
	var lobby: CoopLobby = _lobby()
	var poses: CoopLobbyPoses = lobby.poses
	_hear(lobby, 2, 1, 1, 0.1, 10.0)
	if poses.before(2) != poses.newest(2):
		return "a pilot who has just come slides in"
	_hear(lobby, 2, 1, 2, 0.2, 10.1)
	if not is_equal_approx(poses.before(2).places[0].x, 0.1) or not is_equal_approx(poses.newest(2).places[0].x, 0.2):
		return "the two poses are not the last two"
	poses.pass_time(10.15)
	if absf(poses.since(2) - 0.05) > 0.001:
		return "the newest is %.3f s old" % poses.since(2)
	_hear(lobby, 2, 1, 3, 0.9, 13.2)
	if poses.before(2) != poses.newest(2):
		return "a pilot who was gone from view slides back"
	_hear(lobby, 2, 2, 4, 0.5, 13.3)
	if poses.before(2) != poses.newest(2) or not poses.present(lobby).is_empty():
		return "a pilot slides from one base to another, or is seen from it"
	return ""


func test_old_bad_and_unknown_poses_are_dropped() -> String:
	var lobby: CoopLobby = _lobby()
	var poses: CoopLobbyPoses = lobby.poses
	_hear(lobby, 2, 1, 65535, 0.1, 1.0)
	if not _hear(lobby, 2, 1, 0, 0.2, 1.1):
		return "the number after the last one counts as old"
	var bad: Array[bool] = [_hear(lobby, 2, 1, 65535, 0.3, 1.2), _hear(lobby, 2, 1, 0, 0.3, 1.2),
		_hear(lobby, 9, 1, 1, 0.3, 1.2), _hear(lobby, 2, 9, 1, 0.3, 1.2), _hear(lobby, 1, 1, 1, 0.3, 1.2),
		_hear(lobby, 2, 1, 1, 20.0, 1.2)]
	if bad.has(true) or poses.dropped != bad.size():
		return "taken: %s, dropped %d" % [bad, poses.dropped]
	if not is_equal_approx(poses.newest(2).places[0].x, 0.2):
		return "a dropped pose is shown"
	if poses.stand(1, Transform3D(Basis(), Vector3(NAN, 0.0, 0.0)), Transform3D(), Transform3D()):
		return "the own pilot's broken pose was taken"
	return ""


func test_the_host_passes_a_flood_on_at_its_own_pace() -> String:
	var lobby: CoopLobby = _lobby()
	var passed: int = 0
	var last: int = 0
	for number: int in range(1, 501):
		_hear(lobby, 2, 1, number, 0.0, number * 0.002)
		var due: Dictionary[int, PackedByteArray] = lobby.poses.take_round(lobby)
		if due.has(2):
			passed += 1
			last = CoopLobbyMessages.decode(due[2])["number"]
	if passed > 13 or passed < 10:
		return "%d of 500 poses in a second were passed on" % passed
	lobby.poses.pass_time(1.2)
	var rest: Dictionary[int, PackedByteArray] = lobby.poses.take_round(lobby)
	if last != 500 and (not rest.has(2) or CoopLobbyMessages.decode(rest[2])["number"] != 500):
		return "the last pose was not passed on"
	return "" if lobby.poses.take_round(lobby).is_empty() else "a pose is passed on twice"


func test_a_pose_takes_the_relays_lane_that_is_never_held_back() -> String:
	var lane: int = RelayFrames.lane(CoopLobbyPoses.CHANNEL, CoopLobbyPoseMessages.encode(1, 1, 1, _pose(0.0)), 1)
	if lane != RelayFrames.UNSEQUENCED_LANE or RelayFrames.lane_flags(lane) != ENetPacketPeer.FLAG_UNSEQUENCED:
		return "it goes on lane %d" % lane
	if RelayFrames.lane(0, CoopLobbyMessages.encode_ready(true), 1) == lane:
		return "the lobby's messages share the lane"
	return ""


## At once, and not only with the next second's word of a still pilot.
func test_a_still_pilot_tells_someone_new_where_they_are() -> String:
	var lobby: CoopLobby = _lobby()
	lobby.players.append(CoopLobbyPlayer.new(3, "Pilot 3"))
	lobby.poses.stand(0, Transform3D(), Transform3D(), Transform3D())
	lobby.poses.pass_time(5.0)
	if lobby.poses.take_due(lobby).is_empty() or not lobby.poses.take_due(lobby).is_empty():
		return "the visitor is not told once"
	lobby.players[2].base = 1
	lobby.poses.pass_time(5.2)
	if lobby.poses.take_due(lobby).is_empty():
		return "the second visitor has to wait"
	lobby.poses.pass_time(5.4)
	return "" if lobby.poses.take_due(lobby).is_empty() else "a still pilot is told of again too soon"


func test_a_pilot_met_again_after_a_visit_starts_afresh() -> String:
	var lobby: CoopLobby = _lobby()
	_hear(lobby, 2, 1, 1, 0.1, 10.0)
	for base: int in [2, 1]:
		lobby.poses.stand(base, Transform3D(), Transform3D(), Transform3D())
	if not lobby.poses.present(lobby).is_empty():
		return "a pose from before the visit is still shown"
	_hear(lobby, 2, 1, 2, 0.9, 10.5)
	return "" if lobby.poses.before(2) == lobby.poses.newest(2) else "the pilot slides from where they stood before"


func test_the_lobby_names_no_base_of_one_who_left() -> String:
	var lobby: CoopLobby = CoopLobby.new()
	for name: String in ["A", "B"]:
		lobby.join(name, CoopLobbyParty.ship())
	if not lobby.set_base(1, 2) or lobby.set_base(1, 2) or lobby.set_base(1, 7) or lobby.set_base(7, 1):
		return "a base is taken wrongly"
	lobby.leave(2)
	return "" if lobby.find(1).base == 1 else "player 1 is in the base of player %d" % lobby.find(1).base


static func _pose(x: float) -> CoopLobbyPose:
	var pose: CoopLobbyPose = CoopLobbyPose.new()
	pose.places[CoopLobbyPose.HEAD] = Vector3(x, 0.0, 0.0)
	return pose


## A lobby of players 1, whose headset this is, and 2, who visits them.
static func _lobby() -> CoopLobby:
	var lobby: CoopLobby = CoopLobby.new()
	lobby.my_id = 1
	for id: int in [1, 2]:
		lobby.players.append(CoopLobbyPlayer.new(id, "Pilot %d" % id))
	lobby.players[1].base = 1
	return lobby


static func _hear(lobby: CoopLobby, id: int, base: int, number: int, x: float, now: float) -> bool:
	lobby.poses.pass_time(now)
	return lobby.poses.hear(lobby, id, {"base": base, "number": number, "pose": _pose(x)})
