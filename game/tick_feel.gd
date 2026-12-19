class_name TickFeel
extends RefCounted

## What one session advance's events make this headset's pilot feel: the
## cockpit shake (#169) and the hit flash, hand pulses, part marks and miner
## cues of `CombatWiring.feed_events` (#618). Split out of
## `MainFrame.end_one_tick_if_flown` (#2697) so the co-op flow checker drives
## the very calls the frame makes. It reads session copies and never writes
## simulation state (MP-2).

## Feeds `events`, one session advance's, with `ship`, the local ship's copy
## after it, to the shake in `shaking` and to `combat`. `own_ship` is the
## local ship's index (`LocalSession.own_ship`): 0 in solo play and for a
## co-op host, another ship for a joiner, who feels only its own hits (#2698).
static func feed(events: Array[SimEvent], ship: ShipState, own_ship: int, shaking: HitShakeWiring,
		combat: CombatWiring, xr_running: bool) -> void:
	if shaking != null:
		shaking.feed(events, own_ship, ship.orientation)
	combat.feed_events(events, ship, own_ship, xr_running)
