extends RefCounted

## What two pilots see of an escape pod at 150 ms one way (#3023, COOP-3, MP-10,
## MP-2). Ship 1, which one wall hit destroys, feints at the wall: the other
## headset guesses it lost, and the host takes that back. Then it is really lost,
## and ship 0 tows its pod home. The scene's own wiring draws both headsets, so
## this holds what the pilots are shown and not only what the view can do.

const NetSoakOthers := preload("res://tests/net_soak_others.gd")
const Tow := preload("res://tests/test_coop_pods_tow.gd")
const LINK_SEED: int = 7
const LATENCY_MSEC: int = 150
const MAX_FRAMES: int = 3000
## Ticks ship 1 flies at the wall, then away from it, then waits, before it flies in.
const FEINT: Array[int] = [36, 60, 90]
const LOST: int = 1
const TOWER: int = 0
## A pod is this near its place behind the drawn ship once the tow has pulled
## straight, `SETTLED` ticks in: a round trip of the tow's flight is far more.
const NEAR_M: float = 0.5
const SETTLED: int = 40


## Flies at the wall, turns back before it, and later flies into it.
class FeintPilot:
	extends ShipInputSource
	var sim: Sim = null

	func next_input(tick: int) -> ShipInput:
		var push: float = 1.0
		if sim != null and sim.pods.ejected[LOST]:
			push = 0.0
		elif tick >= FEINT[0] and tick < FEINT[1]:
			push = -1.0
		elif tick >= FEINT[1] and tick < FEINT[2]:
			push = 0.0
		return ShipInput.from_floats(Vector3(push, 0.0, 0.0), Vector3.ZERO)


## Leaves for the pod once there is one. A tower who left on a guess would bump into
## the ship that was not lost, and so lose it.
class SurePilot:
	extends ShipInputSource
	var guess: Sim = null
	var agreed: Sim = null

	func next_input(_tick: int) -> ShipInput:
		return ShipInput.new() if agreed == null or not agreed.pods.ejected[LOST] else Tow.TowPilot.steer(guess)


## What one headset was shown of the pod, frame by frame.
class Seen:
	extends RefCounted
	var world: Node3D = Node3D.new()
	var combat: CombatWiring = CombatWiring.new()
	## Losses the guess held and the host took back, and whether it holds one now.
	var taken_back: int = 0
	var guessing: bool = false
	var states: Array[String] = []
	var problem: String = ""
	var towed_for: int = 0
	var worst_m: float = 0.0
	## How far the agreed pod was from the drawn one at most, to show there was a lag to hide.
	var agreed_off_m: float = 0.0

	func _init() -> void:
		combat.attach(world)

	func draw(watching: NetSoakOthers.WatchingClient) -> void:
		var session: LocalSession = watching.session
		var agreed: Sim = watching.client.sim
		var guess: Sim = watching.sim()
		combat.update(session, null, null, NetSoakOthers.TICK)
		var view: CoopPodView = combat.pod_view
		if guessing and not guess.pods.ejected[LOST]:
			taken_back += 1
		guessing = guess.pods.ejected[LOST] and not agreed.pods.ejected[LOST]
		var pods: Array[EscapePod] = agreed.pods.pods
		var tows: int = 1 if not pods.is_empty() and pods[0].towed_by >= 0 else 0
		if view.shown_pods() != pods.size() or view.tows_shown() != tows:
			_fail("tick %d draws %d pods and %d tows, the agreed game has %d and %d" % [guess.tick,
				view.shown_pods(), view.tows_shown(), pods.size(), tows])
		var state: String = "pods %d tows %d" % [view.shown_pods(), view.tows_shown()]
		if states.is_empty() or states[-1] != state:
			states.append(state)
		towed_for = towed_for + 1 if tows > 0 else 0
		if tows > 0 and view.tows_shown() > 0:
			_judge_tow(session, view, pods[0], agreed.pods.rules.trail)

	func _judge_tow(session: LocalSession, view: CoopPodView, pod: EscapePod, trail: float) -> void:
		# A frame here ends on a tick, so the ships are drawn where they were a tick ago.
		var ship: ShipState = session.previous_ship() if session.own_ship == TOWER else session.previous_others()[0]
		var line: Transform3D = (view.get_node("Tow%d" % LOST) as Node3D).transform
		var start: Vector3 = line.origin - line.basis.y * 0.5
		var end: Vector3 = line.origin + line.basis.y * 0.5
		var place: Vector3 = view.pod_position(LOST)
		if start.distance_to(ship.position) > 0.01 or end.distance_to(place) > 0.01:
			_fail("the tow line runs from %s to %s, the drawn ship is at %s and the pod at %s" % [start, end,
				ship.position, place])
		if towed_for > SETTLED:
			worst_m = maxf(worst_m, place.distance_to(ship.position + ship.orientation.z * trail))
			agreed_off_m = maxf(agreed_off_m, place.distance_to(pod.position))

	func _fail(what: String) -> void:
		if problem.is_empty():
			problem = what


class PodSoak:
	extends "res://tests/net_soak_others.gd"
	var seen: Array[Seen] = [Seen.new(), Seen.new()]

	func _sim() -> Sim:
		return PodSoak.quiet_header().run()

	## The tow's level without robots, whose shots would end the feint.
	static func quiet_header() -> Replay:
		var header: Replay = Tow._header()
		header.robots.clear()
		return header

	func _fly_tick(i: int) -> bool:
		if not super(i):
			return false
		seen[i].draw(watching[i])
		return true

	func stop() -> void:
		super()
		for eyes: Seen in seen:
			eyes.world.free()


func test_a_pod_shows_when_the_ship_is_lost_and_follows_the_drawn_tower() -> String:
	var soak: PodSoak = PodSoak.new(0, LINK_SEED, LATENCY_MSEC, 0.0, true, 0, true)
	var tow: SurePilot = SurePilot.new()
	var feint: FeintPilot = FeintPilot.new()
	soak.players = 2
	soak.pilots = [tow, feint]
	var problem: String = soak.start(MAX_FRAMES)
	if problem.is_empty():
		tow.guess = soak.clients[TOWER].prediction.predicted
		tow.agreed = soak.clients[TOWER].sim
		feint.sim = soak.clients[LOST].sim
		if not soak.run_until(func() -> bool: return soak.seen[0].states.size() >= 4 and soak.seen[1].states.size() >= 4,
				MAX_FRAMES):
			problem = "the pod was not brought home: %s, %s" % [soak.seen[0].states, soak.error]
	if problem.is_empty():
		problem = soak.check()
	for ship: int in 2:
		var eyes: Seen = soak.seen[ship]
		print("  ship %d: %d wrong losses guessed, %s, pod at most %.2f m off its place, %.2f m from the agreed one" % [
			ship, eyes.taken_back, eyes.states, eyes.worst_m, eyes.agreed_off_m])
		if problem.is_empty():
			problem = _judge(eyes)
			if not problem.is_empty():
				problem = "ship %d: %s" % [ship, problem]
	if problem.is_empty() and soak.seen[TOWER].taken_back == 0:
		problem = "no guessed loss was taken back, so nothing was shown"
	soak.stop()
	return problem


static func _judge(eyes: Seen) -> String:
	if not eyes.problem.is_empty():
		return eyes.problem
	if eyes.states != ["pods 0 tows 0", "pods 1 tows 0", "pods 1 tows 1", "pods 0 tows 0"]:
		return "drawn %s, expected no pod, a floating pod, a towed pod, then none" % [eyes.states]
	if eyes.worst_m > NEAR_M:
		return "the pod is drawn %.2f m from its place behind the drawn ship" % eyes.worst_m
	return ""
