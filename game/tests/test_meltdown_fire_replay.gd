extends RefCounted

## Fire carried by replays (#480, RUN-4, ARC-1, ARC-2): a run through a fire gives
## the same hash twice and read back from text, without moving any earlier hash.
## Separate from `test_meltdown_fire.gd` so that file has room for fire's own
## follow-ups (#2069).

const REACTOR_JSON: String = '{"position": [0, 0, -30], "radius": 2, "hull": 40, "meltdown_seconds": 60}'
const PULSE: String = "res://data/weapons/pulse_cannon.json"


## Flies towards the reactor shooting it, then turns back for the exit at the
## start through the fire that fell behind it.
func _replay() -> Replay:
	var replay: Replay = Replay.new(480, 1)
	replay.set_box(Vector3i(-10000, -10000, -100000), Vector3i(10000, 10000, 10000))
	replay.reactor = ReactorState.parse_json(REACTOR_JSON)
	var loadout: ShipLoadout = ShipLoadout.new()
	loadout.set_slot("primary", 0, "pulse_cannon",
		WeaponDef.parse_json(FileAccess.get_file_as_string(PULSE)))
	replay.loadout = loadout
	replay.debris = MeltdownDebris.parse_json('[{"position": [0, 0, -8], "size": [8, 8, 2],'
		+ ' "after_seconds": 0.1, "kind": "fire", "damage_per_second": 40}]')
	var attack: ShipInput = ShipInput.from_floats(Vector3(0, 0, -1), Vector3.ZERO)
	attack.fire_primary = true
	for i: int in 90:
		replay.add_tick([attack])
	for i: int in 180:
		replay.add_tick([ShipInput.from_floats(Vector3(0, 0, 1), Vector3.ZERO)])
	return replay


func test_a_replay_with_fire_gives_the_same_hash_twice_and_from_text() -> String:
	var replay: Replay = _replay()
	var first: Sim = replay.run()
	if first == null or not first.reactor.destroyed:
		return "the run did not destroy the reactor: %s" % replay.run_error
	var ship: ShipState = first.ships[0]
	if not first.debris.is_burning(0) or not ship.escaped:
		return "the ship did not get home through the fire: %s, escaped %s" % [ship.position,
			ship.escaped]
	if ship.shield >= ship.max_shield or ship.hull != ship.max_hull:
		return "flying through the fire left shield %s hull %s" % [ship.shield, ship.hull]
	var unlit: Replay = _replay()
	unlit.debris = null
	var cold: Sim = unlit.run()
	if cold == null or cold.ships[0].shield != cold.ships[0].max_shield:
		return "the flight hurts the ship without fire, the test proves nothing"
	var second: Sim = _replay().run()
	if second.state_hash() != first.state_hash():
		return "the same level and inputs gave two hashes"
	replay.expected_hash = first.state_hash()
	var text: String = replay.to_text()
	if not text.contains('"kind":"fire","damage_per_second":40.0'):
		return "the debris line lost the fire:\n%s" % text
	var read: Replay = Replay.from_text(text)
	if read.error != "":
		return read.error
	var again: Sim = read.run()
	if again == null or again.state_hash() != read.expected_hash:
		return "the replay read back from text ends elsewhere"
	if read.to_text() != text:
		return "the debris line does not read back to itself"
	return ""
