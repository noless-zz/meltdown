class_name WeaponHaptics
extends RefCounted

## A pulse on the hand whose trigger fired (#1611, PLT-6): one for a primary
## volley, one for a secondary shot, each its own entry in
## `HapticsSpec.DEFAULT_FILE`. The hand follows the mapping, so left-handed mode
## and a remapped trigger move the pulse with the trigger.
##
## The core reports no event for a shot, so, as the sound cues do
## (`SoundCueEvents`), a bolt seen for the first time is a shot. Both primary
## guns fire together (#1261), so all new primary bolts of one update are one
## volley and one pulse; the same holds for the secondaries.
##
## It reads the bolts it is handed and keeps only its own record of which it
## has seen; it never writes `Projectile`, `ShipState` or `Sim` (ARC-3, MP-2).

## The OpenXR output action bound to both hands, as `BoostHaptics` uses.
const HAPTIC_ACTION: String = "haptic"

## The pulses; null when the file was rejected, so nothing is sent.
var spec: HapticsSpec = null
## The rig's hands, set by the scene; null in tests and flat runs.
var left_controller: XRController3D = null
var right_controller: XRController3D = null
## Called with (hand: String, pulse: Dictionary) for every pulse asked for,
## sent or not, so tests can record the requests without a controller.
var request_hook: Callable = Callable()

## The bolts present on the last update, so each is counted once.
var _seen: Dictionary[Projectile, bool] = {}


func _init(haptics: HapticsSpec = null) -> void:
	spec = haptics


## Call once per frame with the bolts after the frame's ticks and `ship`, the
## local ship's index. Returns the kinds that pulsed, primary first. While
## `held` (a menu or panel is open, the session is paused or the ship is lost)
## new bolts are noted and nothing pulses, so closing the menu replays nothing.
## Pulses reach a controller only while `xr_running`.
func update(projectiles: Array[Projectile], ship: int, mapping: ThumbstickMapping, held: bool,
		xr_running: bool) -> Array[String]:
	var primary: bool = false
	var secondary: bool = false
	var current: Dictionary[Projectile, bool] = {}
	for projectile: Projectile in projectiles:
		if projectile == null:
			continue
		current[projectile] = true
		if _seen.has(projectile) or projectile.owner_index != ship:
			continue
		if projectile.secondary_slot >= 0:
			secondary = true
		else:
			primary = true
	_seen = current
	var fired: Array[String] = []
	if held:
		return fired
	if primary and _pulse(HapticsSpec.PRIMARY_FIRE, HapticsSpec.hand_for_action(mapping, "fire_primary"), xr_running):
		fired.append(HapticsSpec.PRIMARY_FIRE)
	if secondary and _pulse(HapticsSpec.SECONDARY_FIRE, HapticsSpec.hand_for_action(mapping, "fire_secondary"), xr_running):
		fired.append(HapticsSpec.SECONDARY_FIRE)
	return fired


## Forgets the bolts seen, for a new level.
func reset() -> void:
	_seen = {}


func _pulse(kind: String, hand: String, xr_running: bool) -> bool:
	if spec == null or hand == "":
		return false
	var pulse: Dictionary = spec.pulse_for(kind)
	if pulse.is_empty():
		return false
	if request_hook.is_valid():
		request_hook.call(hand, pulse)
	var controller: XRController3D = left_controller if hand == "left" else right_controller
	if xr_running and controller != null:
		controller.trigger_haptic_pulse(HAPTIC_ACTION, pulse["frequency_hz"], pulse["amplitude"],
			pulse["duration_s"], 0.0)
	return true
