class_name HubStickRepeat
extends RefCounted

## One stepper for the stick on every home base station (#1654, playtest of
## 30 Nov, CRW-2, PLT-5, ARC-4): the owner found the Workbench "a bit fast and
## hard to control". A push steps once at once; held, it steps again after
## `repeat_delay_s` and then every `repeat_interval_s`. With the analog stick
## given (`held["stick"]`), a direction stays held until it falls under
## `stick_release`, below `stick_press`, so a stick resting near the press
## point does not step again. The four values are the station template's
## (`xr/hub_station_template.json`), so the owner can tune them.
##
## Without `"stick"` the directions are the dev menu's named actions, already
## pressed at its own step (`DevMenuWiring.STICK_STEP`), so a held action
## counts as full and a released one as none. A is counted once, on its press,
## and never repeats; so is `LEAVE`, B or the other trigger (#2528). Input side only: it reads no comfort setting and writes
## no simulation state (ARC-3, MP-2).

const STEPS: Array[String] = [DevMenuModel.UP, DevMenuModel.DOWN, DevMenuModel.LEFT, DevMenuModel.RIGHT]
const STICK_KEY: String = "stick"
## The named action that leaves the station in use at once (#2528, `AimHand.leave_held`).
const LEAVE: String = "station_leave"
## A frame clock adds up in floats: a step due at 0.45 s may come out at 0.4499999.
const EPSILON_S: float = 0.000001

var repeat_delay_s: float = 0.45
var repeat_interval_s: float = 0.2
var stick_press: float = 0.6
var stick_release: float = 0.45
## True when the last `read` gave a step from holding, not from a push.
var repeated: bool = false

var _held_step: String = ""
var _repeats: bool = false
var _held_s: float = 0.0
var _next_s: float = 0.0
var _confirm_down: bool = false
var _leave_down: bool = false
var _blocked: bool = false
var _pending_s: float = 0.0


func _init(template: Dictionary = HubStationTemplate.fallback()) -> void:
	repeat_delay_s = float(template["repeat_delay_s"])
	repeat_interval_s = float(template["repeat_interval_s"])
	stick_press = float(template["stick_press"])
	stick_release = float(template["stick_release"])


## Time passing; the next `read` counts it as how long a held direction has been held.
func advance(seconds: float) -> void:
	_pending_s += maxf(seconds, 0.0)


## Anything held now counts only once let go and pressed again, so the press
## that opened the base cannot act in it.
func hold_all() -> void:
	_blocked = true
	_confirm_down = true
	_leave_down = true
	_held_step = ""


## The named action this frame of `held` acts on, or "". `repeatable` names the
## directions that may repeat when held, as at the moment of the push: a hold
## that began as something else (stick left leaving a station) never repeats.
## A fresh push wins over A, A over leaving, and leaving over a repeat.
func read(held: Dictionary, repeatable: Array = STEPS) -> String:
	var seconds: float = _pending_s
	_pending_s = 0.0
	repeated = false
	var confirm: bool = bool(held.get(DevMenuModel.CONFIRM, false))
	var confirmed: bool = confirm and not _confirm_down
	_confirm_down = confirm
	var leave: bool = bool(held.get(LEAVE, false))
	var left: bool = leave and not _leave_down
	_leave_down = leave
	if _blocked:
		_blocked = _strongest(held, stick_release) != ""
		return ""
	if _held_step != "" and _amount(held, _held_step) < stick_release:
		_held_step = ""
	if _held_step == "":
		var pushed: String = _strongest(held, stick_press)
		if pushed != "":
			_held_step = pushed
			_repeats = repeatable.has(pushed)
			_held_s = 0.0
			_next_s = repeat_delay_s
			return pushed
		return DevMenuModel.CONFIRM if confirmed else (LEAVE if left else "")
	if confirmed:
		return DevMenuModel.CONFIRM
	if left:
		return LEAVE
	_held_s += seconds
	if not _repeats or _held_s + EPSILON_S < _next_s:
		return ""
	while _next_s <= _held_s + EPSILON_S:  # A long frame steps once, not in a burst.
		_next_s += repeat_interval_s
	repeated = true
	return _held_step


## How far `held` pushes direction `step`, 0..1.
static func _amount(held: Dictionary, step: String) -> float:
	if held.has(STICK_KEY):
		var stick: Vector2 = held[STICK_KEY]
		match step:
			DevMenuModel.UP:
				return stick.y
			DevMenuModel.DOWN:
				return -stick.y
			DevMenuModel.LEFT:
				return -stick.x
			_:
				return stick.x
	return 1.0 if bool(held.get(step, false)) else 0.0


## The direction pushed furthest, at least `least`, first in `STEPS` on a tie; or "".
static func _strongest(held: Dictionary, least: float) -> String:
	var best: String = ""
	var most: float = least
	for step: String in STEPS:
		var amount: float = _amount(held, step)
		if amount >= most and (best == "" or amount > most):
			best = step
			most = amount
	return best
