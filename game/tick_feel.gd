class_name TickFeel
extends RefCounted

## What one session advance's events make this headset's pilot feel: the
## cockpit shake (#169) and the hit flash, hand pulses, part marks and miner
## cues of `CombatWiring.feed_events` (#618). Split out of
## `MainFrame.end_one_tick_if_flown` (#2697) so the co-op flow checker drives
## the very calls the frame makes. It reads session copies and never writes
## simulation state (MP-2).

## The ship whose events these cues follow. Ship 0 is the local ship only in
## solo play and for a co-op host; a joiner flies another ship, so it feels
## the host's hits and not its own (#2698). The checker marks that as known.
const FELT_SHIP: int = 0


## Feeds `events`, one session advance's, with `ship`, the local ship's copy
## after it, to the shake in `shaking` and to `combat`.
static func feed(events: Array[SimEvent], ship: ShipState, shaking: HitShakeWiring,
		combat: CombatWiring, xr_running: bool) -> void:
	if shaking != null:
		shaking.feed(events, FELT_SHIP, ship.orientation)
	combat.feed_events(events, ship, xr_running)
