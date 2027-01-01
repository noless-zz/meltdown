class_name CoopStationCards
extends RefCounted

## The Co-op station's base cards (#3292, COOP-7, MP-1): gives the open lobby
## this pilot's own `BaseCard` and reads the others' out of it. It sits beside
## the station because the lobby is in `net/` and the card in `meta/`, which may
## not know each other. It writes no profile, fitting or simulation state (MP-2).

## The frames `renew` lets pass first, in which the base shows what the deal changed.
const WAIT_FRAMES: int = 3

## Returns this pilot's `BaseCard`, asked once for each lobby and after each deal.
var _own: Callable = Callable()
var _roles: CrewRoles = null
var _tree: UpgradeTree = null
## What is left to do for the last deal (`renew`), a frame each, and for which lobby.
var _steps: Array[Callable] = []
var _lobby: CoopLobby = null
var _wait: int = 0
var _ship: String = ""
var _card: BaseCard = null


## `own` returns the base's card; `roles` and `tree` read the others'.
func use(own: Callable, roles: CrewRoles, tree: UpgradeTree) -> void:
	_own = own
	_roles = roles
	_tree = tree


## Once a frame before `station`'s lobby is polled, so no card comes in unchecked.
func follow(station: CoopStation) -> void:
	if station.lobby_host != null and not station.lobby_host.card_offered:
		station.lobby_host.offer_card(_own_bytes(), problem)
	if station.guest != null and not station.guest.card_offered:
		station.guest.offer_card(_own_bytes(), problem)


## Gives `station`'s lobby this pilot's ship and card anew, after a deal (#3336): by
## `go_on`, as with a large crew each part takes milliseconds and the save was written on
## this frame (#3367). Asked again meanwhile, it begins anew.
func renew(station: CoopStation) -> void:
	_lobby = station.lobby
	_steps = [_read_ship, _read_card, _give]
	_wait = WAIT_FRAMES


## One frame with the time for the next part of `renew`, if any is left.
func go_on(station: CoopStation) -> void:
	if station.lobby != _lobby:
		_steps.clear()  # A new lobby is given today's ship and card as it opens.
	if _wait > 0:
		_wait -= 1
	elif not _steps.is_empty():
		(_steps.pop_front() as Callable).call(station)


## Does what is left of `renew` at once, for a launch that flies the lobby's ships.
func finish(station: CoopStation) -> void:
	_wait = 0
	while not _steps.is_empty():
		go_on(station)


## The base of player `id` of `lobby`: null while their card is not there, one
## with `error` set when it was refused.
func of(lobby: CoopLobby, id: int) -> BaseCard:
	match lobby.cards.state(id):
		CoopLobbyCards.THERE:
			return _read(lobby.cards.bytes_of(id))
		CoopLobbyCards.REFUSED:
			return BaseCard.failed(lobby.cards.refusal(id))
	return null


## Why this headset cannot show the card in `bytes`, or "".
func problem(bytes: PackedByteArray) -> String:
	var reason: String = _read(bytes).error
	if reason != "":
		print("%s a base card was refused: %s" % [CoopFlight.LOG_PREFIX, reason])
	return reason


func _read(bytes: PackedByteArray) -> BaseCard:
	return BaseCardBytes.read(bytes, _roles, _tree)


func _read_ship(station: CoopStation) -> void:
	_ship = station.ship_text()


func _read_card(_station: CoopStation) -> void:
	_card = _own.call() if _own.is_valid() else null


func _give(station: CoopStation) -> void:
	var bytes: PackedByteArray = _bytes_of(_card)
	if station.lobby_host != null:
		station.lobby_host.renew(_ship, bytes)
	elif station.guest != null:
		station.guest.renew(_ship, bytes)
	_card = null


func _own_bytes() -> PackedByteArray:
	return _bytes_of(_own.call() if _own.is_valid() else null)


## Empty when there is no card; the others then read that this base cannot be visited.
static func _bytes_of(card: BaseCard) -> PackedByteArray:
	if card == null:
		return PackedByteArray()
	if card.error != "":
		print("%s this base has no card to send: %s" % [CoopFlight.LOG_PREFIX, card.error])
	var fit: BaseCardFit = BaseCardFit.of(card, CoopLobbyCards.MAX_BYTES)
	if fit.left_out > 0:
		print("%s the base card has no room for the stories of %d miners" % [CoopFlight.LOG_PREFIX, fit.left_out])
	return fit.bytes
