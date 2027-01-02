class_name CoopLobbyDealTable
extends RefCounted

## The host's side of the lists that pairs of pilots build at a transfer terminal
## (#3335, COOP-8, MP-1, MP-11): who has one with whom, both sides, and who has
## approved. It opens and closes them, passes each side on to the other pilot and
## decides when a list is agreed (`CoopLobbyDealDesk` says how). It also passes on what
## two headsets say about their saves (`CoopLobbyDealPost`, #3336), and reads none of it.
##
## It trusts nothing a pilot sends. What names another list, another's side or a list
## that has changed since is dropped, and that costs nobody their place. Reads no
## clock (`run`, ARC-1).

## A pilot who asks for lists faster than this is told `BUSY`, so nobody can have
## one opened and closed before another pilot without end.
const ASK_GAP_S: float = 0.5
## The most words a pilot can have passed on in a second. A deal takes three and
## meeting a full lobby nine.
const WORDS_PER_SECOND: int = 40

## Messages that counted for nothing: late, or not the sender's to send.
var dropped: int = 0
## `[player id, bytes]` to send, in order; `run` empties it.
var outbox: Array[Array] = []
## Who may hand in a new ship and card (#3336).
var renewals: CoopLobbyRenewals = CoopLobbyRenewals.new()

var _deals: Array[_Deal] = []
var _next_number: int = 1
var _now: float = 0.0
## Player id to when they last asked for a list.
var _asked_at: Dictionary[int, float] = {}
## Player id to the number of the last list they were given.
var _given: Dictionary[int, int] = {}
## Player id to when their second of words began, and how many it has.
var _said: Dictionary[int, Vector2] = {}


## One list. Of each pair, the first is of `pilots[0]` and the second of `pilots[1]`.
class _Deal:
	var number: int
	var pilots: Array[int]
	var sides: Array[CoopLobbyDealSide] = [CoopLobbyDealSide.new(), CoopLobbyDealSide.new()]
	var changes: Array[int] = [0, 0]
	var approved: Array[bool] = [false, false]
	var held: Array[bool] = [false, false]
	## Which change of the pilot's side the other was last sent, and when they may
	## be sent the next.
	var passed: Array[int] = [0, 0]
	var due_at: Array[float] = [-INF, -INF]
	## The marks the pilot was last sent, and the changes of the list they were for.
	var told: Array[Vector3i] = [Vector3i.ZERO, Vector3i.ZERO]


## Hears the host's own pilot, closes what cannot go on, and sends everyone of `ids`
## and this pilot what they have to know at `now` seconds.
func run(lobby: CoopLobby, ids: Dictionary[ENetPacketPeer, int], now: float) -> void:
	_now = now
	for bytes: PackedByteArray in lobby.deal_desk.take_due(lobby.my_id, now):
		hear(lobby, lobby.my_id, CoopLobbyMessages.decode(bytes))
	step(lobby, now)
	for mail: Array in outbox:
		if mail[0] == lobby.my_id:
			lobby.deal_desk.hear(CoopLobbyMessages.decode(mail[1]))
		for peer: ENetPacketPeer in ids:
			if ids[peer] == mail[0] and peer.is_active():
				peer.send(0, mail[1], ENetPacketPeer.FLAG_RELIABLE)
	outbox.clear()


## Closes what cannot go on and puts what is due at `now` seconds in `outbox`.
func step(lobby: CoopLobby, now: float) -> void:
	_now = now
	_close_ended(lobby)
	for deal: _Deal in _deals:
		for index: int in 2:
			_pass_on(deal, index)
		for index: int in 2:
			_tell_marks(deal, index)


## Follows the DEAL `message` of player `id`.
func hear(lobby: CoopLobby, id: int, message: Dictionary) -> void:
	_close_ended(lobby)  # The team may have been called together since the last step.
	if message["what"] == CoopLobbyDealMessages.OPEN:
		_open(lobby, id, message["id"], message["number"])
		return
	if message["what"] == CoopLobbyDealMessages.WORD:
		_pass_word(lobby, id, message)
		return
	var deal: _Deal = _of(id)
	if deal == null or message["number"] != deal.number:
		dropped += 1
		return
	var index: int = deal.pilots.find(id)
	match int(message["what"]):
		CoopLobbyDealMessages.SIDE:
			if message["id"] != id or message["change"] <= deal.changes[index]:
				dropped += 1
				return
			deal.sides[index] = message["side"]
			deal.changes[index] = message["change"]
			deal.approved = [false, false]
			deal.held = [false, false]
		CoopLobbyDealMessages.MARK:
			_hear_mark(deal, index, message)
		CoopLobbyDealMessages.CLOSE:
			_close(deal, CoopLobbyDeal.CLOSED)


## Player `id` wants a list with `other`; `heard` is the last one they knew of.
func _open(lobby: CoopLobby, id: int, other: int, heard: int) -> void:
	# They were given a list while they asked, as when both ask at once. That one is their
	# answer, also when it is closed by now: another would come up after they saw it end.
	if heard < _given.get(id, 0):
		return
	var reason: int = CoopLobbyDeal.OPEN
	var too_soon: bool = _now - _asked_at.get(id, -INF) < ASK_GAP_S
	if not too_soon:
		_asked_at[id] = _now
	if too_soon or _of(id) != null or _of(other) != null:
		reason = CoopLobbyDeal.BUSY
	elif lobby.launched != null or lobby.gather.on:
		reason = CoopLobbyDeal.LEAVING
	elif id == other or not _together(lobby, id, other):
		reason = CoopLobbyDeal.APART
	if reason != CoopLobbyDeal.OPEN:
		outbox.append([id, CoopLobbyDealMessages.encode_close(0, reason)])
		return
	var deal: _Deal = _Deal.new()
	deal.number = _next_number
	deal.pilots = [id, other]
	_next_number += 1
	_deals.append(deal)
	for index: int in 2:
		_given[deal.pilots[index]] = deal.number
		outbox.append([deal.pilots[index], CoopLobbyDealMessages.encode_open(deal.number, deal.pilots[1 - index])])


## Not after the launch: no deal goes on in a flight, and it is a cut like any other.
func _pass_word(lobby: CoopLobby, id: int, message: Dictionary) -> void:
	var said: Vector2 = _said.get(id, Vector2(-INF, 0.0))
	if _now - said.x >= 1.0:
		said = Vector2(_now, 0.0)
	said.y += 1.0
	_said[id] = said
	var to: int = message["id"]
	if to == id or lobby.find(to) == null or lobby.launched != null or said.y > WORDS_PER_SECOND:
		dropped += 1
		return
	outbox.append([to, CoopLobbyDealPost.encode_again(message, id)])


## An approval, or the word that a headset still holds the list both approved.
func _hear_mark(deal: _Deal, index: int, message: Dictionary) -> void:
	if message["own_change"] != deal.changes[index] or message["other_change"] != deal.changes[1 - index] \
			or (deal.sides[0].is_empty() and deal.sides[1].is_empty()):
		dropped += 1  # It crossed a change, which has taken it back.
		return
	if message["marks"] == CoopLobbyDealMessages.OWN:
		deal.approved[index] = true
	elif message["marks"] == CoopLobbyDealMessages.HELD and deal.approved == [true, true]:
		deal.held[index] = true
		if deal.held == [true, true]:
			_deals.erase(deal)
			for to: int in 2:
				renewals.grant(deal.pilots[to], CoopLobbyRenewals.PER_LIST)
				outbox.append([deal.pilots[to], CoopLobbyDealMessages.encode_mark(deal.number, deal.changes[to],
					deal.changes[1 - to], CoopLobbyDealMessages.AGREED)])
	else:
		dropped += 1


## Sends the side of `pilots[index]` to the other pilot, the newest only.
func _pass_on(deal: _Deal, index: int) -> void:
	if deal.passed[index] == deal.changes[index] or _now < deal.due_at[index]:
		return
	var side: PackedByteArray = CoopLobbyDealMessages.encode_side(deal.number, deal.pilots[index],
		deal.changes[index], deal.sides[index])
	deal.passed[index] = deal.changes[index]
	deal.due_at[index] = _now + CoopLobbyDealMessages.gap_s(side.size())
	outbox.append([deal.pilots[1 - index], side])


## Tells `pilots[index]` who has approved, when that is news. An approval is only
## told once they were sent the side it is for.
func _tell_marks(deal: _Deal, index: int) -> void:
	var marks: int = 0
	if deal.passed[1 - index] == deal.changes[1 - index]:
		marks = (CoopLobbyDealMessages.OWN if deal.approved[index] else 0) \
			| (CoopLobbyDealMessages.OTHER if deal.approved[1 - index] else 0)
	var news: Vector3i = Vector3i(marks, deal.changes[index], deal.changes[1 - index])
	# With no marks before or now there is nothing to take back.
	if news == deal.told[index] or (marks == 0 and deal.told[index].x == 0):
		return
	deal.told[index] = news
	outbox.append([deal.pilots[index], CoopLobbyDealMessages.encode_mark(deal.number, deal.changes[index],
		deal.changes[1 - index], marks)])


## Closes every list whose pilots have gone, are apart or are about to leave.
func _close_ended(lobby: CoopLobby) -> void:
	for deal: _Deal in _deals.duplicate():
		if lobby.launched != null or lobby.gather.on:
			_close(deal, CoopLobbyDeal.LEAVING)
		elif lobby.find(deal.pilots[0]) == null or lobby.find(deal.pilots[1]) == null:
			_close(deal, CoopLobbyDeal.GONE)
		elif not _together(lobby, deal.pilots[0], deal.pilots[1]):
			_close(deal, CoopLobbyDeal.WENT)


func _close(deal: _Deal, reason: int) -> void:
	_deals.erase(deal)
	for id: int in deal.pilots:
		outbox.append([id, CoopLobbyDealMessages.encode_close(deal.number, reason)])


func _of(id: int) -> _Deal:
	for deal: _Deal in _deals:
		if deal.pilots.has(id):
			return deal
	return null


## Whether the two are in one base that is one of theirs.
static func _together(lobby: CoopLobby, id: int, other: int) -> bool:
	var one: CoopLobbyPlayer = lobby.find(id)
	var two: CoopLobbyPlayer = lobby.find(other)
	return one != null and two != null and one.base == two.base and (one.base == id or one.base == other)
