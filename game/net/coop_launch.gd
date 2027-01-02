class_name CoopLaunch
extends RefCounted

## What the host sends every client when a co-op run starts (#2296): the run
## seed, the level's seed, how many levels the run has (#2996), whether
## friendly fire is on (#2744), the level the team starts on (#3207) and every player's fitted
## ship, in ship order. Each peer builds the same starting header from it with `header`.

var run_seed: int = 0
var level_seed: int = 0
## `ReplayShipLines.ship_text` per ship, player order = ship index.
var ships: Array[String] = []
## The port the host's game listens on (#2297 part 4): each joiner's
## `NetClient` connects there, at the address it reached the lobby on.
var game_port: int = 0
## Which connection of a room-code seat this launch's game is (`RelayHostBridge.phases`): 1,
## the one after the lobby's, and one more for each launch before it that led to no game (#3331).
var seat_phase: int = 1
## The levels of the team's run, the host's count (RUN-1); 0 for a level outside a run.
var levels: int = 0
## Whether players' shots hit each other, on every level of the run (#2744).
var friendly_fire: bool = false
## The index of the run's level the team was launched on, 0 for the first, and past
## it the shafts chosen into that level and every one before, index 0 first (#3207).
var start_index: int = 0
var start_shafts: Array[String] = []


func _init(p_run_seed: int = 0, p_level_seed: int = 0, p_ships: Array[String] = [], p_levels: int = 0,
		p_friendly_fire: bool = false) -> void:
	run_seed = p_run_seed
	level_seed = p_level_seed
	ships = p_ships.duplicate()
	levels = p_levels
	friendly_fire = p_friendly_fire


## This launch for the run's level `p_level_seed`, its game at `p_game_port`:
## whatever else the host chose holds for the whole run.
func for_level(p_level_seed: int, p_game_port: int) -> CoopLaunch:
	var next: CoopLaunch = CoopLaunch.new(run_seed, p_level_seed, ships, levels, friendly_fire)
	next.game_port = p_game_port
	next.start_index = start_index
	next.start_shafts = start_shafts.duplicate()
	return next


## The run's header: `source`, the one-ship header of the level built from
## `level_seed`, widened to every ship, each flying its own fitted ship, with the most
## seconds of meltdown any of their crews gives (#3251). Null
## with the reason appended to `problem` when a ship or the friendly fire file is refused.
func header(source: Replay, problem: Array[String] = []) -> Replay:
	var copy: Replay = CoopStart.header(source, ships.size())
	if copy == null:
		problem.append("the level could not be widened to %d ships" % ships.size())
		return null
	copy.run_seed = run_seed
	# Every ship brings its own weapons, so none come from the shared loadout:
	# an unarmed fitting then starts unarmed on every peer and in the replay.
	copy.loadout = null
	var rule_problem: String = FriendlyFireFile.add_to(copy) if friendly_fire else ""
	if rule_problem != "":
		problem.append("friendly fire could not be turned on: %s" % rule_problem)
		return null
	var modules: Array[String] = SpawnLoader.module_ids(ShipLoadout.MODULE_DIRS)
	var slots_cap: int = SpawnLoader.hold_slots_cap()
	var seconds_cap: int = SpawnLoader.meltdown_seconds_cap()
	for index: int in ships.size():
		var reason: String = ReplayShipLines.read_ship(copy, index, ships[index], modules, slots_cap, seconds_cap)
		if reason != "":
			problem.append("ship %d was refused: %s" % [index, reason])
			return null
		copy.parts = SpawnLoader.with_loadout_weapons(copy.parts, copy.ship_loadouts.get(index, null))
	return copy
