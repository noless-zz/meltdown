class_name CoopLobbyCards
extends RefCounted

## The base cards of a co-op lobby's players by lobby id (#3292, COOP-7, MP-1):
## what each pilot's base shows, as the bytes their headset wrote
## (`BaseCardBytes`). The lobby only carries them. What they mean is known in
## `meta/`, which this layer may not use, so whoever holds the lobby sets `check`.
##
## A card is refused by each headset for itself, and that costs its player
## nothing else: they stay in the lobby and only their base cannot be visited.

## Not there yet, or a player who is not in the lobby.
const WAITING: int = 0
const THERE: int = 1
const REFUSED: int = 2
## A crew of more than 3000 miners; `BaseCardFit` leaves out stories to stay within it. A full lobby's cards all handed round at one
## moment are then less than half of what the room-code server passes from a host
## in a second (`RelayBudget`), and a dropped packet would end the room.
const MAX_BYTES: int = 4096
## Host: a renewed card is passed on no more often than this, the newest only, so
## that no number of deals brings more than the above.
const RENEW_GAP_S: float = 1.0

## Takes a card's bytes and returns why this headset cannot show it, or "".
## Without one every card of a good size is taken.
var check: Callable = Callable()

var _cards: Dictionary[int, PackedByteArray] = {}
## Why a player's card was refused here.
var _refusals: Dictionary[int, String] = {}
## Host: for each joiner's id, the ids of the cards they were sent.
var _sent: Dictionary[int, Dictionary] = {}
## Host: when each renewed card may be passed on.
var _due_at: Dictionary[int, float] = {}
var _now: float = 0.0


## Host: it is `now` seconds; only renewed cards wait for a time (ARC-1).
func pass_time(now: float) -> void:
	_now = now


## Keeps `card` as player `id`'s. Only their first one counts, and `renew` takes a
## later one, so nobody can have the host send cards round without end. One that is too large is kept as
## an empty one, which every headset it is passed on to refuses as well.
func put(id: int, card: PackedByteArray) -> void:
	if _cards.has(id):
		return
	var fits: bool = card.size() <= MAX_BYTES
	_cards[id] = card if fits else PackedByteArray()
	var reason: String = ""
	if not fits:
		reason = "the card has %d bytes, %d at most" % [card.size(), MAX_BYTES]
	elif card.is_empty():
		reason = "the pilot's headset has no card to send"
	elif check.is_valid():
		reason = str(check.call(card))
	if reason != "":
		_refusals[id] = reason


## Keeps `card` in place of the one player `id` had (#3336). On the host only for a
## pilot whom `CoopLobbyRenewals` lets; a joiner takes what the host sends.
func renew(id: int, card: PackedByteArray) -> void:
	_cards.erase(id)
	_refusals.erase(id)
	put(id, card)
	_due_at[id] = maxf(_now, _due_at.get(id, -INF) + RENEW_GAP_S)
	for to: int in _sent:
		_sent[to].erase(id)


## `WAITING`, `THERE` or `REFUSED` for player `id`'s card.
func state(id: int) -> int:
	if not _cards.has(id):
		return WAITING
	return REFUSED if _refusals.has(id) else THERE


## Why player `id`'s card was refused; "" when it was not.
func refusal(id: int) -> String:
	return _refusals.get(id, "")


## Player `id`'s card as it came, a refused one too; empty while there is none.
func bytes_of(id: int) -> PackedByteArray:
	return _cards.get(id, PackedByteArray())


## Drops the cards of everyone who is not in `players` any more.
func keep_only(players: Array[CoopLobbyPlayer]) -> void:
	for id: int in _cards.keys():
		if not players.any(func(player: CoopLobbyPlayer) -> bool: return player.id == id):
			_cards.erase(id)
			_refusals.erase(id)
			_due_at.erase(id)


## Host: whose cards joiner `to` still has to be sent, each named only once.
## One this headset refused goes too: the joiner's judges for itself.
func take_due(to: int) -> Array[int]:
	var sent: Dictionary = _sent.get_or_add(to, {})
	var due: Array[int] = []
	for id: int in _cards:
		if id != to and not sent.has(id) and _now >= _due_at.get(id, -INF):
			sent[id] = true
			due.append(id)
	return due
