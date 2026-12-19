class_name CombatHitCues
extends RefCounted

## What one session advance's events make the pilot feel (#618, #828): the hit
## flash and the hand pulses. Split from `CombatWiring` (#2369) to keep that
## file under the line limit; it holds no state, so the wiring keeps owning
## the flash and the haptics and hands them in. It reads session copies only
## and never writes simulation state (MP-2).


## Takes in `events` and `ship`, the local ship after the advance, whose
## index is `own_ship`: another ship's hits are not this pilot's (#2698). Every
## shot that hit it starts `flash` on its side and pulses that side's hand on
## `haptics`; with no `flash` (its file was rejected) the pulses still go. Every
## part it picked up pulses both. The strongest wall impact of the advance
## pulses the hand on that wall's side (#828), so a corner hit reported twice
## is still one pulse.
static func feed(events: Array[SimEvent], ship: ShipState, own_ship: int, xr_running: bool,
		flash: HitFlash, haptics: HitHaptics) -> void:
	if flash != null:
		for side: String in flash.feed(events, own_ship, ship.orientation, ship.shield, ship.hull):
			haptics.hit(side, xr_running)
	else:
		for event: SimEvent in events:
			if event.ship == own_ship and event.kind == SimEvent.Kind.SHIP_HIT:
				haptics.hit(HitFlash.side_for(event.vector, ship.orientation), xr_running)
	for event: SimEvent in events:
		if event.ship == own_ship and event.kind == SimEvent.Kind.SALVAGE_COLLECTED:
			haptics.pickup(xr_running)
	var strongest: SimEvent = null
	for event: SimEvent in events:
		if event.ship == own_ship and event.kind == SimEvent.Kind.WALL_IMPACT \
				and (strongest == null or event.magnitude > strongest.magnitude):
			strongest = event
	if strongest != null:
		# The normal points back into the tunnel, as a shot from the wall would fly.
		haptics.wall(HitFlash.side_for(strongest.vector, ship.orientation),
			strongest.magnitude, xr_running)
