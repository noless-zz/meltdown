extends RefCounted

## A headset hosting co-op for itself and three scripted players (#2311,
## PRF-9, MP-3): `HostedCoop` runs the host, the player's own predicting
## client and three `NetBot`s over real ENet sockets on 127.0.0.1. Bounded by
## `TIME_LIMIT_MSEC`, since a broken connection would otherwise spin.

const SEED: int = 2311
const PLAYERS: int = 4
const TICKS: int = 240
const TIME_LIMIT_MSEC: int = 30000


## Thrusts and turns by the tick alone, a different turn per ship.
class HostPilot:
	extends ShipInputSource
	var turn: int = 0

	func _init(p_turn: int) -> void:
		turn = p_turn

	func next_input(tick: int) -> ShipInput:
		var thrust: int = ShipInput.SCALE if tick % 120 < 80 else 0
		return ShipInput.new(Vector3i(0, 0, -thrust), Vector3i(0, turn, 0), false, false, false)


func _header() -> Replay:
	var header: Replay = Replay.new(SEED, PLAYERS)
	for ship: int in PLAYERS:
		header.set_start_pose(ship, Vector3(ship * 15.0 - 22.5, 0.0, 0.0), Vector3(0, 0, -1))
	return header


func _bots() -> Array[ShipInputSource]:
	var bots: Array[ShipInputSource] = []
	for ship: int in range(1, PLAYERS):
		bots.append(HostPilot.new(150 * ship))
	return bots


func test_a_header_that_does_not_match_the_players_is_refused() -> String:
	var coop: HostedCoop = HostedCoop.new()
	var problem: String = coop.start(Replay.new(SEED, 2), HostPilot.new(0), _bots())
	coop.stop()
	if problem.is_empty():
		return "two ships were hosted for four players"
	return ""


func test_the_host_flies_its_own_ship_beside_three_bots() -> String:
	var coop: HostedCoop = HostedCoop.new()
	var looks: Array[Callable] = []
	for ship: int in range(1, PLAYERS):
		var look: Vector3 = Vector3(0.3 * ship - 0.6, 0.0, -1.0).normalized()
		looks.append(func(_tick: int) -> Vector3: return look)
	var problem: String = coop.start(_header(), HostPilot.new(0), _bots(), looks)
	if problem.is_empty():
		problem = _fly(coop)
	if problem.is_empty():
		problem = _check(coop)
	coop.stop()
	return problem


func _fly(coop: HostedCoop) -> String:
	var deadline: int = Time.get_ticks_msec() + TIME_LIMIT_MSEC
	while coop.sim().tick < TICKS:
		if Time.get_ticks_msec() > deadline:
			return "%d local ticks did not finish in time (host at %d)" % [TICKS, coop.host.sim.tick]
		if not coop.tick():
			OS.delay_usec(200)
	return coop.problems()


func _check(coop: HostedCoop) -> String:
	if coop.client.own_ship != 0:
		return "the hosting player flies ship %d, not ship 0" % coop.client.own_ship
	if coop.host.sim.tick < TICKS - ClientPrediction.MAX_AHEAD:
		return "the host stepped %d ticks while the player flew %d" % [coop.host.sim.tick, coop.sim().tick]
	if coop.client.hash_checks == 0:
		return "the player's sim was never checked against the host's"
	if coop.others.ships != [1, 2, 3]:
		return "the player sees ships %s" % [coop.others.ships]
	for index: int in 3:
		var ship: ShipState = coop.others.current()[index]
		if ship.position.is_equal_approx(Vector3(index * 15.0 - 7.5, 0.0, 0.0)):
			return "bot %d never moved" % (index + 1)
		if coop.others.heads()[index].is_zero_approx():
			return "bot %d's head never arrived" % (index + 1)
	for bot: NetBot in coop.bots:
		if bot.inputs_sent < TICKS - ClientPrediction.MAX_AHEAD:
			return "bot %d sent only %d inputs" % [bot.own_ship, bot.inputs_sent]
	return ""


func test_hosting_holds_at_150_ms_and_2_percent_loss() -> String:
	var coop: HostedCoop = HostedCoop.new()
	var problem: String = coop.start(_header(), HostPilot.new(0), _bots())
	if problem.is_empty():
		coop.condition(150, 0.02, 2311)
		problem = _fly(coop)
	if problem.is_empty() and coop.client.hash_checks == 0:
		problem = "the player's sim was never checked against the host's"
	if problem.is_empty() and (coop.links[0].lost == 0 and coop.links[1].lost == 0):
		problem = "no packet was lost on either link"
	if problem.is_empty() and coop.links[1].held() == 0 and coop.links[1].packets == 0:
		problem = "nothing reached the player through its link"
	coop.stop()
	return problem
