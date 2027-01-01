class_name CoopStationCards
extends RefCounted

## The Co-op station's base cards (#3292, COOP-7, MP-1): gives the open lobby
## this pilot's own `BaseCard` and reads the others' out of it. It sits beside
## the station because the lobby is in `net/` and the card in `meta/`, which may
## not know each other. It writes no profile, fitting or simulation state (MP-2).

## Returns this pilot's `BaseCard`, asked once for each lobby and after each deal.
var _own: Callable = Callable()
var _roles: CrewRoles = null
var _tree: UpgradeTree = null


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


## Gives `station`'s lobby this pilot's ship and card anew, after a deal (#3336).
func renew(station: CoopStation) -> void:
	if station.lobby_host != null:
		station.lobby_host.renew(station.ship_text(), _own_bytes())
	elif station.guest != null:
		station.guest.renew(station.ship_text(), _own_bytes())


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


## Empty when there is no card; the others then read that this base cannot be visited.
func _own_bytes() -> PackedByteArray:
	if not _own.is_valid():
		return PackedByteArray()
	var card: BaseCard = _own.call()
	if card.error != "":
		print("%s this base has no card to send: %s" % [CoopFlight.LOG_PREFIX, card.error])
	var fit: BaseCardFit = BaseCardFit.of(card, CoopLobbyCards.MAX_BYTES)
	if fit.left_out > 0:
		print("%s the base card has no room for the stories of %d miners" % [CoopFlight.LOG_PREFIX, fit.left_out])
	return fit.bytes
