extends RefCounted

## Client prediction (#2291, MP-2, MP-6): each client flies its own ship ahead
## of the agreed simulation and replays its own inputs when the host's arrive.
## Every session runs through `net_soak.gd`'s links at 150 ms one way.

const NetSoak := preload("res://tests/net_soak.gd")
const SIM_SEED: int = 2291
const LINK_SEED: int = 11
## Links that lose the same input twice in a row within `SLOW_LINK_TICKS`, so a
## host that waited only 500 ms would fly a tick without it (#2928).
const TWICE_LOST_SEEDS: Array[int] = [13, 14]
const SLOW_LINK_TICKS: int = 1200
const LATENCY_MSEC: int = 150
const LOSS: float = 0.02
const SOAK_TICKS: int = 2400
const MAX_FRAMES: int = 20000


## Thrusts and turns, changing every half second, and never fires.
class WeavingPilot:
	extends ShipInputSource

	func next_input(tick: int) -> ShipInput:
		var phase: int = (tick / 30) % 4
		var turn: Vector3i = [Vector3i(0, 600, 0), Vector3i(300, 0, -200), Vector3i(0, -600, 0),
				Vector3i(-300, 0, 200)][phase]
		return ShipInput.new(Vector3i(0, 150 * (phase - 1), -700), turn, phase == 2)


## Holds still.
class IdlePilot:
	extends ShipInputSource

	func next_input(_tick: int) -> ShipInput:
		return ShipInput.new()


## Holds fire for `QUIET` ticks, then fires straight ahead in bursts of 20
## ticks, so other clients' guesses are wrong each time a burst starts or stops.
class BurstPilot:
	extends ShipInputSource
	const QUIET: int = 100

	func next_input(tick: int) -> ShipInput:
		return ShipInput.new(Vector3i.ZERO, Vector3i.ZERO, false, false,
				tick >= QUIET and (tick / 20) % 3 == 0)


func test_predicting_clients_match_the_host_at_150_ms_and_2_percent_loss() -> String:
	var soak: NetSoak = NetSoak.new(SIM_SEED, LINK_SEED, LATENCY_MSEC, LOSS, true, 0, true)
	var problem: String = soak.start(MAX_FRAMES)
	if problem.is_empty() and not soak.run_until(func() -> bool:
			return _slowest_agreed(soak) >= SOAK_TICKS, MAX_FRAMES):
		problem = soak.error if not soak.error.is_empty() else "%d ticks did not finish: %s" % [
				SOAK_TICKS, soak.summary()]
	if problem.is_empty():
		problem = soak.check()
	if problem.is_empty() and soak.host.quiet.filled > 0:
		problem = "the host filled in %d inputs for players who only had a slow link" % soak.host.quiet.filled
	if problem.is_empty():
		print("  predicted soak: ", soak.summary())
		for i: int in soak.clients.size():
			var prediction: ClientPrediction = soak.clients[i].prediction
			print("  client %d: %d corrections, largest %.3f m and %.1f hull" % [
					i, prediction.corrections, prediction.largest_correction_m,
					prediction.largest_hull_correction])
	soak.stop()
	return problem


func test_an_input_lost_twice_is_waited_for_not_filled_in() -> String:
	for link_seed: int in TWICE_LOST_SEEDS:
		var soak: NetSoak = NetSoak.new(SIM_SEED, link_seed, LATENCY_MSEC, LOSS, true, 0, true)
		var problem: String = soak.start(MAX_FRAMES)
		if problem.is_empty() and not soak.run_until(func() -> bool:
				return _slowest_agreed(soak) >= SLOW_LINK_TICKS, MAX_FRAMES):
			problem = "%d ticks did not finish: %s" % [SLOW_LINK_TICKS, soak.summary()]
		if problem.is_empty():
			problem = soak.check()
		if problem.is_empty() and soak.host.quiet.filled > 0:
			problem = "the host filled in %d inputs for players who only had a slow link" % soak.host.quiet.filled
		soak.stop()
		if not problem.is_empty():
			return "link seed %d: %s" % [link_seed, problem]
	return ""


func test_an_untouched_ship_is_predicted_within_a_centimetre() -> String:
	var soak: NetSoak = _far_apart([WeavingPilot.new(), WeavingPilot.new()])
	var problem: String = soak.start(MAX_FRAMES)
	if problem.is_empty() and not soak.run_until(func() -> bool:
			return _slowest_agreed(soak) >= 600, MAX_FRAMES):
		problem = "600 ticks did not finish: %s" % soak.summary()
	if problem.is_empty():
		problem = soak.check()
	for i: int in soak.clients.size():
		var prediction: ClientPrediction = soak.clients[i].prediction
		if problem.is_empty() and (prediction.largest_error_m >= 0.01
				or prediction.largest_correction_m >= 0.01):
			problem = "client %d's own ship was predicted %.4f m off and corrected by %.4f m" % [
					i, prediction.largest_error_m, prediction.largest_correction_m]
	if problem.is_empty() and soak.clients[0].sim.ships[0].position.distance_to(Vector3(-100.0, 0.0, 0.0)) < 1.0:
		problem = "the ships never moved, so prediction was not exercised"
	soak.stop()
	return problem


func test_own_input_takes_effect_on_the_tick_it_is_sampled() -> String:
	var soak: NetSoak = _far_apart([WeavingPilot.new(), IdlePilot.new()])
	var problem: String = soak.start(MAX_FRAMES)
	var client: NetClient = soak.clients[0] if problem.is_empty() else null
	if problem.is_empty() and not soak.run_until(func() -> bool:
			return client.prediction.local_tick >= 1, 100):
		problem = "the client never sampled its first input"
	if problem.is_empty():
		var predicted: ShipState = client.prediction.predicted.ships[0]
		var agreed: ShipState = client.sim.ships[0]
		if client.prediction.predicted.tick != client.prediction.local_tick:
			problem = "predicted sim at tick %d after sampling tick %d" % [
					client.prediction.predicted.tick, client.prediction.local_tick - 1]
		elif predicted.velocity.is_zero_approx():
			problem = "the first input did not move the predicted ship"
		elif client.sim.tick != 0 or not agreed.velocity.is_zero_approx():
			problem = "the agreed sim already moved (tick %d), so this proves nothing" % client.sim.tick
	soak.stop()
	return problem


func test_a_hit_from_another_ship_is_corrected_and_its_size_reported() -> String:
	# Another ship reaches this one through a robot here (a bump is in
	# `test_ship_bump_network.gd`): ship 1 fires in bursts at the drone that is
	# shooting ship 0, and ship 0's client only learns of each burst a round trip
	# late. Its guess of when the drone stops firing is wrong, and the replay
	# corrects its hull.
	var soak: NetSoak = NetSoak.new(SIM_SEED, LINK_SEED, LATENCY_MSEC, LOSS, true, 0, true)
	soak.players = 2
	soak.drones = 1
	# The drone starts at (-12, 0, -40), straight ahead of ship 1.
	soak.positions = [Vector3(-6.0, 0.0, -15.0), Vector3(-12.0, 0.0, 0.0)]
	soak.pilots = [IdlePilot.new(), BurstPilot.new()]
	var problem: String = soak.start(MAX_FRAMES)
	if problem.is_empty() and not soak.run_until(func() -> bool:
			return _slowest_agreed(soak) >= 900, MAX_FRAMES):
		problem = "900 ticks did not finish: %s" % soak.summary()
	if problem.is_empty():
		problem = soak.check()
	if problem.is_empty():
		var target: NetClient = soak.clients[0]
		var prediction: ClientPrediction = target.prediction
		print("  ship 0 with ship 1 firing: %d corrections, largest %.3f m and %.1f hull; hull %.1f, drones %d" % [
				prediction.corrections, prediction.largest_correction_m,
				prediction.largest_hull_correction, target.sim.ships[0].hull, target.sim.robots.size()])
		if target.sim.ships[0].hull >= target.sim.ships[0].max_hull:
			problem = "the drone never hit ship 0"
		elif target.sim.ships[0].hull <= 0.0 or not target.sim.robots.is_empty():
			problem = "ship 1 did not kill the drone before it killed ship 0"
		elif prediction.corrections == 0:
			problem = "no correction was ever applied to ship 0"
	soak.stop()
	return problem


func _far_apart(pilots: Array[ShipInputSource]) -> NetSoak:
	var soak: NetSoak = NetSoak.new(SIM_SEED, LINK_SEED, LATENCY_MSEC, LOSS, true, 0, true)
	soak.players = pilots.size()
	soak.drones = 0
	soak.positions = [Vector3(-100.0, 0.0, 0.0), Vector3(100.0, 0.0, 0.0)]
	soak.pilots = pilots
	return soak


func _slowest_agreed(soak: NetSoak) -> int:
	var tick: int = soak.host.sim.tick
	for client: NetClient in soak.clients:
		tick = mini(tick, client.sim.tick)
	return tick
