extends RefCounted

## The generated level a soak flies (#2935, MP-2, MP-6): the level of one seed,
## as a co-op launch outside a run builds it for that many players
## (`CoopLevelTerms`, #3105, COOP-1), bots that find their way through that same
## level, and a count of what happened there. `net_soak.gd` flies open space without one.
##
## Every peer builds its own sim with `new_sim`, from the one header, as host
## and joiners do from the launch.

const SHIP: String = "res://data/ships/default_ship.json"
## The kinds counted, each with the word the summary uses.
const COUNTED: Dictionary[SimEvent.Kind, String] = {
	SimEvent.Kind.ROBOT_HIT: "robot hits",
	SimEvent.Kind.ROBOT_DESTROYED: "robots destroyed",
	SimEvent.Kind.SHIP_HIT: "ship hits",
	SimEvent.Kind.SALVAGE_DROPPED: "drops",
	SimEvent.Kind.COMPONENT_COLLECTED: "components taken",
	SimEvent.Kind.MINER_RESCUED: "miners rescued",
	SimEvent.Kind.ALARM_RAISED: "alarm steps",
	SimEvent.Kind.SHIP_DESTROYED: "ships destroyed",
	SimEvent.Kind.SHIP_ESCAPED: "ships escaped",
}

var level_seed: int = 0
## Why the level could not be built; empty when it was.
var error: String = ""
## The co-op header every peer builds its sim from.
var header: Replay = null
## Events by kind, from the agreed sim of the client `watch` is given.
var counts: Dictionary[SimEvent.Kind, int] = {}
## The tick the reactor died on, or -1.
var meltdown_at: int = -1
## The last agreed tick seen and the level's outcome on it.
var last_tick: int = 0
var outcome: ExitRule.Outcome = ExitRule.Outcome.RUNNING

var _level: LevelDef = null


func _init(p_level_seed: int, players: int) -> void:
	level_seed = p_level_seed
	var flight: CoopFlight = CoopFlight.new()
	flight.run_seed = level_seed
	flight.level_seed = level_seed
	var tuning: ShipTuning = LocalSession.load_tuning(SHIP)
	for ship: int in players:
		flight.ships.append(ReplayShipLines.ship_text(tuning, tuning.loadout))
	var problem: Array[String] = []
	var terms: CoopLevelTerms = flight.level_terms()
	header = terms.header(CoopLaunch.new(level_seed, level_seed, flight.ships), problem)
	if header == null:
		error = "level seed %d: %s" % [level_seed, problem[0] if not problem.is_empty() else "no level"]
		return
	_level = LevelSwitch.load_level(terms.source)


## The level's sim before its first tick, the same for every peer and shared with none.
func new_sim() -> Sim:
	return header.run()


## The bot for `ship`, reading `sim`. Every ship but the first goes for one
## trapped miner before the reactor, while there are miners enough.
func pilot(sim: Sim, ship: int) -> BotPilot:
	var bot: BotPilot = BotPilot.new(sim, ship, _level)
	if ship > 0 and ship <= _level.miners.size():
		bot.set_rescue_goal(_level.miners[ship - 1])
	return bot


## Counts what happened on the tick `client`'s agreed sim has just stepped
## (`NetClient.agreed_tick`).
func watch(client: NetClient) -> void:
	var sim: Sim = client.sim
	last_tick = sim.tick
	outcome = sim.outcome()
	for event: SimEvent in sim.last_events:
		if COUNTED.has(event.kind):
			counts[event.kind] = counts.get(event.kind, 0) + 1
		elif event.kind == SimEvent.Kind.REACTOR_DESTROYED:
			meltdown_at = sim.tick


func ended() -> bool:
	return outcome != ExitRule.Outcome.RUNNING


## "" when the flight had a drop, a hit on a robot and a meltdown that ran, or
## the first that is missing: a flight without them shows nothing (#2935).
func missing() -> String:
	if counts.get(SimEvent.Kind.SALVAGE_DROPPED, 0) == 0:
		return "nothing was dropped"
	if counts.get(SimEvent.Kind.ROBOT_HIT, 0) == 0:
		return "no robot was hit"
	if meltdown_at < 0 or last_tick <= meltdown_at:
		return "the meltdown never started"
	return ""


## One line on what happened in the level.
func summary() -> String:
	var parts: PackedStringArray = []
	for kind: SimEvent.Kind in COUNTED:
		parts.append("%d %s" % [counts.get(kind, 0), COUNTED[kind]])
	parts.append("no meltdown" if meltdown_at < 0 else "meltdown at tick %d" % meltdown_at)
	return "level seed %d, %d ticks: %s, %s" % [level_seed, last_tick,
			", ".join(parts), str(ExitRule.Outcome.keys()[outcome]).to_lower()]
