class_name CoopLobbyParty
extends RefCounted

## A co-op lobby over 127.0.0.1 for the card and pose tests (#3292, #3296): a host and joiners who
## come in by address or by room code, through a room server in this process.

const SHIP: String = "res://data/ships/default_ship.json"
const TRIES: int = 1500
const ROOM_SEED: int = 3292

var host: CoopLobbyHost = CoopLobbyHost.new()
var guests: Array[CoopLobbyGuest] = []
var service: RoomService = RoomService.new(RoomRegistry.new(ROOM_SEED))
## The host's relay first, then one for each joiner by code.
var relays: Array[CoopRelay] = []
## The time everyone is polled with, and how much each step adds. Standing still
## the server's budgets never refill: all that passes would also pass at one moment.
var now: float = 0.0
var step_s: float = 0.0


## Opens the lobby; `card` empty leaves the host without one to offer.
func open(card: PackedByteArray = PackedByteArray(), check: Callable = Callable()) -> String:
	# Port 9 discards the announcement: tests put nothing on the real network.
	var problem: String = host.start("Pilot", ship(), 0, "127.0.0.1", "127.0.0.1", 9)
	if problem == "" and not card.is_empty():
		host.offer_card(card, check)
	return problem


## Gives the lobby a room code; "" or why there is none.
func open_room() -> String:
	if service.start(0, "127.0.0.1") != OK:
		return "the room server did not start: %s" % service.error
	relays.append(CoopRelay.hosting("127.0.0.1", service.port, host.port))
	return "" if until(func() -> bool: return relays[0].code() != "") else "the host got no room code"


## Lets one more player in; `card` empty leaves them without one to offer.
func join(card: PackedByteArray, by_code: bool = false, check: Callable = Callable()) -> CoopLobbyGuest:
	var port: int = host.port
	if by_code:
		relays.append(CoopRelay.joining("127.0.0.1", service.port, relays[0].code()))
		port = relays[-1].local_port()
	var guest: CoopLobbyGuest = CoopLobbyGuest.new()
	guest.start("127.0.0.1", port, "Pilot", ship())
	if not card.is_empty():
		guest.offer_card(card, check)
	guests.append(guest)
	return guest


## Everyone's lobby, the host's first.
func lobbies() -> Array[CoopLobby]:
	var all: Array[CoopLobby] = [host.lobby]
	for guest: CoopLobbyGuest in guests:
		all.append(guest.lobby)
	return all


## Whether everyone holds `count` players and a card, or a refusal, of each.
func all_cards(count: int) -> bool:
	return lobbies().all(func(lobby: CoopLobby) -> bool:
		return lobby.players.size() == count and lobby.players.all(func(player: CoopLobbyPlayer) -> bool:
			return lobby.cards.state(player.id) != CoopLobbyCards.WAITING))


## The players' problems and lobbies, for a failure message.
func describe() -> String:
	var lines: PackedStringArray = PackedStringArray()
	for lobby: CoopLobby in lobbies():
		var states: Array[int] = []
		for player: CoopLobbyPlayer in lobby.players:
			states.append(lobby.cards.state(player.id))
		lines.append("player %d has cards %s" % [lobby.my_id, states])
	for guest: CoopLobbyGuest in guests:
		if guest.problem != "":
			lines.append(guest.problem)
	for relay: CoopRelay in relays:
		if relay.problem() != "":
			lines.append(relay.problem())
	return "; ".join(lines)


func step() -> void:
	now += step_s
	service.poll(now)
	for relay: CoopRelay in relays:
		relay.poll()
	host.poll(now)
	for guest: CoopLobbyGuest in guests:
		guest.poll(now)


## Steps everyone until `done` holds; false if it never does.
func until(done: Callable) -> bool:
	for tries: int in TRIES:
		step()
		if done.call():
			return true
		OS.delay_msec(1)
	return false


func stop() -> void:
	for guest: CoopLobbyGuest in guests:
		guest.stop()
	host.stop()
	for relay: CoopRelay in relays:
		relay.stop()
	service.stop()


static func ship() -> String:
	var tuning: ShipTuning = LocalSession.load_tuning(SHIP)
	return ReplayShipLines.ship_text(tuning, tuning.loadout)


## A card of `size` bytes, all `mark`, for tests that never read it.
static func plain(mark: int, size: int = 40) -> PackedByteArray:
	var bytes: PackedByteArray = PackedByteArray()
	bytes.resize(size)
	bytes.fill(mark)
	return bytes
