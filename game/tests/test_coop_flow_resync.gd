extends RefCounted

## The co-op flow for #2931 (MP-2, MP-8): a host and a joiner over 127.0.0.1,
## each with its own `HostedCoop` flown by its own `LocalSession`, as each headset
## flies, both firing. One value of the joiner's agreed game is changed by hand.
## The joiner takes the host's state and flies on, and what its scene draws of the
## other ship and of the bolts is drawn on every frame through it. The runner
## fails a test on any script error.

const SEED: int = 2931
const DEFAULT_SHIP: String = "res://data/ships/default_ship.json"
const WEAPON_DIR: String = "res://data/weapons/"
const ROOM_MIN_MM: Vector3i = Vector3i(-12000, -10000, -30000)
const ROOM_MAX_MM: Vector3i = Vector3i(12000, 10000, 5000)
const STARTS: Array[Vector3] = [Vector3(-4, 0, 0), Vector3(4, 0, 0)]
const TRIES: int = 3000
## Frames flown before the change, and after the host's state was taken.
const BEFORE_FRAMES: int = 90
const AFTER_FRAMES: int = 400


## Drifts ahead slowly, firing the primary guns, every tick.
class Gunner extends ShipInputSource:
	func next_input(_tick: int) -> ShipInput:
		return ShipInput.new(Vector3i(0, 0, -100), Vector3i(0, 60, 0), false, false, true)


static func _header() -> Replay:
	var header: Replay = Replay.new(SEED, 2)
	header.set_box(ROOM_MIN_MM, ROOM_MAX_MM)
	for ship: int in STARTS.size():
		header.set_start_pose(ship, STARTS[ship], Vector3(0, 0, -1))
	var loadout: ShipLoadout = ShipTuning.parse_json(FileAccess.get_file_as_string(DEFAULT_SHIP)).loadout
	var texts: Dictionary = {}
	for id: String in loadout.weapon_ids():
		texts[id] = FileAccess.get_file_as_string(WEAPON_DIR + id + ".json")
	loadout.resolve(texts)
	header.loadout = loadout
	return header


func test_a_joiner_out_of_step_takes_the_hosts_state_and_flies_on() -> String:
	var host: HostedCoop = HostedCoop.new()
	var joiner: HostedCoop = HostedCoop.new()
	var ships: OtherShipsView = OtherShipsView.new()
	var bolts: ProjectileView = ProjectileView.new()
	var problem: String = host.open(_header(), Gunner.new(), "127.0.0.1")
	if problem == "":
		problem = joiner.join(_header(), Gunner.new(), "127.0.0.1", host.port())
	if problem == "":
		problem = _fly(host, joiner, ships, bolts)
	ships.free()
	bolts.free()
	joiner.stop()
	host.stop()
	return problem


static func _fly(host: HostedCoop, joiner: HostedCoop, ships: OtherShipsView, bolts: ProjectileView) -> String:
	for tries: int in TRIES:
		host.tick()
		joiner.tick()
		if joiner.client.own_ship >= 0 and not host.waiting() and not joiner.waiting():
			break
		OS.delay_msec(1)
	if joiner.waiting() or joiner.client.own_ship != 1:
		return "the game never started: %s %s" % [host.problems(), joiner.problems()]
	var sessions: Array[LocalSession] = [LocalSession.new(), LocalSession.new()]
	sessions[0].fly_hosted(host)
	sessions[1].fly_hosted(joiner)
	var client: NetClient = joiner.client
	for frame: int in BEFORE_FRAMES:
		_frame(sessions, ships, bolts)
	if not client.desyncs.is_empty() or client.hash_checks == 0:
		return "before the change: %d hashes matched, desyncs %s" % [client.hash_checks, client.desyncs]
	client.sim.ships[0].hull -= 7.0
	for tries: int in TRIES:
		_frame(sessions, ships, bolts)
		if client.resync.answers > 0:
			break
	var found: int = client.desyncs.size()
	var matched: int = client.hash_checks
	if client.resync.answers != 1 or found == 0:
		return "the joiner asked %d times and got %d answers, desyncs %s" % [
				client.resync.asked, client.resync.answers, client.desyncs]
	var most_bolts: int = 0
	for frame: int in AFTER_FRAMES:
		_frame(sessions, ships, bolts)
		most_bolts = maxi(most_bolts, sessions[1].current_projectiles().size())
	if client.resync.asked != 1 or client.desyncs.size() != found or client.hash_checks < matched + 4:
		return "after the state: asked %d times, %d hashes matched, desyncs %s" % [
				client.resync.asked, client.hash_checks - matched, client.desyncs]
	if client.error != "" or host.problems() != "":
		return "after the state: '%s' '%s'" % [client.error, host.problems()]
	if most_bolts == 0 or sessions[1].current_others().size() != 1:
		return "after the state %d bolts and %d other ships were drawn" % [
				most_bolts, sessions[1].current_others().size()]
	return ""


## One frame on both headsets, the joiner's drawn as `CombatWiring` draws it.
static func _frame(sessions: Array[LocalSession], ships: OtherShipsView, bolts: ProjectileView) -> void:
	for session: LocalSession in sessions:
		session.advance(ShipState.TICK_DT)
	var seen: LocalSession = sessions[1]
	ships.show_ships(seen.previous_others(), seen.current_others(), seen.interpolation_fraction)
	bolts.show_projectiles(seen.current_projectiles(), seen.interpolation_fraction)
	OS.delay_msec(1)
