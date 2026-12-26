extends RefCounted

## One lost-ship flight over a slow link (#2962, COOP-3, MP-8, MP-6): three
## predicting clients on a generated level at 150 ms one way and 2% loss. One
## ship is destroyed, a teammate tows its pod to the repair point and it flies on;
## meanwhile the third player drops, stays away 10 s or more, comes back with the
## token while the pod is about, takes the host's state and flies on.
##
## `NetSoak.check` compares the hashes the host sends, one a second. A tow can
## start a tick late and be level again within one, so here every peer's state is
## also hashed on every tick from the loss of the ship to its repair.

const NetSoak := preload("res://tests/net_soak.gd")
const LostLevel := preload("res://tests/net_soak_lost_level.gd")
const LostPilot := preload("res://tests/net_soak_lost_pilot.gd")
const LATENCY_MSEC: int = 150
const LOSS: float = 0.02
## Frames each part of the story may take: over twice what the slowest needs.
const MAX_FRAMES: int = 10000
## Flown on once the story is told, so two more hashes are compared.
const AFTER_TICKS: int = 2 * NetHost.HASH_INTERVAL


## Tells the flight of each tick the host has stepped.
class HostTicks:
	extends SimPhaseMarks
	var stepped: Callable = Callable()

	func end(phase: Phase) -> void:
		if phase == Phase.TICK:
			stepped.call()


var level: LostLevel = null
var soak: NetSoak = null
## The first tick two peers' states differed on, or -1, and ticks compared.
var differed_at: int = -1
var ticks_compared: int = 0

## State hash by tick, from the first peer to reach it.
var _hashes: Dictionary[int, int] = {}


func _init(level_seed: int, after_reactor: bool, link_seed: int) -> void:
	level = LostLevel.new(level_seed, after_reactor)
	soak = NetSoak.new(level_seed, link_seed, LATENCY_MSEC, LOSS, true, 0, true)
	soak.players = LostLevel.PLAYERS
	soak.start_together = true
	soak.level = level


## Flies it. Returns "" or the first problem: a difference between peers, or a
## flight that did not show what it is for.
func fly() -> String:
	var problem: String = _fly()
	if differed_at >= 0:
		problem = "two peers' states differed at tick %d" % differed_at
	elif soak.error.is_empty() and soak.host != null:
		var checked: String = soak.check()
		problem = checked if not checked.is_empty() else problem
	# These hold this flight, which holds the session: nothing would be freed.
	if soak.host != null:
		soak.host.sim.phase_marks = null
	for client: NetClient in soak.clients:
		client.agreed_tick = Callable()
	soak.stop()
	return problem


func summary() -> String:
	return "%s; %d ticks compared by every peer; %s" % [level.summary(), ticks_compared, soak.summary()]


func _fly() -> String:
	var problem: String = soak.start(MAX_FRAMES)
	if not problem.is_empty():
		return problem
	var host: NetHost = soak.host
	var marks: HostTicks = HostTicks.new()
	marks.stepped = func() -> void: _compare(host.sim)
	host.sim.phase_marks = marks
	for ship: int in LostLevel.PLAYERS:
		_listen(ship)
	if not soak.run_until(func() -> bool: return level.begun_at >= 0, MAX_FRAMES):
		return _stuck()
	level.left_at = host.sim.tick
	problem = soak.drop(LostPilot.LEAVER)
	if not problem.is_empty():
		return problem
	if not soak.run_until(func() -> bool: return level.towed_at >= 0 \
			and host.sim.tick >= level.left_at + LostPilot.AWAY_TICKS, MAX_FRAMES):
		return _stuck()
	problem = soak.rejoin(LostPilot.LEAVER)
	if not problem.is_empty():
		return problem
	_listen(LostPilot.LEAVER)
	# The host waits for the player's first input, so it still is at the state's tick.
	if not soak.run_until(func() -> bool: return host.rejoins == 1, MAX_FRAMES):
		return _stuck()
	level.returned(host.sim)
	problem = _state_problem(host.sim.state_hash())
	if not problem.is_empty():
		return problem
	if not soak.run_until(level.told, MAX_FRAMES):
		return _stuck()
	var last: int = host.sim.tick + AFTER_TICKS
	if not soak.run_until(func() -> bool: return _slowest() >= last, MAX_FRAMES):
		return _stuck()
	var back: NetClient = soak.clients[LostPilot.LEAVER]
	var first: int = (back.rejoined_at / NetHost.HASH_INTERVAL + 1) * NetHost.HASH_INTERVAL
	if back.rejoined_at != level.returned_at or back.first_hash_match != first:
		return "the player came back at tick %d with the state of %d and first matched at %d, not %d" % [
				level.returned_at, back.rejoined_at, back.first_hash_match, first]
	return level.missing()


## The state the player who came back took, before any tick is flown on it: a
## tow left out of it is taken up again by the next tick, and no hash shows it.
func _state_problem(sent_hash: int) -> String:
	var back: NetClient = soak.clients[LostPilot.LEAVER]
	if not soak.run_until(func() -> bool: return back.rejoined_at >= 0, MAX_FRAMES):
		return _stuck()
	if back.sim.tick == level.returned_at and back.sim.state_hash() != sent_hash:
		return "the state taken at tick %d is not the one the host sent" % back.sim.tick
	return ""


func _listen(ship: int) -> void:
	soak.clients[ship].agreed_tick = func(client: NetClient) -> void:
		if ship == 0:
			level.watch(client)
		_compare(client.sim)


## Every peer calls this after each tick: the first to reach one keeps its hash
## and the others, up to 300 ms later, are held to it.
func _compare(sim: Sim) -> void:
	if not sim.pods.ejected[LostPilot.LOST] or sim.pods.pods.is_empty():
		return
	var own: int = sim.state_hash()
	if not _hashes.has(sim.tick):
		_hashes[sim.tick] = own
		ticks_compared += 1
	elif _hashes[sim.tick] != own and differed_at < 0:
		differed_at = sim.tick


func _stuck() -> String:
	if not soak.error.is_empty():
		return soak.error
	var missing: String = level.missing()
	return "%s in %d frames" % [missing if not missing.is_empty() else "the flight did not end", MAX_FRAMES]


func _slowest() -> int:
	var tick: int = soak.host.sim.tick
	for client: NetClient in soak.clients:
		tick = mini(tick, client.sim.tick)
	return tick
