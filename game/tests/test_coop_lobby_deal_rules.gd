extends RefCounted

## The rules of the list two pilots build together (#3335, COOP-8, MP-11), without
## a network (`CoopDealRig`).

const COILS: Dictionary[String, int] = CoopDealRig.COILS
const SEEDS: int = 300
const ROUNDS: int = 60

var _rig: CoopDealRig = CoopDealRig.new()


func test_a_change_on_either_side_takes_back_both_approvals() -> String:
	_rig.open_list()
	for changer: int in [1, 2]:
		_rig.desks[1].approve()
		_rig.flow()
		if not _rig.desks[1].deal.own_approved or not _rig.desks[2].deal.other_approved or _rig.desks[2].deal.own_approved:
			return "player 1's approval is not on both desks"
		_rig.desks[changer].offer(CoopLobbyDealSide.of({"coil": 10 + changer}))
		if _rig.desks[changer].deal.own_approved or _rig.desks[changer].deal.other_approved:
			return "player %d still sees an approval of the list they just changed" % changer
		_rig.flow()
		for id: int in [1, 2]:
			if _rig.desks[id].deal.own_approved or _rig.desks[id].deal.other_approved:
				return "player %d changed their side, and player %d sees an approval" % [changer, id]
	return ""


func test_an_approval_that_crosses_a_change_does_not_count() -> String:
	_rig.open_list()
	_rig.desks[2].approve()
	_rig.flow()
	_rig.desks[1].approve()  # Of the list with 3 coils, while player 2's change is on its way.
	_rig.desks[2].offer(CoopLobbyDealSide.of({"coil": 1}))
	_rig.send(2)
	_rig.send(1)
	_rig.hear_all(2)
	_rig.hear_all(1)
	_rig.flow()
	if _rig.desks[1].deal == null or _rig.desks[1].deal.own_approved or _rig.desks[2].deal.other_approved:
		return "it counted for the changed list"
	var others: Dictionary = _rig.desks[1].deal.others.components
	return "" if others == {"coil": 1} else "player 1 has %s" % others


## The host has both approvals, but one pilot changed their mind before they heard it.
func test_a_change_that_crosses_both_approvals_stops_the_agreement() -> String:
	_rig.open_list()
	_rig.desks[1].approve()
	_rig.flow()
	_rig.desks[2].approve()
	_rig.send(2)
	_rig.hear_all(2)
	_rig.table_steps()
	_rig.desks[2].offer(CoopLobbyDealSide.of({"coil": 1}))
	_rig.deliver_all(1)
	_rig.deliver_all(2)
	if not _rig.desks[1].is_settling():
		return "player 1 does not hold the list both approved"
	if _rig.desks[2].is_settling() or _rig.desks[2].deal.own_approved or _rig.desks[2].deal.other_approved:
		return "player 2 took the approvals of the old list for the new one"
	if _rig.desks[1].offer(CoopLobbyDealSide.of({"coil": 9})) == "":
		return "a held list was changed"
	_rig.flow()
	if _rig.desks[1].deal == null or _rig.desks[2].deal == null or _rig.desks[1].is_settling() or _rig.desks[2].is_settling():
		return "it was agreed, or player 1 still holds it"
	if _rig.desks[1].offer(CoopLobbyDealSide.of({"coil": 9})) != "":
		return "player 1 can change nothing after the agreement was stopped"
	for id: int in [1, 2]:
		_rig.flow()
		_rig.desks[id].approve()
	_rig.flow()
	return _agreed_on({"coil": 9}, {"coil": 1})


## Player 1's word that they hold the first list says nothing about the second.
func test_an_answer_for_one_list_does_not_count_for_the_next() -> String:
	_rig.open_list()
	_rig.desks[1].approve()
	_rig.flow()
	_rig.desks[2].approve()
	_rig.send(2)
	_rig.hear_all(2)
	_rig.table_steps()
	_rig.deliver_all(1)
	_rig.send(1)
	_rig.hear_all(1)  # Player 1 has answered.
	_rig.desks[2].offer(CoopLobbyDealSide.of({"coil": 1}))
	_rig.flow()
	_rig.desks[1].approve()
	_rig.flow()
	_rig.desks[2].approve()
	_rig.send(2)
	_rig.hear_all(2)
	_rig.table_steps()
	_rig.deliver_all(2)
	_rig.send(2)
	_rig.hear_all(2)  # Player 2 has answered for the second list.
	_rig.desks[1].offer(CoopLobbyDealSide.of({"coil": 5}))  # Before they hear of the second approval.
	_rig.flow()
	for id: int in [1, 2]:
		if _rig.desks[id].deal == null:
			return "player %d was told that a list is agreed which player 1 had changed" % id
	return ""


## The host hears a change and an approval of what came of it between two steps.
func test_an_approval_right_after_a_change_is_shown() -> String:
	_rig.open_list()
	_rig.desks[1].approve()
	_rig.flow()
	_rig.desks[1].offer(CoopLobbyDealSide.of({"coil": 2}))
	_rig.desks[1].approve()
	_rig.flow()
	if not _rig.desks[1].deal.own_approved or not _rig.desks[2].deal.other_approved:
		return "it is not on both desks"
	# Two changes at once: the second waits for its turn, and so must the approval.
	var number: int = _rig.desks[1].deal.number
	for change: int in [10, 11]:
		_rig.table.hear(_rig.lobby, 1, CoopLobbyMessages.decode(CoopLobbyDealMessages.encode_side(
			number, 1, change, CoopDealRig.full_side(change))))
		_rig.table_steps()
	_rig.table.hear(_rig.lobby, 1, CoopLobbyMessages.decode(CoopLobbyDealMessages.encode_mark(number, 11,
		_rig.desks[2].deal.own_change, CoopLobbyDealMessages.OWN)))
	_rig.table_steps()
	_rig.deliver_all(2)
	if _rig.desks[2].deal.other_approved or _rig.desks[2].deal.others.components["scrap_alloy"] != 10:
		return "player 2 was sent the second change at once, or an approval of what they do not have"
	_rig.now += 2.0
	_rig.table_steps()
	_rig.deliver_all(2)
	return "" if _rig.desks[2].deal.other_approved and _rig.desks[2].deal.others.components["scrap_alloy"] == 11 \
		else "player 2 never saw the approval"


func test_an_agreed_list_is_learnt_once_and_the_desks_are_free() -> String:
	_rig.open_list()
	_rig.desks[1].approve()
	_rig.desks[2].approve()
	_rig.flow()
	var problem: String = _agreed_on({"coil": 1}, COILS)
	if problem != "":
		return problem
	_rig.now += 1.0
	if not _rig.desks[2].open_with(1):
		return "player 2 cannot open the next list"
	_rig.flow()
	if not _rig.desks[1].is_open() or not _rig.desks[1].deal.is_empty():
		return "the next list did not open, or is not empty"
	return _rig.desks[1].offer(CoopLobbyDealSide.of(COILS))


func test_nothing_is_approved_on_an_empty_list_but_one_side_may_be_empty() -> String:
	_rig.begin()
	if _rig.desks[1].approve() == "" or _rig.desks[1].offer(CoopLobbyDealSide.of(COILS)) == "":
		return "a list that is not open was used"
	_rig.desks[1].open_with(2)
	_rig.flow()
	if _rig.desks[1].approve() == "":
		return "an empty list was approved"
	_rig.table.hear(_rig.lobby, 1, CoopLobbyMessages.decode(CoopLobbyDealMessages.encode_mark(
		_rig.desks[1].deal.number, 0, 0, CoopLobbyDealMessages.OWN)))
	_rig.flow()
	if _rig.desks[2].deal.other_approved:
		return "the host took an approval of an empty list"
	_rig.desks[1].offer(CoopLobbyDealSide.of(COILS))
	_rig.flow()
	_rig.desks[1].approve()
	_rig.desks[2].approve()
	_rig.flow()
	return _agreed_on(COILS, {})


func test_both_asking_at_once_get_one_list_and_a_third_is_told() -> String:
	_rig.begin()
	for asker: int in [1, 2, 3]:
		_rig.desks[asker].open_with(2 if asker != 2 else 1)
	_rig.flow()
	if not _rig.desks[1].is_open() or not _rig.desks[2].is_open() or _rig.desks[1].deal.number != _rig.desks[2].deal.number:
		return "players 1 and 2 have no list together"
	var ended: CoopLobbyDeal = _rig.desks[3].take_ended()
	if ended == null or ended.state != CoopLobbyDeal.BUSY or _rig.desks[3].deal != null:
		return "player 3 was not told that player 2 is busy"
	return ""


## Player 3's base is where 1 and 2 stand: it is neither's own.
func test_only_in_a_base_of_one_of_the_two() -> String:
	_rig.begin()
	_rig.lobby.set_base(3, 3)
	_rig.lobby.set_base(1, 3)
	_rig.lobby.set_base(2, 3)
	for asked: Array in [[1, 2, CoopLobbyDeal.APART], [2, 2, CoopLobbyDeal.APART], [2, 9, CoopLobbyDeal.APART], [1, 3, 0]]:
		_rig.now += 1.0
		_rig.desks[asked[0]].open_with(asked[1])
		_rig.flow()
		var ended: CoopLobbyDeal = _rig.desks[asked[0]].take_ended()
		if (ended.state if ended != null else 0) != asked[2]:
			return "player %d with %d ended with %d" % [asked[0], asked[1], ended.state if ended != null else 0]
	return ""


func test_asking_again_and_again_opens_no_list_after_list() -> String:
	_rig.begin()
	var opened: int = 0
	for _press: int in 40:
		_rig.desks[1].open_with(2)
		_rig.flow()
		opened += 1 if _rig.desks[2].is_open() else 0
		_rig.desks[1].close()
		_rig.flow()
		_rig.now -= 0.4  # Of the 0.48 s the two flows took: a press each 0.08 s.
	return "" if opened >= 5 and opened <= 7 else "%d lists in %.1f s" % [opened, _rig.now]


## Random presses, and every message as late as it likes: a list is only ever
## agreed on both desks or neither, the same on both, and never one a pilot has
## changed since. In the end the two can still agree.
func test_whatever_crosses_both_agree_on_the_same_list_or_neither() -> String:
	var agreements: int = 0
	for run_seed: int in SEEDS:
		var random: RandomNumberGenerator = RandomNumberGenerator.new()
		random.seed = run_seed
		_rig.open_list()
		for _round: int in ROUNDS:
			_rig.now += 0.02
			var id: int = random.randi_range(1, 2)
			match random.randi_range(0, 6):
				0: _rig.desks[id].offer(CoopLobbyDealSide.of({"coil": random.randi_range(1, 4)}))
				1, 2: _rig.desks[id].approve()
				3: _rig.send(id)
				4: _rig.hear_one(id)
				5: _rig.table_steps()
				6: _rig.deliver_one(id)
		_rig.flow()
		if _rig.desks[1].deal != null and _rig.desks[2].deal != null:
			for id: int in [1, 2]:
				_rig.desks[id].approve()
			_rig.flow()
		var one: CoopLobbyDeal = _rig.desks[1].take_ended()
		var two: CoopLobbyDeal = _rig.desks[2].take_ended()
		if one == null or two == null or one.state != CoopLobbyDeal.AGREED or two.state != CoopLobbyDeal.AGREED:
			return "seed %d: not agreed on both desks" % run_seed
		if not one.own.same_as(two.others) or not one.others.same_as(two.own) or one.own_change != two.other_change:
			return "seed %d: they agreed on two lists" % run_seed
		if _rig.desks[1].take_ended() != null or _rig.desks[2].take_ended() != null:
			return "seed %d: it was told twice" % run_seed
		agreements += 1
	return "" if agreements == SEEDS else "%d of %d agreed" % [agreements, SEEDS]


func test_a_full_list_is_passed_on_at_most_as_fast_as_the_rate() -> String:
	_rig.open_list()
	var bytes: int = 0
	for press: int in 200:  # Each 1/20 s for 10 s, straight past the desk's own pace.
		var side: CoopLobbyDealSide = CoopDealRig.full_side(press + 1)
		_rig.table.hear(_rig.lobby, 1, CoopLobbyMessages.decode(CoopLobbyDealMessages.encode_side(
			_rig.desks[1].deal.number, 1, 100 + press, side)))
		_rig.table.step(_rig.lobby, _rig.now)
		for mail: Array in _rig.table.outbox:
			bytes += (mail[1] as PackedByteArray).size() if mail[0] == 2 else 0
		_rig.table.outbox.clear()
		_rig.now += 0.05
	var most: float = CoopLobbyDealMessages.BYTES_PER_SECOND * 10.0 + 8000.0
	return "" if bytes > 20000 and bytes <= most else "%d bytes in 10 s, %d at most" % [bytes, most]


## "" when desks 1 and 2 have each just learnt, once, that this was agreed.
func _agreed_on(one: Dictionary, two: Dictionary) -> String:
	for id: int in [1, 2]:
		var ended: CoopLobbyDeal = _rig.desks[id].take_ended()
		if ended == null or ended.state != CoopLobbyDeal.AGREED or _rig.desks[id].take_ended() != null \
				or _rig.desks[id].deal != null:
			return "player %d did not learn once that it is agreed" % id
		if ended.own.components != (one if id == 1 else two) or ended.others.components != (two if id == 1 else one):
			return "player %d agreed on %s for %s" % [id, ended.own.components, ended.others.components]
	return ""
