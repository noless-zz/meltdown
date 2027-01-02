extends RefCounted

## A list closed before the host has given it its number (#3373, COOP-8, MP-1, MP-6):
## it closes as soon as the number comes. By `CoopDealRig.frame`, 150 ms one way;
## player 1 is the host's own pilot, 2 and 3 are joiners.

const ONE_WAY_S: float = 0.15
## Longer than anything said in answer to a press takes, there and back twice.
const SETTLED_S: float = 1.0
const PAIRS: Array[Array] = [[1, 2], [2, 1], [2, 3]]
const SEEDS: int = 400
const ROUNDS: int = 80

var _rig: CoopDealRig = CoopDealRig.new()


func test_it_closes_when_the_number_comes_and_takes_nothing_before() -> String:
	for pair: Array in PAIRS:
		_begin_at(pair[0])
		var own: CoopLobbyDealDesk = _rig.desks[pair[0]]
		_ask_and_close(pair[0], pair[1])
		var from: float = _rig.now
		while own.deal != null and _rig.now - from < 2.0:
			if own.is_open() or own.offer(CoopLobbyDealSide.of(CoopDealRig.COILS)) == "" or own.approve() == "":
				return "%s: the closed list was used" % [pair]
			if own.deal.number != 0:
				own.close()  # Pressed again: nothing more comes of it.
			_rig.frame(ONE_WAY_S)
		# One round trip for the number and one for the closing; the host's pilot has neither.
		var most: float = 0.05 if pair[0] == 1 else 4.0 * ONE_WAY_S + 0.1
		if _rig.now - from > most:
			return "%s: it closed after %.2f s" % [pair, _rig.now - from]
		_wait(SETTLED_S)
		var problem: String = _closed_once(pair[0])
		if problem == "":
			problem = _closed_once(pair[1])
		if problem == "" and _rig.table.dropped > 0:
			problem = "%d messages counted for nothing" % _rig.table.dropped
		if problem != "":
			return "%s: %s" % [pair, problem]
	return ""


## With the same pilot and with another one.
func test_the_next_list_is_untouched_by_the_closed_one() -> String:
	for next: Array in [[1, 2, 2], [1, 2, 3], [2, 1, 1], [2, 1, 3], [2, 3, 3], [2, 3, 1]]:
		_begin_at(next[0])
		var own: CoopLobbyDealDesk = _rig.desks[next[0]]
		own.open_with(next[1])
		own.close()
		_wait(2.0 * ONE_WAY_S + 0.05)  # The number is there by now, and the host was asked to close it.
		_wait(2.0 * ONE_WAY_S + 0.05)
		own.take_ended()
		if next[0] == 1:
			_wait(CoopLobbyDealTable.ASK_GAP_S)  # Who asks sooner is told so (#3335).
		if not own.open_with(next[2]):
			return "%s: no new list can be asked for" % [next]
		_wait(SETTLED_S)
		var problem: String = _share_a_list(next[0], next[2])
		if problem == "" and own.take_ended() != null:
			problem = "the new list ended too"
		if problem == "":
			problem = own.offer(CoopLobbyDealSide.of(CoopDealRig.COILS))
		_wait(SETTLED_S)
		if problem == "" and _rig.desks[next[2]].deal.others.components != CoopDealRig.COILS:
			problem = "the new list cannot be filled"
		if problem != "":
			return "%s: %s" % [next, problem]
	return ""


## The other pilot asks some frames before (fewer than 0) or after, so that the questions
## cross. The host's own pilot has closed theirs before the joiner's question arrives.
func test_the_one_list_of_two_that_asked_is_closed() -> String:
	var crossings: int = 0
	for pair: Array in PAIRS:
		var own: int = pair[0]
		var other: int = pair[1]
		for frames: int in range(-20, 21, 2):
			_begin_at(own)
			if frames < 0:
				_rig.desks[other].open_with(own)
			else:
				_ask_and_close(own, other)
			for _frame: int in absi(frames):
				_rig.frame(ONE_WAY_S)
			if _rig.desks[other].take_ended() != null:
				continue  # They have seen the first list end: a new question is a new list.
			# Refused when the first question is there already: then nothing crosses.
			if not (_ask_and_close(own, other) if frames < 0 else _rig.desks[other].open_with(own)):
				continue
			crossings += 1
			_wait(SETTLED_S)
			for id: int in pair:
				var problem: String = _closed_once(id)
				if problem != "":
					return "%s, %d frames later: %s" % [pair, frames, problem]
	return "" if crossings > 30 else "only %d questions crossed" % crossings


## Player 2 closes what they asked player 3 for, while player 1 asks them: player 1's
## list is another one and stays, and player 3's does not come up when it is over.
func test_a_third_pilots_list_is_not_closed_in_its_place() -> String:
	_begin_at(2)
	_rig.desks[1].open_with(2)
	_rig.desks[2].open_with(3)
	_rig.desks[2].close()
	_wait(SETTLED_S)
	var problem: String = _share_a_list(1, 2)
	var ended: CoopLobbyDeal = _rig.desks[2].take_ended()
	if problem == "" and (ended == null or ended.other != 3 or ended.state != CoopLobbyDeal.CLOSED):
		problem = "player 2 was not told that their own list is closed"
	if problem != "":
		return problem
	_begin_at(2)
	_rig.desks[1].open_with(2)
	_rig.desks[2].open_with(3)
	_rig.desks[2].close()
	_rig.frame(ONE_WAY_S)
	_rig.desks[1].close()  # Before player 2's question is at the host.
	_wait(SETTLED_S)
	for id: int in [1, 2, 3]:
		if _rig.desks[id].deal != null:
			return "player %d has a list that was closed" % id
	return ""


func test_a_cut_before_the_number_ends_it_with_that_reason() -> String:
	_rig.begin()
	_rig.desks[2].open_with(1)
	_rig.desks[2].close()
	_rig.desks[2].end(CoopLobbyDeal.GONE)
	var ended: CoopLobbyDeal = _rig.desks[2].take_ended()
	if ended == null or ended.state != CoopLobbyDeal.GONE or _rig.desks[2].deal != null:
		return "it did not end as gone"
	_rig.desks[2].open_with(1)
	_wait(SETTLED_S)
	return _share_a_list(1, 2)  # The next one is not closed with it.


## Random presses, every message as late as it likes, among two pilots and among three.
## In the end everyone agrees on who has a list with whom, and whoever closed one has
## been told that it ended.
func test_whatever_crosses_everyone_agrees_on_which_lists_are_open() -> String:
	var open: int = 0
	var early: int = 0
	for run_seed: int in SEEDS:
		var random: RandomNumberGenerator = RandomNumberGenerator.new()
		random.seed = run_seed
		var pilots: int = 2 + run_seed % 2
		var ends: Dictionary[int, int] = {1: 0, 2: 0, 3: 0}
		## Player id to how many lists of theirs had to end at least.
		var due: Dictionary[int, int] = {1: 0, 2: 0, 3: 0}
		_begin_at(2)
		for _round: int in ROUNDS:
			_rig.now += 0.05
			var id: int = random.randi_range(1, pilots)
			var desk: CoopLobbyDealDesk = _rig.desks[id]
			match random.randi_range(0, 8):
				0, 1: desk.open_with(1 + (id - 1 + random.randi_range(1, pilots - 1)) % pilots)
				2:
					if desk.deal != null:
						early += 1 if desk.deal.number == 0 else 0
						desk.close()
						due[id] = ends[id] + 1
				3: desk.offer(CoopLobbyDealSide.of({"coil": random.randi_range(1, 4)}))
				4: desk.approve()
				5: _rig.send(id)
				6: _rig.hear_one(id)
				7: _rig.table_steps()
				8: _rig.deliver_one(id)
			while desk.take_ended() != null:
				ends[id] += 1
		_rig.flow()
		for id: int in [1, 2, 3]:
			while _rig.desks[id].take_ended() != null:
				ends[id] += 1
			if ends[id] < due[id]:
				return "seed %d: what player %d closed did not end" % [run_seed, id]
			var deal: CoopLobbyDeal = _rig.desks[id].deal
			if deal == null:
				continue
			open += 1
			var problem: String = _share_a_list(id, deal.other)
			if problem != "":
				return "seed %d: %s" % [run_seed, problem]
	return "" if open > 50 and early > 50 else "only %d lists stayed open and %d were closed early" % [open, early]


## Everyone in the base of player `base`, who may then deal with both others.
func _begin_at(base: int) -> void:
	_rig.begin()
	for id: int in [1, 2, 3]:
		_rig.lobby.set_base(id, base)


func _ask_and_close(id: int, other: int) -> bool:
	if not _rig.desks[id].open_with(other):
		return false
	_rig.desks[id].close()
	return true


func _wait(seconds: float) -> void:
	var from: float = _rig.now
	while _rig.now - from < seconds:
		_rig.frame(ONE_WAY_S)


func _closed_once(id: int) -> String:
	var desk: CoopLobbyDealDesk = _rig.desks[id]
	if desk.deal != null:
		return "player %d still has a list" % id
	var ended: CoopLobbyDeal = desk.take_ended()
	if ended == null or ended.state != CoopLobbyDeal.CLOSED or desk.take_ended() != null:
		return "player %d was not told once that it is closed" % id
	return ""


## "" when the two have one open list, with each other.
func _share_a_list(one: int, two: int) -> String:
	for id: int in [one, two]:
		var deal: CoopLobbyDeal = _rig.desks[id].deal
		if deal == null or not _rig.desks[id].is_open() or deal.other != one + two - id:
			return "player %d has no open list with player %d" % [id, one + two - id]
	return "" if _rig.desks[one].deal.number == _rig.desks[two].deal.number else "players %d and %d have two lists" % [one, two]
