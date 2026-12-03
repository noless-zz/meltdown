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
	for hand: String in ["left", "right"]:
		if request_hook.is_valid():
			request_hook.call(hand, pulse)
		var controller: XRController3D = left_controller if hand == "left" else right_controller
		if xr_running and controller != null:
			controller.trigger_haptic_pulse(HAPTIC_ACTION, pulse["frequency_hz"], pulse["amplitude"],
				pulse["duration_s"], 0.0)
	return true


## The file's period in simulation ticks, at least one.
func period_ticks() -> int:
	if spec == null:
		return 1
	return maxi(1, roundi(spec.alarm_period_s * float(ReactorState.TICKS_PER_SECOND)))
