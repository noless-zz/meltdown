extends RefCounted

## Shared constants and helpers for the reactor test files. They live in a base
## script rather than in one test file so the reactor tests could be split by
## subject under the 300-line limit (issue #2122) while both files use one copy.


const G2_LEVEL: String = "res://data/levels/g2_level.json"
const PULSE: String = "res://data/weapons/pulse_cannon.json"
## 40 hull against the pulse cannon's 8 damage: five shots. Two seconds of meltdown.
const REACTOR_JSON: String = '{"position": [0, 0, -30], "radius": 2, "hull": 40, "meltdown_seconds": 2}'
const LEVEL_WITHOUT: String = '{"boxes": [{"min": [-10, -10, -100], "max": [10, 10, 10]}],' \
	+ ' "start": {"position": [0, 0, 0], "facing": [0, 0, -1]}, "robots": []'


func _reactor() -> ReactorState:
	return ReactorState.parse_json(REACTOR_JSON)


## One ship at the origin facing -z, in one box, with the reactor 30 m ahead.
func _sim(armed: bool) -> Sim:
	var sim: Sim = Sim.new(310, 1, BoxBounds.new(Vector3(-10, -10, -100), Vector3(10, 10, 10)))
	sim.set_reactor(_reactor())
	if armed:
		var loadout: ShipLoadout = ShipLoadout.new()
		loadout.set_slot("primary", 0, "pulse_cannon",
			WeaponDef.parse_json(FileAccess.get_file_as_string(PULSE)))
		sim.equip(loadout)
	return sim


## Like `_sim`, but the first tick records the exit 8 m behind the ship, so it
## does not escape when the reactor dies and the countdown keeps running (#750).
func _sim_away_from_exit() -> Sim:
	var sim: Sim = _sim(true)
	sim.ships[0].position = Vector3(0, 0, 8)
	sim.step(_idle())
	sim.ships[0].position = Vector3.ZERO
	return sim


func _fire() -> Array[ShipInput]:
	var input: ShipInput = ShipInput.new()
	input.fire_primary = true
	return [input]


func _idle() -> Array[ShipInput]:
	return [ShipInput.new()]


## Steps `sim` until its reactor is destroyed, at most `limit` ticks. Returns the
## REACTOR_DESTROYED events seen over every tick.
func _fire_until_destroyed(sim: Sim, limit: int) -> Array[SimEvent]:
	var events: Array[SimEvent] = []
	for i: int in limit:
		sim.step(_fire())
		for event: SimEvent in sim.last_events:
			if event.kind == SimEvent.Kind.REACTOR_DESTROYED:
				events.append(event)
		if sim.reactor.destroyed:
			break
	return events


func _replay(hull: float) -> Replay:
	var replay: Replay = Replay.new(310, 1)
	replay.set_box(Vector3i(-10000, -10000, -100000), Vector3i(10000, 10000, 10000))
	replay.reactor = ReactorState.parse_json(REACTOR_JSON.replace('"hull": 40', '"hull": %s' % hull))
	var loadout: ShipLoadout = ShipLoadout.new()
	loadout.set_slot("primary", 0, "pulse_cannon",
		WeaponDef.parse_json(FileAccess.get_file_as_string(PULSE)))
	replay.loadout = loadout
	for i: int in 120:
		replay.add_tick(_fire())
	return replay
