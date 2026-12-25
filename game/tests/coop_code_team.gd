class_name CoopCodeTeam
extends CoopTeamFlights

## A `CoopTeamFlights` whose players in `by_code` come in by room code, through
## the relay of a room-code server in this process, as the player from another
## home does (#3007, MP-4); the others join by address. Every ship turns at its
## own rate, so the hashes compare inputs that crossed the relay.

const ROOM_SEED: int = 3007

var by_code: Array[int] = []
## Every player's fitted ship as the lobby sends it; "" flies the level's own
## ship. Not the shipped, armed ship yet: two of those already make a launch the
## relay refuses, so the team would never start (#3047).
var ship_text: String = ""
var service: RoomService = RoomService.new(RoomRegistry.new(ROOM_SEED))

## Seconds of game time, the server's clock: its budgets hold per simulated
## second, however fast the test runs.
var _now: float = 0.0


## Turns and never flies off, so nothing on the level can hurt it by touch.
class TurningPilot:
	extends ShipInputSource

	var _turn: int = 0

	func _init(turn: int) -> void:
		_turn = turn

	func next_input(_tick: int) -> ShipInput:
		return ShipInput.new(Vector3i.ZERO, Vector3i(0, _turn, 0))


func start(players: int, run_seed: int) -> String:
	if service.start(0, "127.0.0.1") != OK:
		return "the room server did not start: %s" % service.error
	return super(players, run_seed)


func tick() -> void:
	_now += 1.0 / NetMeter.TICKS_PER_SECOND
	service.poll(_now)
	super()


## Player `player` goes home from the last level, as the base's opening does it.
func go_home(player: int) -> void:
	flights[player].stop()
	idle.append(player)


## Bytes of game packets player `player` has sent through their relay seat.
func relayed_bytes(player: int) -> int:
	var relay: CoopRelay = flights[player].relay
	return relay.join.sent_to_relay if relay != null and relay.join != null else 0


## Whether the server comes to hold `rooms` rooms and `seats` relay seats.
func server_holds(rooms: int, seats: int) -> bool:
	return _until(func() -> bool:
		return service.registry.open_rooms() == rooms and service.relay.seated() == seats)


func stop() -> void:
	super()
	service.stop()


func _ask_to_join(player: int) -> String:
	if not by_code.has(player):
		return super(player)
	if not _until(func() -> bool: return stations[0].room_code != ""):
		return "the host got no room code"
	var joiner: CoopStation = stations[player]
	joiner.press(CoopStationRows.TYPE_CODE)
	for key: String in CoopCodePad.keys_for(stations[0].room_code):
		joiner.press(CoopStationRows.KEY + key)
	return joiner.press(CoopStationRows.JOIN_CODE)


func _station(player: int) -> CoopStation:
	var station: CoopStation = CoopStation.new(func() -> String: return ship_text)
	station.beacon_address = "127.0.0.1"
	station.beacon_port = 9
	if player == 0 or by_code.has(player):
		station.server_address = "127.0.0.1"
		station.server_port = service.port
	return station


func _pilot(player: int) -> ShipInputSource:
	return TurningPilot.new(200 + 100 * player)
