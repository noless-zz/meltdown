class_name HandHaptics
extends BoostHaptics

## All the pulses `main.gd` drives from the session each frame (PLT-6): the
## afterburner's, which it keeps from `BoostHaptics` (#170), and since #1611 a
## pulse on the firing hand for each primary volley and secondary shot
## (`WeaponHaptics`) and the meltdown alarm's beat on both hands
## (`AlarmHaptics`). One object, so `main.gd` keeps one field and one call.
##
## It sits beside `main.gd` because it reads the `net/` session, which `xr/`
## may not depend on. It reads session copies and the read-only outcome, and
## never writes simulation state (ARC-3, MP-2).

## The shot pulses; the hands are handed down on every `follow`.
var weapons: WeaponHaptics = WeaponHaptics.new(spec)
## The alarm's beat; the hands are handed down on every `follow`.
var alarm: AlarmHaptics = AlarmHaptics.new(spec)

## The session followed last, by instance id: a new one (a restart, a new
## level, an acceptance step) starts a fresh list of the alarm's sent beats.
var _session_id: int = 0


## Call once per frame after the ticks. `held` is true while a menu or panel
## takes the controls, the session is paused or the ship is lost: the
## afterburner's stop still pulses, as before, but no shot or alarm does.
func follow(session: LocalSession, mapping: ThumbstickMapping, xr_running: bool, held: bool) -> void:
	if session.get_instance_id() != _session_id:
		_session_id = session.get_instance_id()
		alarm.sent.clear()
	update(session.current_ship().afterburner_active, mapping, xr_running)
	for part: Object in [weapons, alarm]:
		part.set("left_controller", left_controller)
		part.set("right_controller", right_controller)
		part.set("spec", spec)  # A test or a rejected file may change it after the start.
	weapons.update(session.current_projectiles(), 0, mapping, held, xr_running)
	alarm.update(alarm_sounds(session), session.sim.tick, held, xr_running)


## Whether the meltdown alarm sounds: the level's reactor is destroyed, the
## run is still going and the local ship is still in the level.
static func alarm_sounds(session: LocalSession) -> bool:
	var ship: ShipState = session.current_ship()
	return MapRouteWiring.reactor_destroyed(session) \
		and session.sim.outcome() == ExitRule.Outcome.RUNNING and ship.hull > 0.0 and not ship.escaped
