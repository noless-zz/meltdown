extends RefCounted

## Each pilot feels their own ship's events and no one else's (#2697, MP-1,
## MP-2): two ships in one sim ram the far wall of a box, and `CoopFeelCheck`
## feeds each event through the frame's own cue path for the host (ship 0)
## and for a joiner (ship 1). Before #2698 every headset felt ship 0.

const FORWARD_Q: Vector3i = Vector3i(0, 0, -1000)
## The far wall is 40 m ahead; four seconds is plenty to reach it.
const TICKS: int = 240
const BOTH: Array[int] = [0, 1]


## A box 10 m wide and high whose far wall is 40 m ahead of the start points.
static func _sim() -> Sim:
	var sim: Sim = Sim.new(3, 2, BoxBounds.new(Vector3(-5.0, -5.0, -40.0), Vector3(5.0, 5.0, 5.0)))
	sim.set_start_pose(0, Vector3(-2.5, 0.0, 0.0), Basis.IDENTITY)
	sim.set_start_pose(1, Vector3(2.5, 0.0, 0.0), Basis.IDENTITY)
	return sim


## Flies `sim` for TICKS with the ships in `thrusting` at full forward thrust
## and returns every event.
static func _fly(sim: Sim, thrusting: Array[int]) -> Array[SimEvent]:
	var events: Array[SimEvent] = []
	for tick: int in TICKS:
		var inputs: Array[ShipInput] = []
		for ship: int in sim.ships.size():
			inputs.append(ShipInput.new(FORWARD_Q if thrusting.has(ship) else Vector3i.ZERO))
		sim.step(inputs)
		events.append_array(sim.last_events)
	return events


static func _armour(ship: ShipState) -> float:
	return ship.shield + ship.hull


func test_a_joiners_wall_hit_is_the_joiners_alone() -> String:
	var sim: Sim = _sim()
	var full: float = _armour(sim.ships[1])
	var thrusting: Array[int] = [1]
	var events: Array[SimEvent] = _fly(sim, thrusting)
	var hits: int = 0
	for event: SimEvent in events:
		if event.kind == SimEvent.Kind.WALL_IMPACT:
			if event.ship != 1:
				return "a wall impact was given to ship %d" % event.ship
			hits += 1
	if hits == 0:
		return "ship 1 never hit the far wall"
	if not _armour(sim.ships[1]) < full:
		return "ship 1 took no damage from %d wall hits" % hits
	if _armour(sim.ships[0]) != full:
		return "ship 0 took damage while it sat still"
	return ""


func test_the_host_feels_its_own_hits_only() -> String:
	var sim: Sim = _sim()
	var verdict: Dictionary = CoopFeelCheck.judge(_fly(sim, BOTH), 0, sim.ships[0])
	if verdict["own"] == 0 or verdict["checked"] == verdict["own"]:
		return "the flight did not give both ships felt events: %s" % verdict
	return CoopFlowKnown.verdicts({
		"feel.host.own_missed": verdict["missed"],
		"feel.host.other_felt": verdict["foreign"],
	})


func test_the_joiner_feels_its_own_hits_only() -> String:
	var sim: Sim = _sim()
	var verdict: Dictionary = CoopFeelCheck.judge(_fly(sim, BOTH), 1, sim.ships[1])
	if verdict["own"] == 0 or verdict["checked"] == verdict["own"]:
		return "the flight did not give both ships felt events: %s" % verdict
	return CoopFlowKnown.verdicts({
		"feel.joiner.own_missed": verdict["missed"],
		"feel.joiner.other_felt": verdict["foreign"],
	})


func test_a_mark_that_no_longer_fails_is_reported() -> String:
	var marks: Dictionary = {"feel.joiner.own_missed": 2698}
	if CoopFlowKnown.verdict_with(marks, "feel.joiner.own_missed", "") == "":
		return "a passing check with a mark was not reported"
	if CoopFlowKnown.verdict_with(marks, "feel.joiner.own_missed", "missed") != "":
		return "a failing check with a mark was reported"
	if CoopFlowKnown.verdict_with(marks, "feel.host.own_missed", "missed") == "":
		return "a failing check with no mark was not reported"
	return ""
