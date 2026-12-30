extends RefCounted

## The co-op lobby says where each pilot stands, looks and points (#3296, COOP-7,
## MP-1, MP-2, MP-7, MP-10), over 127.0.0.1, on one network and by room code. The
## time is the test's own: a step is a frame of 1/72 s.

const FRAME_S: float = 1.0 / 72.0
## IPv4 and UDP, which ENet's own count of its datagrams leaves out.
const UDP_BYTES: int = 28


func test_three_pilots_in_two_bases_one_by_code() -> String:
	var party: CoopLobbyParty = CoopLobbyParty.new()
	var problem: String = _open(party, [false, true])
	var all: Array[CoopLobby] = party.lobbies()
	if problem == "":
		for lobby: CoopLobby in all:
			_stand(lobby, 1 if lobby.my_id != 3 else 0, lobby.my_id * 0.1)
		if not party.until(func() -> bool: return _sees(all, [[2], [1], []])):
			problem = "with player 2 at player 1's: %s" % _seen(all)
	if problem == "" and not party.until(func() -> bool: return all.all(
			func(lobby: CoopLobby) -> bool: return lobby.find(2).base == 1 and lobby.find(3).base == 3)):
		problem = "somebody has another base for player 2 or 3"
	if problem == "":
		_run(party, 1.5)
		if all[2].poses.newest(1) != null or all[2].poses.newest(2) != null:
			problem = "a pilot in another base was sent a pose"
		var head: Vector3 = all[1].poses.newest(1).places[CoopLobbyPose.HEAD]
		if problem == "" and head.distance_to(Vector3(0.1, 0.0, 0.0)) > 0.001:
			problem = "player 2 sees player 1's head at %s" % head
	if problem == "":  # The one by code comes too, and then player 2 goes home.
		_stand(all[2], 1, 0.3)
		if not party.until(func() -> bool: return _sees(all, [[2, 3], [1, 3], [1, 2]])):
			problem = "all in one base: %s" % _seen(all)
	if problem == "":
		_stand(all[1], 0, 0.2)
		var left_at: float = party.now
		if not party.until(func() -> bool: return _sees(all, [[3], [], [1]])):
			problem = "player 2 went home: %s" % _seen(all)
		elif party.now - left_at > 1.0:
			problem = "it took %.1f s until player 2 was gone from view" % (party.now - left_at)
	party.stop()
	return problem


## Also after a visit, once everybody is home.
func test_a_lobby_where_nobody_visits_sends_no_pose() -> String:
	var party: CoopLobbyParty = CoopLobbyParty.new()
	var problem: String = _open(party, [false, false])
	var all: Array[CoopLobby] = party.lobbies()
	if problem == "":
		_wave(party, 0, 2.0)
		for lobby: CoopLobby in all:
			if lobby.poses._number != 0:
				problem = "player %d sent %d poses" % [lobby.my_id, lobby.poses._number]
	if problem == "":
		_wave(party, 1, 1.0)
		if all[0].poses._number == 0 or all[2].poses._number == 0:
			problem = "nothing was sent during the visit"
		_wave(party, 0, 1.0)
		var sent: Array = all.map(func(lobby: CoopLobby) -> int: return lobby.poses._number)
		_wave(party, 0, 2.0)
		if problem == "" and sent != all.map(func(lobby: CoopLobby) -> int: return lobby.poses._number):
			problem = "poses are still sent after everyone went home"
	party.stop()
	return problem


func test_moving_ten_a_second_still_one_and_silent_gone() -> String:
	var party: CoopLobbyParty = CoopLobbyParty.new()
	var problem: String = _open(party, [false])
	var guest: CoopLobbyGuest = party.guests[0]
	if problem == "":
		_wave(party, 1, 1.0)
		var before: int = guest.lobby.poses._number
		_wave(party, 1, 5.0)
		var moving: int = guest.lobby.poses._number - before
		if moving < 40 or moving > 50:
			problem = "%d poses in 5 s of moving" % moving
		_run(party, 1.0)
		before = guest.lobby.poses._number
		_run(party, 5.0)
		if problem == "" and absi(guest.lobby.poses._number - before - 5) > 1:
			problem = "%d poses in 5 s of standing still" % (guest.lobby.poses._number - before)
		if problem == "" and not _sees(party.lobbies(), [[2], [1]]):
			problem = "a still pilot went from view: %s" % _seen(party.lobbies())
	if problem == "":
		party.guests.clear()  # Its headset stops: no poll, no goodbye.
		_run(party, 1.9)
		if party.host.lobby.poses.present(party.host.lobby) != [2]:
			problem = "gone after 1.9 s"
		_run(party, 1.2)
		if problem == "" and not party.host.lobby.poses.present(party.host.lobby).is_empty():
			problem = "still in view after 3.1 s"
	guest.stop()
	party.stop()
	return problem


## Raw bytes from a joiner cost nobody their place, and a pose names its sender.
func test_a_joiner_cannot_pose_as_another_or_break_the_lobby() -> String:
	var party: CoopLobbyParty = CoopLobbyParty.new()
	var problem: String = _open(party, [false, false])
	var all: Array[CoopLobby] = party.lobbies()
	if problem == "":
		_stand(all[0], 0, 0.1)
		_stand(all[2], 1, 0.3)
		party.until(func() -> bool: return _sees(all, [[3], [], [1]]))
		var peer: ENetPacketPeer = party.guests[0]._host
		for bytes: PackedByteArray in [PackedByteArray([1]), PackedByteArray([11, CoopLobbyMessages.VERSION, 3]),
				CoopLobbyPoseMessages.encode(3, 1, 900, _pose(0.7))]:
			peer.send(CoopLobbyPoses.CHANNEL, bytes, CoopLobbyPoses.FLAGS)
		if not party.until(func() -> bool: return all[2].poses.present(all[2]).has(2)):
			problem = "the good pose never came: %s" % _seen(all)
		elif absf(all[0].poses.newest(3).places[0].x - 0.3) > 0.001 or absf(all[2].poses.newest(2).places[0].x - 0.7) > 0.001:
			problem = "it was taken as player 3's"
	if problem == "":
		var to_guest: ENetPacketPeer = party.host._ids.find_key(3)
		to_guest.send(CoopLobbyPoses.CHANNEL, PackedByteArray([11, 0, 1]), CoopLobbyPoses.FLAGS)
		_run(party, 0.5)
		if party.guests[1].problem != "" or not party.guests[1].is_in():
			problem = "a bad pose ended the lobby: %s" % party.guests[1].problem
	party.stop()
	return problem


func test_visitors_are_home_when_their_host_leaves() -> String:
	var party: CoopLobbyParty = CoopLobbyParty.new()
	var problem: String = _open(party, [false, false])
	var all: Array[CoopLobby] = party.lobbies()
	if problem == "":
		_stand(all[0], 2, 0.1)
		_stand(all[2], 2, 0.3)
		_stand(all[1], 0, 0.2)
		if not party.until(func() -> bool: return _sees(all, [[2, 3], [1, 3], [1, 2]])):
			problem = "at player 2's: %s" % _seen(all)
	if problem == "":
		party.guests[0].stop()
		party.guests.remove_at(0)
		if not party.until(func() -> bool: return all[2].players.size() == 2 and _sees([all[0], all[2]], [[], []])):
			problem = "after player 2 left: %s" % _seen(all)
		_run(party, 0.5)
		var sent: int = all[2].poses._number
		_run(party, 2.0)
		if problem == "" and (all[2].poses.here(all[2]) != 3 or all[2].find(3).base != 3 or all[0].find(1).base != 1
				or all[2].poses._number != sent):
			problem = "a visitor is not home, or goes on sending"
	party.stop()
	return problem


## Four in one base, all moving, by what really left each socket
## (MP-7); the server's budget holds back nothing.
func test_four_in_one_base_stay_inside_the_rates() -> String:
	for by_code: bool in [false, true]:
		var party: CoopLobbyParty = CoopLobbyParty.new()
		var problem: String = _open(party, [by_code, by_code, by_code])
		if problem == "":
			_wave(party, 1, 1.0)
			_bytes(party, by_code)
			_wave(party, 1, 5.0)
			var sent: Array[int] = _bytes(party, by_code)
			for index: int in sent.size():
				var kbps: float = sent[index] * 8.0 / 5.0 / 1000.0
				if problem == "" and (kbps >= (60.0 if index == 0 else 8.0) or kbps < 3.0):
					problem = "player %d sends %.1f kbps" % [index + 1, kbps]
			if problem == "" and not _sees(party.lobbies(), [[2, 3, 4], [1, 3, 4], [1, 2, 4], [1, 2, 3]]):
				problem = "not everyone is seen: %s" % _seen(party.lobbies())
			if problem == "" and party.service.budget.dropped > 0:
				problem = "the server dropped %d packets" % party.service.budget.dropped
		party.stop()
		if problem != "":
			return "by code %s: %s" % [by_code, problem]
	return ""


## Opens a lobby whose joiners come one after the other, `by_code` or not, so
## that they are players 2, 3 and 4. The time runs from then on.
static func _open(party: CoopLobbyParty, by_code: Array[bool]) -> String:
	var problem: String = party.open()
	if problem == "" and by_code.has(true):
		problem = party.open_room()
	party.step_s = FRAME_S
	for index: int in by_code.size():
		if problem != "":
			break
		var guest: CoopLobbyGuest = party.join(PackedByteArray(), by_code[index])
		if not party.until(func() -> bool: return guest.is_in() and party.lobbies().all(
				func(lobby: CoopLobby) -> bool: return lobby.players.size() == index + 2)):
			problem = "joiner %d was not let in: %s" % [index + 2, party.describe()]
	return problem


static func _run(party: CoopLobbyParty, seconds: float) -> void:
	for frame: int in ceili(seconds / FRAME_S):
		party.step()
		OS.delay_msec(1)


## Everyone in the base of player `base` (0: each in their own) moves for `seconds`.
static func _wave(party: CoopLobbyParty, base: int, seconds: float) -> void:
	for frame: int in ceili(seconds / FRAME_S):
		for lobby: CoopLobby in party.lobbies():
			_stand(lobby, base, sin(party.now * 3.0 + lobby.my_id))
		party.step()
		OS.delay_msec(1)


static func _stand(lobby: CoopLobby, base: int, x: float) -> void:
	var place: Transform3D = Transform3D(Basis(), Vector3(x, 0.0, 0.0))
	lobby.poses.stand(base, place, place, place)


static func _pose(x: float) -> CoopLobbyPose:
	var pose: CoopLobbyPose = CoopLobbyPose.new()
	pose.places[CoopLobbyPose.HEAD] = Vector3(x, 0.0, 0.0)
	return pose


## Whether each lobby has just the pilots of `wanted` in view.
static func _sees(lobbies: Array[CoopLobby], wanted: Array) -> bool:
	for index: int in lobbies.size():
		if lobbies[index].poses.present(lobbies[index]) != Array(wanted[index], TYPE_INT, "", null):
			return false
	return true


static func _seen(lobbies: Array[CoopLobby]) -> String:
	return "; ".join(PackedStringArray(lobbies.map(func(lobby: CoopLobby) -> String:
		return "player %d sees %s" % [lobby.my_id, lobby.poses.present(lobby)])))


## What each player's socket has sent since this was last asked, the host's first:
## by code that is the one to the room server.
static func _bytes(party: CoopLobbyParty, by_code: bool) -> Array[int]:
	var connections: Array[ENetConnection] = []
	if by_code:
		for relay: CoopRelay in party.relays:
			connections.append((relay.host.room if relay.host != null else relay.join.room)._connection)
	else:
		connections.append(party.host._connection)
		for guest: CoopLobbyGuest in party.guests:
			connections.append(guest._connection)
	var sent: Array[int] = []
	for connection: ENetConnection in connections:
		sent.append(int(connection.pop_statistic(ENetConnection.HOST_TOTAL_SENT_DATA)
			+ UDP_BYTES * connection.pop_statistic(ENetConnection.HOST_TOTAL_SENT_PACKETS)))
	return sent
