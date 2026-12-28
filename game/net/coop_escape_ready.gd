class_name CoopEscapeReady
extends RefCounted

## A co-op team leaves the escape screen together (#3152, decision record 0024,
## MP-1, RUN-3): once every pilot in the game has pressed, or when `wait` runs out
## after the first press. Then every headset goes on in the same moment, a pilot
## who has not pressed too.
##
## Only the host counts (`count`). It goes on itself `LEAD_MSEC` after the team
## was told, so that the word is across before the last level's end closes its game.
## A joiner's copy holds what the host last told it (`hear`), for the screen to show.
## One of these serves one level's end. No nodes, sockets or clock: presses, pilots
## and time are handed in.

## What a pilot's press does now.
enum Stand {
	## It is one of the team's: the pilot goes on with the others.
	TOGETHER,
	## The team goes on now, pressed or not.
	GO,
	## It takes this pilot on at once: nobody else is in the game, or the team has gone on without them.
	ALONE,
}

## About a slow link's trip, so host and joiners leave at nearly the same time.
const LEAD_MSEC: int = 200

## The ships in the game whose pilots have pressed, in the order of the presses.
var ready: Array[int] = []
## The ships whose pilots are in the game.
var pilots: Array[int] = []
## Whole seconds left, rounded up; -1 while nobody has pressed.
var seconds_left: int = -1
## Where this headset's own pilot stands.
var stand: Stand = Stand.TOGETHER
## Whether this headset's own pilot has pressed, and has left the screen.
var pressed: bool = false
var went_on: bool = false
## Host: whether the wait is over.
var over: bool = false
## Host: what each joiner was last told, by ship, so that each change goes once.
var told: Dictionary[int, PackedByteArray] = {}
## Joiner: when this pilot's press went to the host; -1 before.
var pressed_msec: int = -1
var wait: CoopTeamWait = CoopTeamWait.new()

## Host: the ships in the game since the wait was over.
var _going: Array[int] = []
var _over_msec: int = 0


## `ship`'s pilot has pressed. A second press changes nothing.
func press(ship: int) -> void:
	if not ready.has(ship):
		ready.append(ship)


## Host: counts the presses of the `present` ships' pilots at `now_msec`. A pilot no
## longer in the game is neither waited for nor counted.
func count(present: Array[int], now_msec: int) -> void:
	pilots = present.duplicate()
	ready = ready.filter(pilots.has)
	_going = _going.filter(pilots.has)
	if not over and wait.over(ready, pilots, now_msec):
		over = true
		_over_msec = now_msec
		_going = pilots.duplicate()
	seconds_left = 0 if over else (ceili(wait.left_msec / 1000.0) if wait.left_msec >= 0 else -1)
	if pilots.size() < 2:
		stand = Stand.GO if over else Stand.ALONE
	else:
		stand = Stand.GO if over and now_msec - _over_msec >= LEAD_MSEC else Stand.TOGETHER


## Host: where the pilot of `ship`, a joiner, stands. One who comes back once the
## wait is over has yet to read their screen, so they go on at their own press.
func stand_of(ship: int) -> Stand:
	if not over:
		return Stand.TOGETHER
	return Stand.GO if _going.has(ship) else Stand.ALONE


## Joiner: takes what the host said (`NetEscapeMessages.decode`).
func hear(message: Dictionary) -> void:
	pilots = message["pilots"]
	ready = message["ready"]
	seconds_left = message["seconds_left"] if not ready.is_empty() else -1
	stand = message["stand"]


## The seconds the screen shows once someone has pressed: the whole wait until the
## press has been counted, which for a joiner takes the way to the host and back.
func seconds_to_show() -> int:
	return seconds_left if seconds_left >= 0 else ceili(wait.wait_msec / 1000.0)


## Whether this headset's pilot leaves the escape screen on this frame; `pressing` on
## the frame of their press.
func goes_on(pressing: bool) -> bool:
	pressed = pressed or pressing
	went_on = stand == Stand.GO or (pressed and stand == Stand.ALONE)
	return went_on
