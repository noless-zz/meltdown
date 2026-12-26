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
## The host does not say how long an input waited. What is known is the least a
## round trip took: the answer to the hello, and the quickest answer to an input.
## A connection that has become slower looks like a lead too long. Slowing down
## then only slows the game, and the lead comes back; that is seen, and the lead
## is left alone for a while (`_needed`).
##
## Counts in the 60 Hz ticks of `HostedCoop.tick` and reads no clock (ARC-1).

## The slowest the pilot is flown, and how much slower each tick may be than the
## one before, so the ship eases into it (CMF-8).
const SLOWEST: float = 0.6
const EASE: float = 0.04
## Slower by this for each tick still to take, down to the last at `LAST`.
const PER_TICK: float = 0.05
const LAST: float = 0.1
## Ticks over a round trip the lead is brought down to, and from which it is.
const TARGET_OVER: int = 1
const START_OVER: int = 2
## A lead this far over is plain after `FEW` answers. Less may be jitter, and
## takes `MANY`.
const PLAIN_OVER: int = 8
const FEW: int = 10
const MANY: int = 45
## Ticks flown before the game starts, over a round trip.
const WAIT_OVER: int = 2
## How long a lead that came back is left alone, at first and at most; doubled
## each time.
const LEAVE_TICKS: int = 600
const LEAVE_MOST: int = 9600
## In a cut the host flies ticks without this player, and its answers to those say
## nothing of a round trip. So a quicker one counts once this many ticks have
## passed without a cut, and after a cut none does for as long.
const SURE_TICKS: int = 60
## Fractions of a tick added up land a hair short of a whole one.
const EPSILON: float = 1.0e-6

## The least ticks a round trip took so far; -1 before the host's welcome.
var round_trip: int = -1
## Local ticks to fly per 60 Hz tick from now to the next.
var pace: float = 1.0
## How far the next local tick is due: 0 just after one was, 1 when the next is.
var flight: float = 0.0
## Times a lead was brought down, and times it came back because it was needed.
var lowered: int = 0
var came_back: int = 0

var _now: int = 0
var _hello_ticks: int = 0
## When each own input not yet agreed was flown, by its tick.
var _flown_at: Dictionary[int, int] = {}
var _agreed: int = 0
## The lead at the latest ticks in which the agreed game moved, newest last.
var _leads: Array[int] = []
var _cut_until: int = 0
## A quicker round trip than `round_trip`, and when it was first seen; 0 for none.
var _quicker: int = 0
var _quicker_at: int = 0
## The lead being brought down: its size, the ticks to take, and the time and
## local tick it began at. `_take` is 0 when none is.
var _take: int = 0
var _from_lead: int = 0
var _from_now: int = 0
var _from_local: int = 0
var _taken: int = 0
## When to look whether the lead stayed down; -1 when there is nothing to see.
var _look_at: int = -1
var _needed: int = 0
var _needed_until: int = 0
var _leave: int = LEAVE_TICKS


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
	_read(client)
	_settle(client.prediction.local_tick)
	_ease(_wanted_pace(client.prediction.local_tick))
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


func _read(client: NetClient) -> void:
	var agreed: int = client.sim.tick
	if agreed == _agreed:
		return
	var newest: int = agreed - 1
	if not _flown_at.has(newest) and not _flown_at.is_empty():
		_cut_until = _now + SURE_TICKS
		_forget()
	elif _flown_at.has(newest) and _now >= _cut_until:
		_time_trip(maxi(_now - _flown_at[newest], 1))
	for tick: int in _flown_at.keys():
		if tick < agreed:
			_flown_at.erase(tick)
	_agreed = agreed
	_leads.append(client.prediction.local_tick - agreed)
	if _leads.size() > MANY:
		_leads.pop_front()


func _time_trip(ticks: int) -> void:
	if ticks < round_trip and (_quicker == 0 or ticks < _quicker):
		_quicker_at = _now if _quicker == 0 else _quicker_at
		_quicker = ticks
	if _quicker > 0 and _now - _quicker_at >= SURE_TICKS:
		round_trip = _quicker
		_quicker = 0


## Nothing known of the lead holds any more.
func _forget() -> void:
	_quicker = 0
	_leads.clear()
	_take = 0
	_look_at = -1


## Once the ticks are taken, waits until the host's answers show it, and then
## looks whether the lead stayed down.
func _settle(local: int) -> void:
	if _take > 0:
		# Ticks the agreed game was too late for are not taken by the pace alone,
		# but shorten the lead as well.
		_taken = (_now - _from_now) - (local - _from_local)
		if _taken >= _take:
			_take = 0
			_look_at = _now + _from_lead
			_leads.clear()
		return
	if _look_at < 0:
		return
	if _now < _look_at:
		_leads.clear()
		return
	if _leads.size() < FEW:
		return
	_look_at = -1
	var lead: int = _least(FEW)
	# More than before means the agreed game stood still again: that is a new lead.
	if lead > _from_lead + START_OVER or lead * 2 <= _from_lead * 2 - _taken:
		return
	came_back += 1
	_needed = lead
	_needed_until = _now + _leave
	_leave = mini(_leave * 2, LEAVE_MOST)


func _wanted_pace(local: int) -> float:
	if _take == 0 and _look_at < 0:
		var least: int = round_trip
		if _now < _needed_until:
			least = maxi(least, _needed)
		if _least(FEW) > least + PLAIN_OVER:
			_lower(_least(FEW), least, local)
		elif _least(MANY) > least + START_OVER:
			_lower(_least(MANY), least, local)
	if _take == 0:
		return 1.0
	return clampf(1.0 - (_take - _taken) * PER_TICK, SLOWEST, 1.0 - LAST)


func _lower(lead: int, least: int, local: int) -> void:
	lowered += 1
	_take = lead - least - TARGET_OVER
	_taken = 0
	_from_lead = lead
	_from_now = _now
	_from_local = local


## The smallest of the last `count` leads, or 0 while there are fewer.
func _least(count: int) -> int:
	return _leads.slice(-count).min() if _leads.size() >= count else 0


func _ease(wanted: float) -> void:
	pace = maxf(wanted, pace - EASE)
