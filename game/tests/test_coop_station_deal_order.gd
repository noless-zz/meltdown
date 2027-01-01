extends RefCounted

## The words of a deal between two saves when the team's leaving crosses them, or one is
## lost or late (#3336, COOP-8, MP-8). Without a network: a test carries each word over.
## Pilot 0 goes first in a deal, pilot 1 second.

const DealPair := preload("res://tests/deal_pair.gd")

var _pair: DealPair
var _hubs: Array[HubWiringBase]


func test_the_second_does_nothing_more_once_asked() -> String:
	_begin()
	var aside: Array[Dictionary] = _until_aside()
	var before: Array[String] = _pair.goods(1)
	_gather_and_not(0)  # Only the first saw it, and asks anew.
	_carry(0)
	_hear(1, aside)
	_carry(1)
	if _pair.goods(1) != before or not _pair.pilots[1].deals.is_empty():
		return _done("the second did the deal after it had answered that it has not")
	_talk()
	return _done(_ends("back_later", ["nothing"]))


func test_the_first_asks_again_when_only_the_second_saw_the_team_leave() -> String:
	_begin()
	_until_aside()
	_gather_and_not(1)
	_talk()
	return _done(_ends("back_later", ["nothing", "back_later"]))


func test_an_answer_from_before_the_deal_takes_nothing_back() -> String:
	_begin()
	var old: Dictionary = CoopLobbyMessages.decode(CoopLobbyDealPost.encode(0, 2, CoopLobbyDealPost.STATE, 1, 0, []))
	_hear(1, _until_aside())
	_words(1)  # DONE is lost.
	_gather_and_not(0)
	_hear(0, [old])
	if _pair.pilots[0].deals.is_empty():
		return _done("an old answer settled it")
	_talk()
	return _done(_ends("done_later", ["done"]))


func test_nothing_is_done_while_the_team_leaves_or_flies() -> String:
	for flies: bool in [false, true]:
		_begin()
		var aside: Array[Dictionary] = _until_aside()
		var before: Array[String] = _pair.goods(1)
		if flies:
			_hubs[1].coop.lobby.launched = CoopLaunch.new(1, 2, ["a", "b"])
		else:
			_hubs[1].coop.lobby.gather.turn(true)
		_hear(1, aside)
		if _done("" if _pair.goods(1) == before else "the second did it") != "":
			return "done while the team %s" % ("flies" if flies else "leaves")
	return ""


## Two writes on two frames in a row are drawn once, after both (#3367).
func test_a_frame_that_writes_the_save_draws_nothing() -> String:
	_begin()
	_hear(1, _until_aside())  # The second's one write.
	_carry(1)
	for word: Dictionary in _words(0):
		_hubs[1].coop.lobby.deal_desk.post.hear(word)  # The first is settled: the note goes.
	var noted: bool = not _pair.pilots[1].deals.is_empty()
	var drew: Array[bool] = []
	for _frame: int in 3:
		drew.append(_hubs[1].coop.deals.follow(_hubs[1]))
	if not noted or not _pair.pilots[1].deals.is_empty():
		return _done("the note did not go in between, so this proves nothing")
	return _done("" if drew == [false, true, false] else "it drew on %s" % [drew])


## Two pilots with a save each in a lobby of two, who have met.
func _begin() -> void:
	_pair = DealPair.new("order")
	_hubs = []
	for i: int in 2:
		var hub: HubWiringBase = HubWiringBase.new()
		hub.run = RunWiring.new(3336 + i, _pair.stores[i])
		_pair.pilots[i] = hub.run.profile
		hub.coop = CoopStation.new(hub.coop_ship)
		hub.coop.lobby_host = CoopLobbyHost.new()  # Not opened: it only says that the lobby is there.
		hub.coop.lobby = hub.coop.lobby_host.lobby
		for id: int in [1, 2]:
			hub.coop.lobby.join("Pilot %d" % id, CoopLobbyParty.ship())
		hub.coop.lobby.my_id = i + 1
		_hubs.append(hub)
	_talk()


## Both hold the agreed list, and the first has set aside; returns the word that says so,
## which the second has not heard.
func _until_aside() -> Array[Dictionary]:
	for i: int in 2:
		var list: CoopLobbyDeal = CoopLobbyDeal.new(2 - i)
		list.number = 1
		var given: Array[DealGoods] = [_pair.deal.gives, _pair.deal.gets]
		list.own = CoopLobbyDealSide.of(given[i].components, given[i].miners)
		list.others = CoopLobbyDealSide.of(given[1 - i].components, given[1 - i].miners)
		_hubs[i].coop.lobby.deal_desk._agreed.append(list)
		_follow(i)
	_carry(1)
	return _words(0)


## Pilot `i` sees the team called together and that called off again.
func _gather_and_not(i: int) -> void:
	_hubs[i].coop.lobby.gather.turn(true)
	_follow(i)
	_hubs[i].coop.lobby.gather.turn(false, "a test")
	_follow(i)


func _follow(i: int) -> void:
	_hubs[i].coop.deals.follow(_hubs[i])


## What pilot `i` has to say, as the other hears it.
func _words(i: int) -> Array[Dictionary]:
	var words: Array[Dictionary] = []
	for bytes: PackedByteArray in _hubs[i].coop.lobby.deal_desk.post.take_due():
		words.append(CoopLobbyMessages.decode(CoopLobbyDealPost.encode_again(CoopLobbyMessages.decode(bytes), i + 1)))
	return words


func _hear(i: int, words: Array[Dictionary]) -> void:
	for word: Dictionary in words:
		_hubs[i].coop.lobby.deal_desk.post.hear(word)
	_follow(i)


func _carry(from: int) -> void:
	_hear(1 - from, _words(from))


## Everything said is heard until nobody says more.
func _talk() -> void:
	for _turn: int in 8:
		for i: int in 2:
			_follow(i)
			_carry(i)


## "" when nothing was lost or doubled, nothing is left open, and the first was told that
## it waits and then `last`, the second `second`.
func _ends(last: String, second: Array[String]) -> String:
	var fresh: DealPair = DealPair.new("order_fresh")
	var whole: Array[String] = fresh.total()
	fresh.done("")
	if _pair.total() != whole:
		return "goods lost or doubled"
	if not _pair.pilots[0].deals.is_empty() or not _pair.pilots[1].deals.is_empty() \
			or not _hubs[0].coop.deals.can_deal_with(2) or not _hubs[1].coop.deals.can_deal_with(1):
		return "it is not settled"
	var told: Array[Array] = []
	for hub: HubWiringBase in _hubs:
		told.append(hub.coop.deals.told.map(func(one: Dictionary) -> String: return one["end"]))
	return "" if told == [["waiting", last], second] else "they were told %s" % [told]


func _done(problem: String) -> String:
	return _pair.done(problem)
