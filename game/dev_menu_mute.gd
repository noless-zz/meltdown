class_name DevMenuMute
extends DevMenuEntry

## The menu's "Mute Pilot N" rows (#3111, MP-9, MP-1): one for each other pilot in
## the co-op game flown now, in its levels, on their end screens and while the team
## chooses a shaft. The lobby's row is gone once the run is launched, so without
## these a voice that hums or echoes stays for the whole run.
##
## The choice is kept in `CoopFlight.muted_ships`, where the lobby's mutes are: it
## is handed on to every later level and to a rejoin. It works at once and for this
## pilot only (`VoiceWiring.mute`); nothing is sent and no simulation state is
## written (MP-2).

## Set by `DevMenuWiring.attach` and the scene's start; null in tests without them.
var level_start: LevelStart = null
var voice: VoiceWiring = null


func _init() -> void:
	super(DevMenuSpecTeam.KINDS.duplicate(), [DevMenuModel.MUTE_PREFIX])


func show_on(model: DevMenuModel) -> void:
	model.set_mutes(pilots(_flight()))


## A pilot can leave, or come back, while the menu is open.
func follow(model: DevMenuModel) -> void:
	show_on(model)


## Mutes the pilot of the ship `result` names, or lets them be heard again.
func choose(result: String) -> void:
	var flight: CoopFlight = _flight()
	var ship: int = int(result.trim_prefix(DevMenuModel.MUTE_PREFIX))
	var now: Dictionary[int, bool] = pilots(flight)
	if not now.has(ship):
		return
	var muted: bool = not now[ship]
	_keep(flight, ship, muted)
	if flight.chosen_next != null:  # Made with a copy of the list, just before it flies.
		_keep(flight.chosen_next, ship, muted)
	if voice != null:
		voice.mute(ship, muted)
	print("%s %s pilot %d" % [DevMenuRestart.LOG_PREFIX, "mutes" if muted else "unmutes", ship + 1])


## Ship -> whether this pilot muted it, for every other pilot in `flight`'s game now:
## not one who dropped out, and none before the game started or once it is over.
static func pilots(flight: CoopFlight) -> Dictionary[int, bool]:
	var found: Dictionary[int, bool] = {}
	if flight == null or flight.coop == null or flight.end_reason != "":
		return found
	var ships: Array[int] = flight.coop.others.ships
	var dropped: Array[bool] = flight.coop.others.dropped()
	for index: int in mini(ships.size(), dropped.size()):
		if not dropped[index]:
			found[ships[index]] = flight.muted_ships.has(ships[index])
	return found


static func _keep(flight: CoopFlight, ship: int, muted: bool) -> void:
	flight.muted_ships.erase(ship)
	if muted:
		flight.muted_ships.append(ship)


func _flight() -> CoopFlight:
	return level_start.coop_flown if level_start != null else null
