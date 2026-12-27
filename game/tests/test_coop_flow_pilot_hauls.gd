extends RefCounted

## What each pilot brought out, over the network (#3017 review, criterion 4;
## RUN-7, COOP-5, MP-1): a host and a joiner over 127.0.0.1, each with its own
## `HostedCoop` and `LocalSession`, as each headset flies. Each takes its own
## heap at its start, the joiner holds at a trapped miner, the host shoots the
## reactor (its grant goes to the host) and flies back to the exit, where the
## joiner waits. Once both have escaped, each headset's escape screen is read
## through `EscapeEndWiring.banked_rows`, as the scene shows it: both give the
## same row per pilot ("You" for their own), and the pilots' components add up
## to the team's banked row.

const SEED: int = 3017
const DEFAULT_SHIP: String = "res://data/ships/default_ship.json"
const WEAPON_DIR: String = "res://data/weapons/"
const ROOM_MIN_MM: Vector3i = Vector3i(-12000, -10000, -30000)
const ROOM_MAX_MM: Vector3i = Vector3i(12000, 10000, 12000)
const COMPONENTS: String = "{\"pickup_reach\": 2.5, \"reactor_grant\": {\"id\": \"core_glass\", \"first_level\": 1, \"count\": 2, \"per_level\": 0}}"
const RESCUE: String = "{\"rescue_reach\": 4.0, \"hold_seconds\": 1.0}"
## Off to the side of the exit, inside its 4 m, so the host flying back does not touch the joiner.
const BESIDE_EXIT: Vector3 = Vector3(2.0, 0.0, -2.0)
const MOST_FRAMES: int = 1500
const CONNECT_TRIES: int = 3000


## The level with a heap at each start before the first tick, the same on every headset.
class HeapedHeader extends Replay:
	var heaps: Array[ComponentItem] = []

	func _init(p_seed: int, p_ships: int) -> void:
		super(p_seed, p_ships)

	func run() -> Sim:
		var sim: Sim = super()
		if sim != null:
			for heap: ComponentItem in heaps:
				sim.components.append(ComponentItem.new(heap.kind_id, heap.count, heap.position))
		return sim


## Holds still, fires at the reactor ahead at tick `AT`, then backs off to the exit.
class HostPilot extends ShipInputSource:
	const AT: int = 150
	const FOR: int = 30

	func next_input(tick: int) -> ShipInput:
		if tick < AT:
			return ShipInput.new()
		if tick < AT + FOR:
			return ShipInput.new(Vector3i.ZERO, Vector3i.ZERO, false, false, true)
		return ShipInput.new(Vector3i(0, 0, 1000))


static func _header() -> HeapedHeader:
	var header: HeapedHeader = HeapedHeader.new(SEED, 2)
	header.set_box(ROOM_MIN_MM, ROOM_MAX_MM)
	header.set_start_pose(0, Vector3.ZERO, Vector3(0, 0, -1))
	header.set_start_pose(1, Vector3(6, 0, 0), Vector3(0, 0, -1))
	var exit: Vector3 = header.run().exit_point(1)
	var joiner_at: Vector3 = exit + BESIDE_EXIT
	header.set_start_pose(1, joiner_at, Vector3(0, 0, -1))
	var loadout: ShipLoadout = ShipTuning.parse_json(FileAccess.get_file_as_string(DEFAULT_SHIP)).loadout
	var texts: Dictionary = {}
	for id: String in loadout.weapon_ids():
		texts[id] = FileAccess.get_file_as_string(WEAPON_DIR + id + ".json")
	loadout.resolve(texts)
	header.loadout = loadout
	var reactor: ReactorState = ReactorState.new()
	reactor.position_mm = Vector3i(0, 0, -10000)
	reactor.max_hull = 1.0
	reactor.hull = 1.0
	reactor.meltdown_seconds = 60.0
	header.reactor = reactor
	header.component_rules = ComponentPickup.parse_json(COMPONENTS)
	header.rescue_rules = MinerRescue.parse_json(RESCUE)
	header.miners = [Vector3i(joiner_at * 1000.0)] as Array[Vector3i]
	header.heaps = [ComponentItem.new("scrap_alloy", 2, Vector3.ZERO), ComponentItem.new("scrap_alloy", 3, joiner_at),
		ComponentItem.new("cell_salts", 1, joiner_at)] as Array[ComponentItem]
	return header


func test_both_headsets_list_each_pilots_haul_the_same_and_it_adds_up() -> String:
	var host: HostedCoop = HostedCoop.new()
	var joiner: HostedCoop = HostedCoop.new()
	var problem: String = host.open(_header(), HostPilot.new(), "127.0.0.1")
	if problem == "":
		problem = joiner.join(_header(), ShipInputSource.new(), "127.0.0.1", host.port())
	var sessions: Array[LocalSession] = []
	if problem == "":
		problem = _start(host, joiner, sessions)
	if problem == "":
		problem = _fly(sessions)
	if problem == "":
		problem = _compare(_rows(sessions[0]), _rows(sessions[1]))
	joiner.stop()
	host.stop()
	return problem


static func _start(host: HostedCoop, joiner: HostedCoop, sessions: Array[LocalSession]) -> String:
	for tries: int in CONNECT_TRIES:
		host.tick()
		joiner.tick()
		if joiner.client.own_ship >= 0 and not host.waiting() and not joiner.waiting():
			break
		OS.delay_msec(1)
	if joiner.client.own_ship != 1 or host.waiting() or joiner.waiting():
		return "the game never started: %s %s" % [host.problems(), joiner.problems()]
	for coop: HostedCoop in [host, joiner]:
		var session: LocalSession = LocalSession.new()
		session.fly_hosted(coop)
		sessions.append(session)
	return ""


## Flies both headsets until each one's game has both ships escaped.
static func _fly(sessions: Array[LocalSession]) -> String:
	for frame: int in MOST_FRAMES:
		for session: LocalSession in sessions:
			session.advance(ShipState.TICK_DT)
		if sessions.all(func(session: LocalSession) -> bool:
				var agreed: Sim = session.hosted.client.sim  # What the screens read (#3025).
				return agreed.outcome() == ExitRule.Outcome.ESCAPED and agreed.ships.all(
					func(ship: ShipState) -> bool: return ship.escaped)):
			return ""
		OS.delay_msec(1)
	var sim: Sim = sessions[0].sim
	return "after %d frames the host's game has the reactor %s, escapes %s, %s taken" % [MOST_FRAMES,
		"destroyed" if sim.reactor.destroyed else "alive", sim.ships.map(func(ship: ShipState) -> bool: return ship.escaped),
		EscapeEndWiring.taken_by_ship(sim)]


## The escape screen's rows on `session`'s headset, as the scene draws them.
static func _rows(session: LocalSession) -> Array[Dictionary]:
	var wiring: EscapeEndWiring = EscapeEndWiring.new()
	wiring.coop_run = CoopRun.new(SEED, false)
	wiring.in_coop = true
	return wiring.banked_rows(session)


## Why the host's and the joiner's rows differ or do not add up, or "".
static func _compare(host_rows: Array[Dictionary], joiner_rows: Array[Dictionary]) -> String:
	var headings: Array = [host_rows.map(_heading), joiner_rows.map(_heading)]
	if headings != [["Banked", "You brought out", "Pilot 2 brought out"], ["Banked", "Pilot 1 brought out", "You brought out"]]:
		return "the headsets list %s and %s" % headings
	for row: int in host_rows.size():
		if host_rows[row]["entries"] != joiner_rows[row]["entries"]:
			return "row %d reads %s on the host and %s on the joiner" % [row, host_rows[row]["entries"],
				joiner_rows[row]["entries"]]
	var team: Dictionary = _counts(host_rows[0])
	var summed: Dictionary = {}
	var miners: Array[int] = []
	for row: int in [1, 2]:
		var counts: Dictionary = _counts(host_rows[row])
		miners.append(int(counts.get(EndScreenLists.MINERS_ID, 0)))
		counts.erase(EndScreenLists.MINERS_ID)
		for id: String in counts:
			summed[id] = int(summed.get(id, 0)) + int(counts[id])
	if summed != team or summed != {"scrap_alloy": 5, "cell_salts": 1, "core_glass": 2}:
		return "the pilots took %s and the team banked %s" % [summed, team]
	var want_miners: Array[int] = [0, 1]
	if miners != want_miners:
		return "the pilots brought out %s miners" % [miners]
	return "" if _counts(host_rows[1]).get("core_glass", 0) == 2 else "the reactor's grant is not the host's: %s" % host_rows[1]


static func _heading(row: Dictionary) -> String:
	return row["heading"]


static func _counts(row: Dictionary) -> Dictionary:
	var counts: Dictionary = {}
	for entry: Dictionary in row["entries"]:
		counts[entry["id"]] = entry["count"]
	return counts
