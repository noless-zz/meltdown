class_name LeadKeeper
extends RefCounted

## Keeps a co-op headset no further ahead of the agreed game than its connection
## needs (#3095, MP-6, PRF-9). Every tick ahead is a tick by which the other ships
## are guessed, and one more to fly again before a wrong guess is put right.
##
## The lead grows whenever the agreed game stands still while the pilot flies on:
## the host froze, or another player was slow. A late packet's ticks come in one
## go and take the lead back down; after a freeze nothing does. The inputs sent
## then wait at the host, so the pilot can be flown a little slower, at `pace`,
## until that wait is used up, and the agreed game never notices.
##
## With every tick the host says how long this pilot's newest input waited
## (`NetLockstep.take_waits`, #3162). Only that is ever taken: on a connection that
## has become slower the lead is longer too, but nothing waits, and it stays.
##
## An answer is about an input flown a round trip ago. What an input flown now will
## wait differs by the ticks flown more or fewer than one per 60 Hz tick since
## then. So each answer is kept as a slack, the wait of an input flown in step
## with the 60 Hz ticks, which stays true while the lead comes down.
##
## Counts in the 60 Hz ticks of `HostedCoop.tick` and reads no clock (ARC-1).

## The slowest the pilot is flown, and how much slower each tick may be than the
## one before, so the ship eases into it (CMF-8).
const SLOWEST: float = 0.6
const EASE: float = 0.04
## Slower by this for each tick still to take, down to the last at `LAST`.
const PER_TICK: float = 0.05
const LAST: float = 0.1
## Ticks an input is left waiting, and the wait from which it is brought down.
const KEPT: int = 1
const TOO_LONG: int = 3
## A wait this long is plain after `FEW` answers. Less may be jitter, and takes `MANY`.
const PLAIN: int = 9
const FEW: int = 10
const MANY: int = 45
## Ticks flown before the game starts, over a round trip.
const WAIT_OVER: int = 2
## Fractions of a tick added up land a hair short of a whole one.
const EPSILON: float = 1.0e-6

## Ticks from the hello to the host's welcome; -1 before it.
var round_trip: int = -1
## Local ticks to fly per 60 Hz tick from now to the next.
var pace: float = 1.0
## How far the next local tick is due: 0 just after one was, 1 when the next is.
var flight: float = 0.0
## Times a lead was brought down.
var lowered: int = 0

var _now: int = 0
var _hello_ticks: int = 0
## When each own input the host has not answered was flown, by its tick.
var _flown_at: Dictionary[int, int] = {}
## The slack in the latest answers, newest last.
var _slacks: Array[int] = []
## A lead is being brought down, and the least slack known since it began.
var _lowering: bool = false
var _slack: int = 0


## One 60 Hz tick has passed and the network was handled. True when a local tick is due.
func pass_tick(client: NetClient) -> bool:
	_now += 1
	flight += pace
	var due: bool = flight >= 1.0 - EPSILON
	if due:
		flight = maxf(flight - 1.0, 0.0)
	if round_trip < 0:
		if client.own_ship < 0:
			_hello_ticks += 1 if client.greeted else 0
			return due
		round_trip = maxi(_hello_ticks, 1)
	for answer: Vector2i in client.lockstep.take_waits():
		_read(answer.x + answer.y, answer.y)
	pace = maxf(_wanted_pace(client.prediction.local_tick - _now), pace - EASE)
	return due


## Whether a tick is due `part` of the way to the next 60 Hz tick; it then counts as flown.
func due_early(part: float) -> bool:
	if pace >= 1.0 or flight + part * pace < 1.0:
		return false
	flight -= 1.0
	return true


## Before the agreed game's first tick every tick flown is lead that stays, so
## the ship stands still after a few.
func holds(client: NetClient) -> bool:
	return round_trip >= 0 and client.sim.tick == 0 \
			and client.prediction.local_tick >= round_trip + WAIT_OVER


## The input for `tick` was sampled and sent.
func flew(tick: int) -> void:
	_flown_at[tick] = _now


## The input for `newest`, the host's latest from this pilot, waited `wait` ticks.
## Tells nothing new when an answer before was about the same input: it came earlier
## than this wait began, as when the pilot had to stand still.
func _read(newest: int, wait: int) -> void:
	if not _flown_at.has(newest):
		return
	var slack: int = wait - (newest - _flown_at[newest])
	for tick: int in _flown_at.keys():
		if tick <= newest:
			_flown_at.erase(tick)
	_slack = mini(_slack, slack)
	_slacks.append(slack)
	if _slacks.size() > MANY:
		_slacks.pop_front()


## `ahead` is how many ticks more than 60 Hz ticks were flown.
func _wanted_pace(ahead: int) -> float:
	if not _lowering:
		for answers: int in [FEW, MANY]:
			if not _lowering and _slacks.size() >= answers:
				_slack = _slacks.slice(-answers).min()
				_lowering = _slack + ahead >= (PLAIN if answers == FEW else TOO_LONG)
		lowered += 1 if _lowering else 0
	var spare: int = _slack + ahead - KEPT
	_lowering = _lowering and spare > 0
	return clampf(1.0 - spare * PER_TICK, SLOWEST, 1.0 - LAST) if _lowering else 1.0
