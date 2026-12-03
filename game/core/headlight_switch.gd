class_name HeadlightSwitch
extends RefCounted

## The headlight switch (CMB-5, #1602): turns `ShipState.headlight_on` over
## once per press of `ShipInput.headlight_toggle`.
##
## The state lives in the simulation, not in the view, so a replay flies the
## same light, a client and the host agree on it (MP-2) and stealth can read it
## later (LGT-2). The view only shows it (`Headlight.show_switch`).


## Applies this tick's `held` to `ship`: a press that was not held on the last
## tick flips the light. A destroyed ship takes no input (RUN-7), so its light
## stays as it was. Returns true when the light changed.
static func apply(ship: ShipState, held: bool) -> bool:
	if ship.is_destroyed():
		return false
	var pressed: bool = held and not ship.headlight_was_held
	ship.headlight_was_held = held
	if pressed:
		ship.headlight_on = not ship.headlight_on
	return pressed
