class_name CoopOutFirstFlight
extends RefCounted

## Three players over 127.0.0.1 who leave a mine one after the other (#3000,
## COOP-4), for `test_coop_flow_out_first.gd`; its header and pilots also flew
## `m5_out_first.replay`. The level is one room with the iris 3 m behind ship
## 0's start. Ship 0 shoots the reactor and flies out, the others go when told.

const RUN_SEED: int = 3000
const PLAYERS: int = 3
const SHIP_FILE: String = "res://data/ships/default_ship.json"
const WEAPON_DIR: String = "res://data/weapons/"
const ROOM_MIN_MM: Vector3i = Vector3i(-10000, -10000, -100000)
const ROOM_MAX_MM: Vector3i = Vector3i(10000, 10000, 3000)
## 15 m ahead of ship 0's guns; one shot destroys it.
const REACTOR_JSON: String = '{"position": [0, 0, -15], "radius": 2, "hull": 1,' \
	+ ' "meltdown_seconds": 60, "exit_radius": 2}'
const IRIS_FRONT: Vector3 = Vector3(0, 0, 1.5)
const CONNECT_TRIES: int = 6000


## Holds its start until `leaves`, then flies to the iris. Ship 0 shoots the
## reactor first and leaves by itself.
class Leaver extends ShipInputSource:
	var sim: Sim = null
	var own: int = 0
	var leaves: bool = false

	func next_input(_tick: int) -> ShipInput:
		if sim == null:
			return ShipInput.new()
		var ship: ShipState = sim.ships[own]
		if own == 0 and not sim.reactor.destroyed:
			return ShipInput.new(Vector3i.ZERO, Vector3i.ZERO, false, false, true)
		if not leaves:
			return ShipInput.new()
		var push: Vector3 = ((IRIS_FRONT - ship.position) * 0.6 - ship.velocity * 0.8).limit_length(1.0)
		return ShipInput.new(Vector3i((push * 1000.0).round()))


## How many play, the host among them, and how many metres farther from the iris the
## joiners' ships start (#3240). Set before `start`.
var players: int = PLAYERS
var joiners_away_m: float = 0.0
## By player: 0 is the host. The joiners may be welcomed to either ship.
var games: Array[HostedCoop] = []
var pilots: Array[Leaver] = []
var sessions: Array[LocalSession] = []


## Starts the game with everybody in it. Empty, or what went wrong.
func start() -> String:
	for player: int in players:
		games.append(HostedCoop.new())
		pilots.append(Leaver.new())
		var problem: String = games[0].open(header(players, joiners_away_m), pilots[0], "127.0.0.1") if player == 0 else \
			games[player].join(header(players, joiners_away_m), pilots[player], "127.0.0.1", games[0].port())
		if problem != "":
			return "player %d: %s" % [player, problem]
	for tries: int in CONNECT_TRIES:
		for game: HostedCoop in games:
			game.tick()
		if not games.any(func(game: HostedCoop) -> bool: return game.waiting()):
			break
		OS.delay_usec(300)
	for player: int in players:
		if games[player].waiting():
			return "the game never started for player %d: %s" % [player, games[player].problems()]
		pilots[player].own = games[player].client.own_ship
		pilots[player].sim = games[player].client.sim
		var session: LocalSession = LocalSession.new(RUN_SEED)
		session.fly_hosted(games[player])
		sessions.append(session)
	pilots[0].leaves = true
	return ""


## One frame on every headset.
func frame() -> void:
	for session: LocalSession in sessions:
		session.advance(ShipState.TICK_DT)
	OS.delay_usec(300)


func agreed(player: int) -> Sim:
	return games[player].client.sim


func stop() -> void:
	for index: int in range(games.size() - 1, -1, -1):
		games[index].stop()


static func header(ships: int = PLAYERS, joiners_away: float = 0.0) -> Replay:
	var made: Replay = Replay.new(RUN_SEED, ships)
	made.set_box(ROOM_MIN_MM - Vector3i(0, 0, roundi(joiners_away * 1000.0)), ROOM_MAX_MM)
	for ship: int in ships:
		var away: Vector3 = Vector3(0, 0, -joiners_away) if ship > 0 else Vector3.ZERO
		made.set_start_pose(ship, CoopStart.offset(ship) + away, Vector3(0, 0, -1))
	made.reactor = ReactorState.parse_json(REACTOR_JSON)
	var loadout: ShipLoadout = ShipTuning.parse_json(FileAccess.get_file_as_string(SHIP_FILE)).loadout
	var texts: Dictionary = {}
	for id: String in loadout.weapon_ids():
		texts[id] = FileAccess.get_file_as_string(WEAPON_DIR + id + ".json")
	loadout.resolve(texts)
	made.loadout = loadout
	return made
