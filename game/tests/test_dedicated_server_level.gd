extends RefCounted

## The level a dedicated server hosts is the one a headset hosts (#3020, MP-3):
## its header has the same robots, pods, repair point and shipped rules for
## drops, rescue, alarm and rolls (CRF-1, SLV-3, RUN-6), and two clients see a
## robot of it drop its components with every hash equal (MP-2).
##
## Each test starts the server as `--host` does. The loop is bounded by
## `TIME_LIMIT_MSEC`, so a socket that never delivers fails instead of hanging.

## A level with two miners and a robot near the start whose drop roll is not empty.
const SEED: int = 9
const PLAYERS: int = 2
## Ticks flown on after the drop, so several hashes cover it.
const TICKS_AFTER: int = 60
const LAST_TICK: int = 1800
const TIME_LIMIT_MSEC: int = 30000
## Header lines the fitted ships write; a launch brings each pilot's own.
const SHIP_LINES: Array[String] = ["weapon ", "ship "]
## Lines a hosted level must have, by how they start, with what each turns on.
const WANTED: Dictionary[String, String] = {
	"robot ": "robots", "components ": "drops", "rescue ": "miner rescue", "alarm ": "the alarm",
	"rolls ": "rolled guns", "pods ": "escape pods and the repair point",
}


## Flies the bot for the ship the server gave `client`, reading its agreed sim.
class BotSource:
	extends ShipInputSource

	var client: NetClient = null
	var level: LevelDef = null
	var _bot: BotPilot = null

	func next_input(tick: int) -> ShipInput:
		if _bot == null:
			_bot = BotPilot.new(client.sim, client.own_ship, level)
		return _bot.next_input(tick)


## What one client's agreed sim showed.
class Seen:
	extends RefCounted

	var destroyed_at: int = -1
	var destroyed_by: int = -1
	## Every heap floating on the first tick with one, as text; "" before.
	var drop: String = ""
	var drop_at: int = -1

	## Called with the client after each tick its agreed sim steps.
	func watch(client: NetClient) -> void:
		var sim: Sim = client.sim
		for event: SimEvent in sim.last_events:
			if event.kind == SimEvent.Kind.ROBOT_DESTROYED and destroyed_at < 0:
				destroyed_at = sim.tick
				destroyed_by = event.ship
		if drop_at < 0 and not sim.components.is_empty():
			drop_at = sim.tick
			for item: ComponentItem in sim.components:
				drop += " %d %s at %s" % [item.count, item.kind_id, item.position]

	func text() -> String:
		return "ship %d destroy a robot on tick %d and on tick %d%s" % [destroyed_by, destroyed_at, drop_at, drop]


static func _launched() -> ServerMain:
	var options: ServerOptions = ServerOptions.parse(
			PackedStringArray(["--host", "--seed", str(SEED), "--players", str(PLAYERS)]))
	options.port = 0  # Any free port; the options themselves refuse 0.
	var launched: ServerMain = ServerMain.new()
	launched.start(options, "build", "127.0.0.1")
	return launched


## The level a headset hosts for a launch of `SEED` outside a run.
static func _headset_header(problem: Array[String]) -> Replay:
	var tuning: ShipTuning = LocalSession.load_tuning(ServerMain.SHIP_FILE)
	var ships: Array[String] = []
	for ship: int in PLAYERS:
		ships.append(ReplayShipLines.ship_text(tuning, tuning.loadout))
	var flight: CoopFlight = CoopFlight.joining(CoopLaunch.new(SEED, SEED, ships), "127.0.0.1", [])
	return flight.level_terms().header(flight.launched, problem)


## The header's lines but for the ones the fitted ships write.
static func _level_lines(header: Replay) -> PackedStringArray:
	var kept: PackedStringArray = []
	for line: String in header.to_text().split("\n"):
		if not SHIP_LINES.any(func(start: String) -> bool: return line.begins_with(start)):
			kept.append(line)
	return kept


func test_the_server_hosts_the_level_a_headset_hosts() -> String:
	var launched: ServerMain = _launched()
	if launched.server == null:
		return "the server did not start: %s" % [launched.log_lines]
	var ours: PackedStringArray = _level_lines(launched.server._header)
	launched.server.stop()
	var problem: Array[String] = []
	var headset: Replay = _headset_header(problem)
	if headset == null:
		return "no headset header: %s" % [problem]
	for start: String in WANTED:
		var has: bool = false
		for line: String in ours:
			has = has or line.begins_with(start)
		if not has:
			return "the hosted level has no %s" % WANTED[start]
	var theirs: PackedStringArray = _level_lines(headset)
	for index: int in mini(ours.size(), theirs.size()):
		if ours[index] != theirs[index]:
			return "the server has '%s', a headset '%s'" % [ours[index].left(120), theirs[index].left(120)]
	return "" if ours.size() == theirs.size() else "%d header lines, a headset has %d" % [ours.size(), theirs.size()]


func test_a_robot_shot_on_the_server_drops_components_for_both_clients() -> String:
	var launched: ServerMain = _launched()
	if launched.server == null:
		return "the server did not start: %s" % [launched.log_lines]
	var clients: Array[NetClient] = []
	var sources: Array[BotSource] = []
	var seen: Array[Seen] = []
	for index: int in PLAYERS:
		sources.append(BotSource.new())
		clients.append(NetClient.new(launched.server._header.run(), sources[index], "build"))
		seen.append(Seen.new())
		sources[index].client = clients[index]
		sources[index].level = SeedLevel.load_level(SEED)
		clients[index].agreed_tick = seen[index].watch
	var result: String = _fly(launched, clients, seen)
	for index: int in PLAYERS:
		clients[index].stop()
		sources[index].client = null  # The two hold each other.
	launched.server.stop()
	return result


## Flies until both clients are `TICKS_AFTER` past the drop, then compares them.
func _fly(launched: ServerMain, clients: Array[NetClient], seen: Array[Seen]) -> String:
	for client: NetClient in clients:
		if client.connect_to(launched.server.port()) != OK:
			return "a client could not connect: %s" % client.error
	var deadline: int = Time.get_ticks_msec() + TIME_LIMIT_MSEC
	while not range(PLAYERS).all(func(index: int) -> bool:
			return seen[index].drop_at >= 0 and clients[index].sim.tick >= seen[index].drop_at + TICKS_AFTER):
		if Time.get_ticks_msec() > deadline or clients[0].sim.tick > LAST_TICK:
			return "no robot dropped a component by tick %d (first destroyed on tick %d)" % [
					clients[0].sim.tick, seen[0].destroyed_at]
		if launched.advance():
			return "the server ended: %s" % [launched.log_lines]
		var stepped: int = 0
		for client: NetClient in clients:
			stepped += client.poll()
		if stepped == 0:
			OS.delay_usec(200)
	for index: int in PLAYERS:
		var client: NetClient = clients[index]
		if client.error != "" or not client.desyncs.is_empty():
			return "client %d: error '%s', desyncs %s" % [index, client.error, client.desyncs]
		if client.hash_checks < seen[index].drop_at / NetHost.HASH_INTERVAL + 1:
			return "client %d matched only %d hashes, none after the drop" % [index, client.hash_checks]
	if seen[0].destroyed_by < 0 or seen[0].drop_at < seen[0].destroyed_at:
		return "components appeared before a ship destroyed a robot"
	if seen[0].text() != seen[1].text():
		return "one client saw %s, the other %s" % [seen[0].text(), seen[1].text()]
	return ""
