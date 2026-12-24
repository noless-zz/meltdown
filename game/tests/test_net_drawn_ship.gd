extends RefCounted

## What the pilot sees of their own ship when the host corrects it (#2959, MP-6):
## two ships fly into each other at 150 ms one way and 2% loss, each headset
## guessing what the other pilot does. Judged only on what the session hands the
## view, so the test can be run on code that draws the simulated place.

const NetSoakDrawn := preload("res://tests/net_soak_drawn.gd")
const SIM_SEED: int = 2959
const LINK_SEED: int = 7
const LATENCY_MSEC: int = 150
const LOSS: float = 0.02
const TICKS: int = 900
const MAX_FRAMES: int = 8000
## The issue's numbers: metres a tick beyond the ship's own motion, and ticks.
const MOST_BEYOND_M: float = 0.15
const TAKEN_TICKS: int = 30
## Criterion 1's size: more than this in as long as the largest takes may be late.
const PROMPT_M: float = 2.0
const LONGEST_TICKS: int = 60
## A flight whose largest correction is smaller than this shows nothing.
const REAL_JUMP_M: float = 0.5
const WALL_MARGIN_M: float = 0.45


## Flies `soak` until every client has the agreed game at `TICKS`.
static func _fly(soak: NetSoakDrawn) -> String:
	var problem: String = soak.start(MAX_FRAMES)
	if problem.is_empty() and not soak.run_until(func() -> bool:
			return soak.clients[0].sim.tick >= TICKS and soak.clients[1].sim.tick >= TICKS, MAX_FRAMES):
		problem = "%d ticks did not finish: %s" % [TICKS, soak.summary()]
	return problem if not problem.is_empty() else soak.check()


## Two ships 24 m apart, nose to nose.
static func _new_soak() -> NetSoakDrawn:
	var soak: NetSoakDrawn = NetSoakDrawn.new(SIM_SEED, LINK_SEED, LATENCY_MSEC, LOSS, true, 0, true)
	soak.players = 2
	soak.drones = 0
	soak.positions = [Vector3(0.0, 0.0, 12.0), Vector3(0.3, 0.2, -12.0)]
	soak.facings = [Basis.IDENTITY, Basis(Vector3.UP, PI)]
	return soak


static func _largest(values: PackedFloat32Array) -> float:
	var largest: float = 0.0
	for value: float in values:
		largest = maxf(largest, value)
	return largest


func test_two_ships_that_push_each_other_are_drawn_without_a_jump() -> String:
	var soak: NetSoakDrawn = _new_soak()
	var problem: String = _fly(soak)
	var largest: float = 0.0
	for i: int in soak.drawn_clients.size():
		var seen: NetSoakDrawn.DrawnClient = soak.drawn_clients[i]
		largest = maxf(largest, _largest(seen.corrected))
		print("  ship %d: corrected by up to %.2f m, drawn up to %.2f m off, at most %.3f m a tick beyond its motion" % [
				i, _largest(seen.corrected), _largest(seen.off), _largest(seen.beyond)])
		if problem.is_empty():
			problem = _judge(seen)
			if not problem.is_empty():
				problem = "ship %d: %s" % [i, problem]
	if problem.is_empty() and largest < REAL_JUMP_M:
		problem = "the largest correction was %.2f m, so nothing was shown" % largest
	soak.stop()
	return problem


## Criteria 1, 2, 4 and 6 of #2959 on every tick one pilot was shown.
static func _judge(seen: NetSoakDrawn.DrawnClient) -> String:
	if seen.turned:
		return "the drawn orientation is not the simulated one"
	var prompt: int = 0
	for tick: int in seen.beyond.size():
		if seen.beyond[tick] > MOST_BEYOND_M + 0.001:
			return "tick %d moved the drawn ship %.3f m beyond its own motion" % [tick, seen.beyond[tick]]
		if _corrected_over(seen, tick, LONGEST_TICKS) > PROMPT_M:
			continue
		# What is still to be taken can only be from the last half second.
		var recent: float = _corrected_over(seen, tick, TAKEN_TICKS)
		if seen.off[tick] > recent + 0.001:
			return "tick %d draws the ship %.3f m off, but the last half second corrected it by %.3f m" % [
					tick, seen.off[tick], recent]
		if recent == 0.0 and seen.off[tick] != 0.0:
			return "tick %d draws the ship off its place with nothing to take" % tick
		if seen.off[tick] > 0.05:
			prompt += 1
	return "" if prompt >= 30 else "only %d ticks showed a correction up to 2 m being taken" % prompt


## Metres the `ticks` ticks up to `tick` corrected the ship by, added up.
static func _corrected_over(seen: NetSoakDrawn.DrawnClient, tick: int, ticks: int) -> float:
	var metres: float = 0.0
	for back: int in range(maxi(tick - ticks + 1, 0), tick + 1):
		metres += seen.corrected[back]
	return metres


func test_what_is_drawn_changes_nothing_in_the_game() -> String:
	var plain: NetSoakDrawn = _new_soak()
	plain.through_sessions = false
	var drawn: NetSoakDrawn = _new_soak()
	var problem: String = _fly(plain)
	if problem.is_empty():
		problem = _fly(drawn)
	if problem.is_empty() and plain.summary() != drawn.summary():
		problem = "the game differs: %s, without sessions %s" % [drawn.summary(), plain.summary()]
	for i: int in 2:
		if not problem.is_empty():
			break
		var here: ClientPrediction = drawn.clients[i].prediction
		var there: ClientPrediction = plain.clients[i].prediction
		if here.corrections != there.corrections or here.largest_correction_m != there.largest_correction_m:
			problem = "ship %d had %d corrections up to %f m, without a session %d up to %f m" % [i,
					here.corrections, here.largest_correction_m, there.corrections, there.largest_correction_m]
		elif here.predicted.state_hash() != there.predicted.state_hash():
			problem = "ship %d's predicted sim differs" % i
	plain.stop()
	drawn.stop()
	return problem


func test_the_drawn_ship_stays_inside_a_narrow_tunnel() -> String:
	var soak: NetSoakDrawn = _new_soak()
	soak.room = BoxBounds.new(Vector3(-2.5, -2.5, -30.0), Vector3(2.5, 2.5, 30.0))
	var problem: String = _fly(soak)
	var largest: float = 0.0
	for seen: NetSoakDrawn.DrawnClient in soak.drawn_clients:
		largest = maxf(largest, _largest(seen.off))
		for place: Vector3 in seen.drawn:
			if problem.is_empty() and not soak.room.holds(place, WALL_MARGIN_M):
				problem = "the ship was drawn at %s, outside the tunnel or at its wall" % place
	if problem.is_empty() and largest < 0.1:
		problem = "the ship was never drawn more than %.2f m off, so nothing was shown" % largest
	soak.stop()
	return problem
