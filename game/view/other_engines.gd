class_name OtherEngines
extends Node3D

## The engines of the ships flown beside the local one (#2742, AUD-1, MP-10):
## in co-op each other pilot's ship hums, pushes and bursts on its afterburner
## where it is, and fades with distance, so a teammate is heard coming as well
## as seen. Each is an `EngineSound` heard from afar (`hear_from_afar`), at the
## pose `OtherShipsView` draws the ship at, with the same session copies.
##
## A ship destroyed or gone out through the exit fades out, as the pilot's own
## engine does on an end screen. The pilot still feels only its own ship: no
## haptics, shake or flash come from here (#2698).
##
## Pure view: it is handed copies of ship states and the events of the
## advance and writes nothing back (ARC-1, MP-2).

const NODE_NAME: String = "OtherEngines"

var _table: EngineSoundTable = null
var _engines: Array[EngineSound] = []
## The ship the mine is heard from while a teammate is watched (#3200), or -1.
var _aboard: int = -1


## Engines for `engine_table`, null meaning the shipped table.
func _init(engine_table: EngineSoundTable = null) -> void:
	name = NODE_NAME
	_table = engine_table


## Moves every engine `seconds` on: one per entry of `current`, at `fraction`
## (0..1) of the way from its pose in `previous` (the same order). `ships`
## gives each entry's number in the sim, so its afterburner events are its own
## (an entry past the list is ship index + 1, as in the stress scene);
## `events` are the advance's. `flying` is false on end screens and at the
## base. Engines beyond `current` fade out.
func follow(previous: Array[ShipState], current: Array[ShipState], ships: Array[int], fraction: float,
		events: Array[SimEvent], flying: bool, seconds: float) -> void:
	while _engines.size() < current.size():
		if _table == null:
			_table = EngineSoundTable.load_file()
		var engine: EngineSound = EngineSound.new(_table)
		engine.name = "Engine%d" % (_engines.size() + 1)
		engine.hear_from_afar()
		_engines.append(engine)
		add_child(engine)
	_hear_aboard(ships)
	for index: int in _engines.size():
		var engine: EngineSound = _engines[index]
		var ship: ShipState = current[index] if index < current.size() else null
		engine.ship = ships[index] if index < ships.size() else index + 1
		var gone: bool = ship == null or ship.is_destroyed() or ship.escaped
		var before: ShipState = previous[index] if index < previous.size() and previous[index] != null else ship
		var pose: Transform3D = engine.transform if gone else OtherShipsView.pose_between(before, ship, fraction)
		engine.follow(before, null if gone else ship, pose, events, flying and not gone, seconds)


## The watched ship's engine sounds as from its seat, the others from afar.
func _hear_aboard(ships: Array[int]) -> void:
	if _aboard == WatchEye.heard_ship():
		return
	_aboard = WatchEye.heard_ship()
	for index: int in _engines.size():
		if index < ships.size() and ships[index] == _aboard:
			_engines[index].hear_from_aboard()
		else:
			_engines[index].hear_from_afar()


## Silences every engine at once, for a new level.
func reset() -> void:
	for engine: EngineSound in _engines:
		engine.reset()


## The engines, ship 1 first, sounding or not.
func engines() -> Array[EngineSound]:
	return _engines.duplicate()
