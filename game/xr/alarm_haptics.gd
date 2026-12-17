class_name AlarmHaptics
extends RefCounted

## The meltdown alarm in the hands (#1611, PLT-6, RUN-2): while it sounds, one
## pulse on both hands at once and then every `HapticsSpec.alarm_period_s`,
## counted in simulation ticks so a paused session holds the beat still
## (CMF-8). It stops the tick the alarm stops. A beat that falls while `held`
## (a menu or panel is open) is skipped, not saved for later.
##
## It is handed whether the alarm sounds and the tick; it never reads or
## writes `ShipState`, `ReactorState` or `Sim` (ARC-3, MP-2).
##
## Every pulse handed to a hand's OpenXR output action is kept in `sent` and
## logged (#2541), so a test or the `m6/alarm_beat` step can tell a pulse that
## left for the controller from one that was only asked for: on 13 Dec the
## owner felt no beat, and the step must show where a missing one stopped.

## The OpenXR output action bound to both hands, as `BoostHaptics` uses.
const HAPTIC_ACTION: String = "haptic"

## The pulse and the period; null when the file was rejected, so nothing is sent.
var spec: HapticsSpec = null
## The rig's hands, set by the scene; null in tests and flat runs.
var left_controller: XRController3D = null
var right_controller: XRController3D = null
## Called with (hand: String, pulse: Dictionary) for every pulse asked for,
## sent or not, so tests can record the requests without a controller.
var request_hook: Callable = Callable()
## Hands one pulse to a controller's output action, called as (controller,
## action, frequency_hz, amplitude, duration_s). It defaults to
## `send_to_controller`; a test swaps in a fake to see what actually left
## (#2541): a pulse counts as reached in `sent` only once this was called.
var sender: Callable = send_to_controller
## The pulses handed to a hand's output action, newest last: [tick, hand,
## reached], `reached` false when no XR session was running to pass it to the
## controller (the simulator, a flat run). At most `SENT_KEPT` are kept.
var sent: Array[Array] = []
## Every pulse ever handed to an output action, `sent` dropped or not.
var sent_count: int = 0
## Whether each beat prints its log line; tests that run thousands of beats turn it off.
var log_beats: bool = true

## Enough beats for a few minutes of meltdown; older ones are dropped.
const SENT_KEPT: int = 256

## The tick the alarm was first heard sounding, -1 while it is silent.
var _start_tick: int = -1
## The last beat reached, counted from 0 at `_start_tick`.
var _last_beat: int = -1


func _init(haptics: HapticsSpec = null) -> void:
	spec = haptics


## Call once per frame: `sounding` is whether the alarm sounds after this
## frame's ticks and `tick` the simulation's tick then. Returns true when this
## call pulsed. Pulses reach a controller only while `xr_running`.
func update(sounding: bool, tick: int, held: bool, xr_running: bool) -> bool:
	if not sounding or spec == null:
		_start_tick = -1
		_last_beat = -1
		return false
	if _start_tick < 0 or tick < _start_tick:
		_start_tick = tick
		_last_beat = -1
	var beat: int = (tick - _start_tick) / period_ticks()
	if beat <= _last_beat:
		return false
	_last_beat = beat
	if held:
		return false
	var pulse: Dictionary = spec.pulse_for(HapticsSpec.MELTDOWN_ALARM)
	if pulse.is_empty():
		return false
	var hands: Array[String] = []
	for hand: String in ["left", "right"]:
		if request_hook.is_valid():
			request_hook.call(hand, pulse)
		var controller: XRController3D = left_controller if hand == "left" else right_controller
		if controller == null:
			continue
		_note_sent(tick, hand, xr_running and _send(controller, pulse))
		hands.append(hand)
	if log_beats:
		print("Meltdown: alarm beat %d at tick %d sent to \"%s\" on %s (%s)" % [beat, tick, HAPTIC_ACTION,
			" and ".join(hands) if not hands.is_empty() else "no hand",
			"to the controllers" if xr_running else "no XR session, nothing can buzz"])
	return true


## Hands `pulse` to `controller` through `sender`; true once it was handed on.
func _send(controller: XRController3D, pulse: Dictionary) -> bool:
	if not sender.is_valid():
		return false
	sender.call(controller, HAPTIC_ACTION, float(pulse["frequency_hz"]), float(pulse["amplitude"]),
		float(pulse["duration_s"]))
	return true


## The real sender: the pulse goes to the controller's OpenXR output action now.
static func send_to_controller(controller: XRController3D, action: String, frequency_hz: float,
		amplitude: float, duration_s: float) -> void:
	controller.trigger_haptic_pulse(action, frequency_hz, amplitude, duration_s, 0.0)


func _note_sent(tick: int, hand: String, reached: bool) -> void:
	sent.append([tick, hand, reached])
	sent_count += 1
	if sent.size() > SENT_KEPT:
		sent.pop_front()


## The file's period in simulation ticks, at least one.
func period_ticks() -> int:
	if spec == null:
		return 1
	return maxi(1, roundi(spec.alarm_period_s * float(ReactorState.TICKS_PER_SECOND)))
