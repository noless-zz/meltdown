class_name CoopLaunch
extends RefCounted

## What the host sends every client when a co-op run starts (#2296): the run
## seed, the level's seed, how many levels the run has (#2996) and every
## player's fitted ship, in ship order. Each peer builds the same starting header from it with `header`.

var run_seed: int = 0
var level_seed: int = 0
## `ReplayShipLines.ship_text` per ship, player order = ship index.
var ships: Array[String] = []
## The port the host's game listens on (#2297 part 4): each joiner's
## `NetClient` connects there, at the address it reached the lobby on.
var game_port: int = 0
## The levels of the team's run, the host's count (RUN-1); 0 for a level outside a run.
var levels: int = 0


func _init(p_run_seed: int = 0, p_level_seed: int = 0, p_ships: Array[String] = [], p_levels: int = 0) -> void:
	run_seed = p_run_seed
	level_seed = p_level_seed
	ships = p_ships.duplicate()
	levels = p_levels


## The run's header: `source`, the one-ship header of the level built from
## `level_seed`, widened to every ship, each flying its own fitted ship. Null
## with the reason appended to `problem` when a ship is refused.
func header(source: Replay, problem: Array[String] = []) -> Replay:
	var copy: Replay = CoopStart.header(source, ships.size())
	if copy == null:
		problem.append("the level could not be widened to %d ships" % ships.size())
		return null
	copy.run_seed = run_seed
	# Every ship brings its own weapons, so none come from the shared loadout:
	# an unarmed fitting then starts unarmed on every peer and in the replay.
	copy.loadout = null
	var modules: Array[String] = SpawnLoader.module_ids(ShipLoadout.MODULE_DIRS)
	for index: int in ships.size():
		var reason: String = ReplayShipLines.read_ship(copy, index, ships[index], modules)
		if reason != "":
			problem.append("ship %d was refused: %s" % [index, reason])
			return null
		copy.parts = SpawnLoader.with_loadout_weapons(copy.parts, copy.ship_loadouts.get(index, null))
	return copy
