extends "res://tests/net_soak_level.gd"

## The generated level of a lost-ship flight (#2962, COOP-3, MP-8): three ships
## flown by `net_soak_lost_pilot.gd`, and what became of the lost ship and of the
## player who dropped, for `net_soak_lost_flight.gd` to judge.
##
## Ship `LOST` has no shield and every hard wall hit costs it dearly, so it can
## be lost when the story needs it. The other two have hull enough that no robot
## decides whether the story is told, and a reactor to be destroyed first is weak.
## All of it is in the header every peer builds.

const LostPilot := preload("res://tests/net_soak_lost_pilot.gd")
const PLAYERS: int = 3
const LOST_HULL: float = 3000.0
const LOST_WALL_DAMAGE: float = 100.0
## Above the bots' cruise, so only a ram costs it.
const LOST_WALL_SPEED: float = 12.0
const STURDY_HULL: float = 10000.0
## A few shots, where a level's has 400: the wait for it shows nothing.
const REACTOR_HULL: float = 40.0
## A ship this far from where it came back, or out through the exit, flies on.
const FLEW_ON_M: float = 5.0

## Whether the story starts only once the reactor is destroyed.
var after_reactor: bool = false
## Agreed ticks of the story's start, the loss, the tow and the repair, or -1.
var begun_at: int = -1
var lost_at: int = -1
var towed_at: int = -1
var restored_at: int = -1
## Set by the flight: when the player dropped, the tick of the state that
## brought them back, where their ship was then, and what the state held.
var left_at: int = -1
var returned_at: int = -1
var returned_position: Vector3 = Vector3.ZERO
var in_play_at_return: bool = false
var towed_at_return: bool = false
var lost_flew_on: bool = false
var leaver_flew_on: bool = false

var _was_in_play: bool = false


func _init(p_level_seed: int, p_after_reactor: bool) -> void:
	super(p_level_seed, PLAYERS)
	after_reactor = p_after_reactor
	if header == null:
		return
	if after_reactor:
		header.reactor.max_hull = REACTOR_HULL
	for ship: int in PLAYERS:
		var tuning: ShipTuning = LocalSession.load_tuning(SHIP)
		tuning.max_hull = STURDY_HULL
		if ship == LostPilot.LOST:
			tuning.max_hull = LOST_HULL
			tuning.max_shield = 0.0
			tuning.wall_damage_per_speed = LOST_WALL_DAMAGE
			tuning.wall_damage_min_speed = LOST_WALL_SPEED
		header.ship_tunings[ship] = tuning


func pilot(sim: Sim, ship: int) -> BotPilot:
	return LostPilot.new(sim, ship, _level, after_reactor)


func watch(client: NetClient) -> void:
	super(client)
	var sim: Sim = client.sim
	_was_in_play = _was_in_play or LostPilot.in_play(sim)
	if begun_at < 0 and _was_in_play and (not after_reactor or sim.reactor.destroyed):
		begun_at = sim.tick
	for event: SimEvent in sim.last_events:
		if event.kind == SimEvent.Kind.POD_EJECTED and event.ship == LostPilot.LOST:
			lost_at = sim.tick
		elif event.kind == SimEvent.Kind.POD_TOWED and towed_at < 0:
			towed_at = sim.tick
		elif event.kind == SimEvent.Kind.SHIP_RESTORED and event.ship == LostPilot.LOST:
			restored_at = sim.tick
	if restored_at >= 0:
		lost_flew_on = lost_flew_on or _flew(sim.ships[LostPilot.LOST], sim.pods.repair_point)
	if returned_at >= 0 and sim.tick > returned_at:
		leaver_flew_on = leaver_flew_on or _flew(sim.ships[LostPilot.LEAVER], returned_position)


## The host has just sent `sim`'s state to the player who came back.
func returned(sim: Sim) -> void:
	returned_at = sim.tick
	returned_position = sim.ships[LostPilot.LEAVER].position
	in_play_at_return = LostPilot.in_play(sim)
	towed_at_return = sim.pods.pods.any(func(pod: EscapePod) -> bool: return pod.towed_by >= 0)


func told() -> bool:
	return lost_flew_on and leaver_flew_on


## "" when the flight showed what it is for, or the first thing it did not.
func missing() -> String:
	var minimum: int = LostPilot.AWAY_TICKS
	var wanted: Dictionary[String, bool] = {
		"the story never started": begun_at >= 0,
		"no ship was lost": lost_at >= 0,
		"no pod was towed": towed_at >= 0,
		"no pod reached the repair point": restored_at >= 0,
		"the repaired ship did not fly on": lost_flew_on,
		"nobody came back": returned_at >= 0,
		"the player was away for %d ticks, not %d" % [returned_at - left_at, minimum]:
			returned_at - left_at >= minimum,
		"robots, parts, components and the alarm were not all in play at the return": in_play_at_return,
		"the ship of the player who came back did not fly on": leaver_flew_on,
	}
	if after_reactor:
		wanted["the reactor was not destroyed before the story"] = meltdown_at >= 0 \
				and meltdown_at <= mini(lost_at, left_at)
	else:
		wanted["the reactor was destroyed during the story"] = meltdown_at < 0 \
				or meltdown_at > maxi(restored_at, returned_at)
	for text: String in wanted:
		if not wanted[text]:
			return text
	return ""


func summary() -> String:
	return "level seed %d, reactor %s: lost at tick %d, towed %d, repaired %d; player away %d to %d%s" % [
			level_seed, "destroyed at %d" % meltdown_at if after_reactor else "alive", lost_at, towed_at,
			restored_at, left_at, returned_at, ", back with a pod in tow" if towed_at_return else ""]


func _flew(ship: ShipState, from: Vector3) -> bool:
	return ship.escaped or (not ship.is_destroyed() and ship.position.distance_to(from) >= FLEW_ON_M)
