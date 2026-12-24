class_name BotHunt
extends RefCounted

## Times the bot pilot's hunt for robots before the reactor, so a duel neither
## side wins cannot last for ever (#2958, GEN-3).
##
## On level seed 23 the ship hung at a corner: out of sight it waited for its
## shield, with the shield full it edged into a robot's line, took a hit, weaved
## back out and waited again. Every exchange restarts the wait limit
## (`BotFallback.MAX_WAIT_TICKS`), and the ship crept along the corner just far
## enough to restart `BotStall`'s circle, so neither limit ever ran out. What
## such a duel lacks is damage, so that is what is timed here:
##
## - after `PRESS_TICKS` without a robot losing hull the bot presses on, as when
##   stalled: no weaving and no waiting until a robot is hit again;
## - after `GIVE_UP_TICKS` it leaves the robots and goes for the reactor, for good.
##
## Giving up is the last resort, not the first: a bot that left after 20 s died
## among the robots it had left alive on four times as many of the sweep's levels.
##
## Counted on the sim's own tick and the robots' hulls, so the same flight does
## the same on the same tick (ARC-1, ARC-2). Only reads the sim (MP-2).

## As long as the bot may stay in one place before it counts as stalled (20 s).
const PRESS_TICKS: int = BotStall.TICKS
## Long enough to press on, cross the mine and win the fight there (60 s).
const GIVE_UP_TICKS: int = 3600

var _sim: Sim = null
var _last_hull: float = INF
var _progress_tick: int = 0
var _given_up: bool = false


func _init(sim: Sim) -> void:
	_sim = sim
	_progress_tick = sim.tick if sim != null else 0


## Whether the hunt has gone on without a hit for long enough to press on.
func pressing() -> bool:
	return _ticks_without_a_hit() >= PRESS_TICKS


## Whether the bot has given up the hunt. It is not taken up again: the same
## corner would only hold the ship a second time.
func given_up() -> bool:
	_given_up = _given_up or _ticks_without_a_hit() >= GIVE_UP_TICKS
	return _given_up


## Ticks since the live robots' hulls last went down together. Any ship's hit
## counts: in co-op a teammate winning the fight is progress too.
func _ticks_without_a_hit() -> int:
	var hull: float = 0.0
	for robot: RobotState in _sim.robots:
		if robot.is_alive():
			hull += robot.hull
	if hull < _last_hull:
		_progress_tick = _sim.tick
	_last_hull = hull
	return _sim.tick - _progress_tick
