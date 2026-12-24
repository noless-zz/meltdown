extends RefCounted

## Two players fly head-on into each other over 127.0.0.1 (#2743, MP-1, MP-2,
## MP-6): both ships bounce back on the host and on both clients with matching
## state hashes, on a clean link and at 150 ms with 2% loss, and the largest
## correction of a player's own ship is printed for the pull request.

const NetSoak := preload("res://tests/net_soak.gd")
const SIM_SEED: int = 2743
const LINK_SEED: int = 11
const TICKS: int = 150
const MAX_FRAMES: int = 6000
## A clean link still agrees a tick or so late, so the other ship's change of
## thrust is guessed wrong for that long; well under what a player can see.
const CLEAN_CORRECTION_M: float = 0.05


## Full thrust ahead until `release`, then hands off, so the other client
## guesses wrong for a round trip after it lets go. The ships meet at tick 69
## when both still thrust; pressed together for long they slide round each other.
class RamPilot:
	extends ShipInputSource
	var release: int = 0

	func _init(p_release: int) -> void:
		release = p_release

	func next_input(tick: int) -> ShipInput:
		return ShipInput.new(Vector3i(0, 0, -ShipInput.SCALE if tick < release else 0))


## Two ships 30 m apart facing each other, and the pilots' release ticks.
## Returns "" or what went wrong; `largest` gets each client's largest correction.
func _ram(latency_msec: int, loss: float, releases: Array[int], largest: Array[float]) -> String:
	var soak: NetSoak = NetSoak.new(SIM_SEED, LINK_SEED, latency_msec, loss, true, 0, true)
	soak.players = 2
	soak.drones = 0
	soak.positions = [Vector3.ZERO, Vector3(0.0, 0.0, -30.0)]
	soak.facings = [Basis.IDENTITY, Basis.from_euler(Vector3(0.0, PI, 0.0))]
	soak.pilots = [RamPilot.new(releases[0]), RamPilot.new(releases[1])]
	var hit: Dictionary[int, bool] = {}
	var problem: String = soak.start(MAX_FRAMES)
	if problem.is_empty() and not soak.run_until(func() -> bool:
			for event: SimEvent in soak.host.sim.last_events:
				if event.kind == SimEvent.Kind.WALL_IMPACT:
					hit[event.ship] = true
			return mini(soak.clients[0].sim.tick, soak.clients[1].sim.tick) >= TICKS, MAX_FRAMES):
		problem = "%d ticks did not finish: %s" % [TICKS, soak.summary()]
	if problem.is_empty():
		problem = soak.check()
	if problem.is_empty():
		problem = _apart("the host", soak.host.sim)
	for i: int in soak.clients.size():
		var client: NetClient = soak.clients[i]
		largest.append(client.prediction.largest_correction_m)
		if problem.is_empty():
			problem = _apart("client %d" % i, client.sim)
		if problem.is_empty():
			problem = _apart("client %d's prediction" % i, client.prediction.predicted)
		if problem.is_empty() and client.hash_checks == 0:
			problem = "client %d never compared a hash" % i
	soak.stop()
	return problem


## Both ships are still on the side they came from, apart, and were hurt: there
## is nothing else out here to hit.
static func _apart(side: String, sim: Sim) -> String:
	var first: ShipState = sim.ships[0]
	var second: ShipState = sim.ships[1]
	if first.position.z - second.position.z < first.radius + second.radius - 0.001:
		return "on %s the ships are at z %.2f and %.2f" % [side, first.position.z, second.position.z]
	for ship: ShipState in sim.ships:
		if ship.shield >= ship.max_shield:
			return "on %s a ship was not hit" % side
	return ""


func test_a_head_on_bump_agrees_on_a_clean_link() -> String:
	var largest: Array[float] = []
	var problem: String = _ram(0, 0.0, [75, 75], largest)
	print("  bump at 0 ms: largest corrections %s m" % [largest])
	if problem.is_empty() and largest.max() > CLEAN_CORRECTION_M:
		problem = "an own ship jumped %.3f m on a clean link" % largest.max()
	return problem


func test_a_head_on_bump_agrees_at_150_ms_and_2_percent_loss() -> String:
	for releases: Array[int] in [[75, 75] as Array[int], [55, 75] as Array[int], [75, 55] as Array[int]]:
		var largest: Array[float] = []
		var problem: String = _ram(150, 0.02, releases, largest)
		print("  bump at 150 ms, 2%% loss, thrust let go at %s: largest corrections %s m" % [releases, largest])
		if not problem.is_empty():
			return "thrust let go at %s: %s" % [releases, problem]
	return ""
