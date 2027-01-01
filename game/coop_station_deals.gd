class_name CoopStationDeals
extends RefCounted

## Carries out what two pilots of a lobby agreed at a transfer terminal, between their
## two saves, and finishes or takes back what an earlier cut left half done (#3336;
## COOP-8, MP-1, MP-8, decision record 0031). `DealSteps` changes the save and
## `CoopLobbyDealPost` says the words; this decides when. It sits beside the station,
## as `CoopStationCards` does, because `net/` may not know `meta/`.
##
## Of an agreed list the pilot with the lower lobby id goes first. The second draws the
## deal's number and says GO, so the first sets nothing aside for a pilot who never
## heard that the list is agreed. Then ASIDE, DONE, and STATE once it is settled.
##
## Two pilots who meet ask each other WHO. **Whoever is asked first drops the deal under
## way with the one who asks**, so "no note of it" is a final answer whatever became of
## the words before it. Only an answer to the newest question settles a deal.
##
## A pilot who goes, a closed lobby, a launch and the team's gathering for one all end
## what is under way here. When a gathering is called off, everyone asks anew.

## The most ends kept for a terminal that never takes them.
const MOST_TOLD: int = 8

## How deals ended, oldest first: {"id": lobby id of the other, "name": theirs, "end": one of
## `CoopDealWords.ENDS`, "text": the words}. The terminal takes them (`take_told`).
var told: Array[Dictionary] = []
## Whether the save has changed and nothing is under way any more; the base shows it then,
## both halves of a deal at once, and sets this back (`HubRenewal`, #3338).
var moved: bool = false

var _lobby: CoopLobby = null
var _run: RunWiring = null
var _steps: DealSteps = null
var _peers: Dictionary[int, CoopDealPeer] = {}
var _asks: int = 0
## Deals whose end was told in this lobby, so the last word on one says nothing twice.
var _said: Dictionary[int, bool] = {}
## Whether the save has changed since the lobby was last given the ship and card.
var _renew_due: bool = false
## Whether there is something new to draw on the next frame that writes no save (#3367).
var draw_due: bool = false


## One frame at the open base of `hub`, after its station heard the network. True when what
## changed on a frame before has to be drawn now.
func follow(hub: HubWiringBase) -> bool:
	var changed: bool = draw_due
	draw_due = false
	var open: CoopLobby = _open_lobby(hub)
	if open != _lobby:
		_leave()
		_lobby = open
	if _lobby == null:
		return changed
	if hub.run != _run:
		_run = hub.run
		_steps = DealSteps.new(CrewStories.shipped(_run.roles), _run.roles, HubShipped.components(hub.components_dir))
	_steps.begin_frame(_run.profile)
	_meet()
	if _lobby.gather.on:
		_pause()
	else:
		_go_on()
	for id: int in _peers:
		if can_deal_with(id):
			_lobby.deal_desk.unsettled.erase(id)
		else:
			_lobby.deal_desk.unsettled[id] = true
	if _renew_due and not _peers.values().any(func(peer: CoopDealPeer) -> bool: return peer.list != null):
		_renew_due = false
		moved = true
		hub.coop.cards.renew(hub.coop)
	elif not changed and not _steps.wrote:
		hub.coop.cards.go_on(hub.coop)
	draw_due = draw_due or _steps.wrote
	return changed and not _steps.wrote


## Whether nothing is left between this pilot and player `id`, on either side, so that
## the two may open a new list.
func can_deal_with(id: int) -> bool:
	var peer: CoopDealPeer = _peers.get(id)
	return peer != null and peer.answered and peer.list == null and peer.pending == StorySeed.NONE \
		and _run.profile.deals.pending_with(peer.number) == null


## The oldest end not taken yet, or {}.
func take_told() -> Dictionary:
	return told.pop_front() if not told.is_empty() else {}


## The lobby deals can go on in; null without one, after its launch or without a save.
static func _open_lobby(hub: HubWiringBase) -> CoopLobby:
	var coop: CoopStation = hub.coop
	if coop.lobby == null or (coop.lobby_host == null and coop.guest == null) or coop.lobby.launched != null:
		return null
	if hub.run == null or hub.run.profile == null or hub.run.store == null:
		return null
	return coop.lobby


## Drops who has gone, before anything they said last is heard, and adds who is new.
func _meet() -> void:
	for id: int in _peers.keys():
		if _lobby.find(id) == null:
			_drop(_peers[id])
			_peers.erase(id)
			_lobby.deal_desk.unsettled.erase(id)
	for player: CoopLobbyPlayer in _lobby.players:
		if player.id != _lobby.my_id and not _peers.has(player.id):
			_peers[player.id] = CoopDealPeer.of(player, _lobby.my_id)


func _leave() -> void:
	for id: int in _peers:
		_drop(_peers[id])
	_peers.clear()
	_said.clear()
	moved = moved or _renew_due
	_renew_due = false  # The next lobby is given today's ship and card as it opens.


## The team is leaving: what is under way is cut, and what was said counts no more.
func _pause() -> void:
	_lobby.deal_desk.post.take()
	for list: CoopLobbyDeal in _lobby.deal_desk.take_agreed():
		_tell(_peers.get(list.other), CoopDealWords.NOTHING)
	for id: int in _peers:
		_drop(_peers[id])
		_peers[id].asked = 0
		_peers[id].answered = false


func _go_on() -> void:
	for id: int in _peers:
		if _peers[id].asked == 0:
			_ask(_peers[id])
	for list: CoopLobbyDeal in _lobby.deal_desk.take_agreed():
		_begin(list)
	for word: Dictionary in _lobby.deal_desk.post.take():
		var peer: CoopDealPeer = _peers.get(word["id"])
		if peer != null:
			_hear(peer, word)


func _ask(peer: CoopDealPeer) -> void:
	_asks += 1
	peer.asked = _asks
	peer.answered = false
	_lobby.deal_desk.post.say(peer.id, CoopLobbyDealPost.WHO, _run.profile.lasting_number, 0, _asks)


func _begin(list: CoopLobbyDeal) -> void:
	var peer: CoopDealPeer = _peers.get(list.other)
	if peer == null:
		return
	peer.list = list
	peer.aside = false
	peer.deal_number = StorySeed.NONE
	_steps.crew_due = _steps.crew_due or not list.own.miners.is_empty()
	if not peer.first:
		peer.deal_number = StorySeed.draw()
		_say(peer, CoopLobbyDealPost.GO, peer.deal_number, list.number)


func _hear(peer: CoopDealPeer, word: Dictionary) -> void:
	var value: int = word["value"]
	var under_way: bool = peer.list != null and peer.list.number == word["number"]
	var this_deal: bool = under_way and peer.deal_number == value
	match int(word["word"]):
		CoopLobbyDealPost.WHO:
			_hear_who(peer, value, word["ask"])
		CoopLobbyDealPost.STATE:
			_hear_state(peer, word)
		CoopLobbyDealPost.GO:
			if under_way and peer.first and peer.deal_number == StorySeed.NONE:
				_set_aside(peer, value)
			else:
				_say(peer, CoopLobbyDealPost.NO, value, word["number"])
		CoopLobbyDealPost.ASIDE:
			if this_deal and not peer.first:
				_complete(peer)
			else:
				_say(peer, CoopLobbyDealPost.NO, value, word["number"])
		CoopLobbyDealPost.DONE:
			if this_deal and peer.aside:
				_settle(peer, [value], CoopDealWords.DONE, CoopDealWords.NOTHING)
		CoopLobbyDealPost.NO:
			if this_deal and peer.aside:
				_settle(peer, [], CoopDealWords.DONE, CoopDealWords.NOTHING)
			elif this_deal:
				_drop(peer)


## They are the pilot with this lasting number, maybe back while the lobby still holds
## the link they lost. What was under way with them is over before they are answered.
func _hear_who(peer: CoopDealPeer, number: int, ask: int) -> void:
	var was_under_way: bool = false
	for id: int in _peers:
		var other: CoopDealPeer = _peers[id]
		if other == peer or (other.number == number and number != StorySeed.NONE):
			was_under_way = was_under_way or other.list != null
			_drop(other)
	peer.number = number
	_say_state(peer, ask)
	if was_under_way:
		_ask(peer)  # What they answered before may be from before the goods were set aside.


func _hear_state(peer: CoopDealPeer, word: Dictionary) -> void:
	var was: int = peer.pending
	peer.pending = word["value"]
	if word["ask"] == peer.asked and peer.asked != 0:
		peer.answered = true
		if peer.list == null:
			_settle(peer, word["numbers"], CoopDealWords.DONE_LATER, CoopDealWords.BACK_LATER)
	var profile: Profile = _run.profile
	if was != StorySeed.NONE and peer.pending == StorySeed.NONE and not _said.has(was):
		var done: bool = profile.deals.noted_with(peer.number).has(was)
		_tell(peer, CoopDealWords.DONE_LATER if done else CoopDealWords.BACK_LATER)
	_log(_steps.forget_notes(profile, _run.store, peer.number, peer.pending))


## Step 1, by the first pilot. The second is told when it cannot be.
func _set_aside(peer: CoopDealPeer, number: int) -> void:
	peer.deal_number = number
	var problem: String = _steps.set_aside(_run.profile, _run.store, peer.deal())
	if _log(problem):
		_say(peer, CoopLobbyDealPost.NO, number, peer.list.number)
		_drop(peer)
		return
	peer.aside = true
	_renew_due = true
	draw_due = true
	_say(peer, CoopLobbyDealPost.ASIDE, number, peer.list.number)


## Step 2, by the second pilot, which decides. Either way it is over here.
func _complete(peer: CoopDealPeer) -> void:
	var number: int = peer.deal_number
	var list: int = peer.list.number
	peer.pending = number
	if _log(_steps.complete(_run.profile, _run.store, peer.deal())):
		_drop(peer)
		_say(peer, CoopLobbyDealPost.NO, number, list)
		_said[number] = true
		return
	peer.list = null
	_renew_due = true
	_said[number] = true
	_say(peer, CoopLobbyDealPost.DONE, number, list)
	_tell(peer, CoopDealWords.DONE)


## Step 3, now or in a later lobby: ends the deal pending with `peer`, whose notes are
## `noted`, and tells the pilot `done` or `back`. A save that cannot be written leaves
## it pending until the next lobby.
func _settle(peer: CoopDealPeer, noted: Array[int], done: String, back: String) -> void:
	var deal: PilotDeal = _run.profile.deals.pending_with(peer.number)
	if deal == null:
		return
	if _log(_steps.settle(_run.profile, _run.store, peer.number, noted)):
		_drop(peer)
		return
	peer.list = null
	peer.aside = false
	_renew_due = true
	_say_state(peer, 0)
	_tell(peer, done if noted.has(deal.number) else back)


## The deal under way with `peer` goes no further in this lobby.
func _drop(peer: CoopDealPeer) -> void:
	if peer.list == null:
		return
	peer.list = null
	_tell(peer, CoopDealWords.WAITING if peer.aside else CoopDealWords.NOTHING)
	peer.aside = false


func _say(peer: CoopDealPeer, word: int, value: int, list: int) -> void:
	_lobby.deal_desk.post.say(peer.id, word, value, list)


func _say_state(peer: CoopDealPeer, ask: int) -> void:
	var deal: PilotDeal = _run.profile.deals.pending_with(peer.number)
	_lobby.deal_desk.post.say(peer.id, CoopLobbyDealPost.STATE, deal.number if deal != null else StorySeed.NONE, 0, ask,
		_run.profile.deals.noted_with(peer.number))


func _tell(peer: CoopDealPeer, end: String) -> void:
	if peer == null:
		return
	told.append({"id": peer.id, "name": peer.name, "end": end, "text": CoopDealWords.of(end, peer.name)})
	if told.size() > MOST_TOLD:
		told.pop_front()
	draw_due = true


## Logs `problem`; true when there is one.
func _log(problem: String) -> bool:
	if problem != "":
		print("%s a deal's step was not done: %s" % [CoopFlight.LOG_PREFIX, problem])
	return problem != ""
