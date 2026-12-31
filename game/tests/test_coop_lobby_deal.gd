extends RefCounted

## Two pilots of a lobby build one list and both approve it (#3335, COOP-8, MP-1,
## MP-4, MP-7, MP-11), over 127.0.0.1, on one network and by room code. The time is
## the test's own: a step is a frame of 1/72 s.

const Poses := preload("res://tests/test_coop_lobby_poses.gd")


func test_host_and_joiner_and_two_joiners_agree() -> String:
	for by_code: bool in [false, true]:
		for pair: Array in [[1, 2], [3, 1], [2, 3]]:
			var party: CoopLobbyParty = CoopLobbyParty.new()
			var problem: String = _open_list(party, [by_code, false], pair[0], pair[1])
			if problem == "":
				problem = _agree(party, pair[0], pair[1])
			var third: CoopLobbyDealDesk = _desk(party, 6 - pair[0] - pair[1])
			if problem == "" and (third.deal != null or third.take_ended() != null):
				problem = "the third pilot has a list too"
			party.stop()
			if problem != "":
				return "players %s, by code %s: %s" % [pair, by_code, problem]
	return ""


## The third and fourth go on as usual, with a list of their own.
func test_two_lists_at_once() -> String:
	var party: CoopLobbyParty = CoopLobbyParty.new()
	var problem: String = _open_list(party, [false, false, true], 1, 2)
	if problem == "":
		_desk(party, 3).open_with(1)
		if not party.until(func() -> bool: return _desk(party, 3).deal == null):
			problem = "player 3 was not told that player 1 is busy"
		elif _desk(party, 3).take_ended().state != CoopLobbyDeal.BUSY:
			problem = "player 3 was told something else"
	if problem == "":
		Poses._stand(party.lobbies()[3], 3, 0.4)
		Poses._stand(party.lobbies()[2], 0, 0.3)
		Poses._run(party, 1.0)
		_desk(party, 4).open_with(3)
		if not party.until(func() -> bool: return _desk(party, 3).is_open()):
			problem = "players 3 and 4 got no list"
		_desk(party, 3).offer(CoopLobbyDealSide.of({"coil": 3}))
	if problem == "":
		problem = _agree(party, 3, 4)
	if problem == "":
		problem = _agree(party, 1, 2)
	party.stop()
	return problem


## Each way a list ends without anything having moved, once told to who is left.
func test_every_way_to_close_is_told_with_its_reason() -> String:
	var ways: Dictionary[String, int] = {"close": CoopLobbyDeal.CLOSED, "go home": CoopLobbyDeal.WENT,
		"leave": CoopLobbyDeal.GONE, "cut": CoopLobbyDeal.GONE, "gather": CoopLobbyDeal.LEAVING,
		"launch": CoopLobbyDeal.LEAVING, "host stops": CoopLobbyDeal.GONE}
	for way: String in ways:
		var party: CoopLobbyParty = CoopLobbyParty.new()
		var problem: String = _open_list(party, [false, false], 2, 3)
		var two: CoopLobbyDealDesk = _desk(party, 2)
		var three: CoopLobbyDealDesk = _desk(party, 3)
		if problem == "":
			problem = _end_by(party, way)
		if problem == "" and not party.until(func() -> bool: return two.deal == null and three.deal == null):
			problem = "it is still open"
		for desk: CoopLobbyDealDesk in [two, three]:
			var ended: CoopLobbyDeal = desk.take_ended() if problem == "" else null
			if problem == "" and (ended == null or ended.state != ways[way] or desk.take_ended() != null):
				problem = "a pilot was told %d" % (ended.state if ended != null else 0)
		if problem == "" and way == "launch" and party.guests.any(
				func(guest: CoopLobbyGuest) -> bool: return guest.lobby.launched == null):
			problem = "the launch did not come"
		if problem == "" and way == "gather":
			Poses._run(party, 1.0)
			two.open_with(3)
			party.until(func() -> bool: return two.deal == null)
			if two.take_ended().state != CoopLobbyDeal.LEAVING:
				problem = "a new list was not refused while the team gathers"
		party.stop()
		if problem != "":
			return "%s: %s" % [way, problem]
	return ""


## What a third pilot or a broken headset sends: the list, the lobby and everyone's
## place stay as they were, and the two can still agree.
func test_the_host_trusts_nothing_a_joiner_sends() -> String:
	var party: CoopLobbyParty = CoopLobbyParty.new()
	var problem: String = _open_list(party, [false, false], 1, 2)
	if problem == "":
		var number: int = _desk(party, 1).deal.number
		var bad: CoopLobbyDealSide = CoopLobbyDealSide.of({"coil": 99})
		var large: CoopLobbyDealSide = CoopDealRig.full_side()
		large.miners.append(large.miners[0])
		var good: PackedByteArray = CoopLobbyDealMessages.encode_side(number, 2, 60, bad)
		var strange: PackedByteArray = good.duplicate()
		strange[14] = 0xff  # In the component's name.
		var whole: Array[PackedByteArray] = [CoopLobbyDealMessages.encode_side(number, 1, 50, bad),
			CoopLobbyDealMessages.encode_side(number + 1, 2, 51, bad),
			CoopLobbyDealMessages.encode_side(number, 2, 52, large), strange,
			CoopLobbyDealMessages.encode_side(number, 2, 0, bad), good.slice(0, 12), good + PackedByteArray([0]),
			PackedByteArray([CoopLobbyMessages.DEAL, CoopLobbyMessages.VERSION, 9, 0, 0, 0, 0]),
			PackedByteArray([CoopLobbyMessages.DEAL]),
			CoopLobbyDealMessages.encode_mark(number, 1, 1, CoopLobbyDealMessages.AGREED),
			CoopLobbyDealMessages.encode_mark(number, 1, 1, CoopLobbyDealMessages.HELD),
			CoopLobbyDealMessages.encode_mark(number, 7, 7, CoopLobbyDealMessages.OWN)]
		var third: Array[PackedByteArray] = whole.duplicate()
		third.append_array([CoopLobbyDealMessages.encode_side(number, 3, 53, bad), good,
			CoopLobbyDealMessages.encode_mark(number, 1, 1, CoopLobbyDealMessages.OWN),
			CoopLobbyDealMessages.encode_close(number, CoopLobbyDeal.CLOSED), CoopLobbyDealMessages.encode_open(0, 200),
			CoopLobbyDealMessages.encode_open(number, 2)])
		for bytes: PackedByteArray in whole:
			party.guests[0]._host.send(0, bytes, ENetPacketPeer.FLAG_RELIABLE)
		for bytes: PackedByteArray in third:
			party.guests[1]._host.send(0, bytes, ENetPacketPeer.FLAG_RELIABLE)
		Poses._run(party, 0.5)
		for id: int in [1, 2]:
			var deal: CoopLobbyDeal = _desk(party, id).deal
			if problem == "" and (deal == null or deal.own_approved or deal.other_approved
					or deal.own.components != {"coil": id} or deal.others.components != {"coil": 3 - id}):
				problem = "the list of player %d was changed" % id
		if problem == "" and (party.host.lobby.players.size() != 3 or party.guests.any(
				func(guest: CoopLobbyGuest) -> bool: return not guest.is_in())):
			problem = "a pilot lost their place: %s" % party.describe()
	if problem == "":
		problem = _agree(party, 1, 2)
	party.stop()
	return problem


## Two lists of four full sides that change all the time, by code, while everyone
## moves and talks: the server's budget drops nothing, and both are agreed after.
func test_the_largest_lists_go_through_the_relays_budget() -> String:
	var party: CoopLobbyParty = CoopLobbyParty.new()
	var problem: String = _open_list(party, [true, true, true], 1, 2)
	if problem == "":
		Poses._stand(party.lobbies()[3], 1, 0.4)
		_desk(party, 3).open_with(4)
		if not party.until(func() -> bool: return _desk(party, 3).deal == null):
			problem = "players 3 and 4 have a list in player 1's base"
		_desk(party, 3).take_ended()
	if problem == "":  # Four in two bases, so that both pairs are in one of their own.
		for index: int in [2, 3]:
			Poses._stand(party.lobbies()[index], 3 if index == 3 else 0, 0.4)
		Poses._run(party, 1.0)
		_desk(party, 3).open_with(4)
		if not party.until(func() -> bool: return _desk(party, 4).is_open()):
			problem = "players 3 and 4 got no list"
	if problem == "":
		_press_and_talk(party, 6.0)
		if party.service.budget.dropped > 0:
			problem = "the server dropped %d packets" % party.service.budget.dropped
	for pair: Array in [[1, 2], [3, 4]]:
		if problem == "":
			problem = _agree(party, pair[0], pair[1])
	if problem == "" and party.service.budget.dropped > 0:
		problem = "the server dropped %d packets while they agreed" % party.service.budget.dropped
	party.stop()
	return problem


## Every player changes one of 200 coils on a full side each frame, moves and
## talks 50 times a second, for `seconds`.
static func _press_and_talk(party: CoopLobbyParty, seconds: float) -> void:
	var frame: PackedByteArray = CoopLobbyParty.plain(0x33, VoiceCapture.BITRATE / 8 / VoiceMessages.FRAMES_PER_SECOND)
	var spoken: int = 0
	var full: CoopLobbyDealSide = CoopDealRig.full_side()
	var from: float = party.now
	while party.now - from < seconds:
		var lobbies: Array[CoopLobby] = party.lobbies()
		for index: int in lobbies.size():
			full.components["scrap_alloy"] = 1 + (full.components["scrap_alloy"] % 200)
			lobbies[index].deal_desk.offer(full)
			Poses._stand(lobbies[index], 1 if index < 2 else 3, sin(party.now * 3.0 + index))
		if (party.now - from) * VoiceMessages.FRAMES_PER_SECOND >= spoken:
			spoken += 1
			party.host.speak(frame)
			for guest: CoopLobbyGuest in party.guests:
				guest.speak(frame)
		party.step()
		OS.delay_msec(1)


## A lobby in which players `one` and `two` have a list: as many coils from each as
## their number, in player `one`'s base, and everyone else there too.
static func _open_list(party: CoopLobbyParty, by_code: Array[bool], one: int, two: int) -> String:
	var problem: String = Poses._open(party, by_code)
	if problem != "":
		return problem
	for lobby: CoopLobby in party.lobbies():
		Poses._stand(lobby, one, 0.1)
	if not party.until(func() -> bool: return party.host.lobby.players.all(
			func(player: CoopLobbyPlayer) -> bool: return player.base == one)):
		return "the team is not in player %d's base" % one
	_desk(party, one).open_with(two)
	if not party.until(func() -> bool: return _desk(party, one).is_open() and _desk(party, two).is_open()):
		return "no list opened"
	for id: int in [one, two]:
		var refused: String = _desk(party, id).offer(CoopLobbyDealSide.of({"coil": id}))
		if refused != "":
			return refused
	if not party.until(func() -> bool: return not _desk(party, one).deal.others.is_empty() \
			and not _desk(party, two).deal.others.is_empty()):
		return "a side did not come over"
	return ""


## Waits until both hold the same list, has both approve it, and "" when both then
## learnt once that it is agreed.
static func _agree(party: CoopLobbyParty, one: int, two: int) -> String:
	var first: CoopLobbyDealDesk = _desk(party, one)
	var second: CoopLobbyDealDesk = _desk(party, two)
	if not party.until(func() -> bool: return first.deal.own.same_as(second.deal.others) \
			and second.deal.own.same_as(first.deal.others)):
		return "the two never held one list"
	var given: CoopLobbyDealSide = first.deal.own
	first.approve()
	if not party.until(func() -> bool: return second.deal.other_approved):
		return "player %d never saw the approval" % two
	Poses._run(party, 0.2)
	if first.deal == null or second.deal == null:
		return "one approval was enough"
	second.approve()
	if not party.until(func() -> bool: return first.deal == null and second.deal == null):
		return "it was never agreed"
	Poses._run(party, 0.2)
	for desk: CoopLobbyDealDesk in [first, second]:
		var ended: CoopLobbyDeal = desk.take_ended()
		if ended == null or ended.state != CoopLobbyDeal.AGREED or desk.take_ended() != null:
			return "a pilot did not learn once that it is agreed"
		if not (ended.own if desk == first else ended.others).same_as(given):
			return "a pilot agreed on another list"
	return ""


static func _end_by(party: CoopLobbyParty, way: String) -> String:
	match way:
		"close":
			_desk(party, 3).close()
		"go home":
			Poses._stand(party.lobbies()[2], 0, 0.1)
		"leave":
			party.guests[1].stop()
		"cut":
			party.host._ids.find_key(3).set_timeout(2, 100, 300)  # ENet's own takes seconds.
			party.guests[1]._host.reset()  # No goodbye: the host has to find out.
			party.guests[1]._end("the link went")
			if not party.until(func() -> bool: return party.host.lobby.players.size() == 2):
				return "the host never gave player 3 up"
		"gather":
			party.host.gather(true)
		"launch":
			party.host.set_ready(true)
			for guest: CoopLobbyGuest in party.guests:
				guest.set_ready(true)
			party.until(func() -> bool: return party.host.lobby.launch_problem() == "")
			if party.host.launch(41, 42) == null:
				return party.host.lobby.refusal
		"host stops":
			party.host.stop()
	return ""


static func _desk(party: CoopLobbyParty, id: int) -> CoopLobbyDealDesk:
	return party.lobbies()[id - 1].deal_desk
