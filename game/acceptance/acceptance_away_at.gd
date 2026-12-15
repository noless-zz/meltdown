class_name AcceptanceAwayAt
extends ShipInputSource

## For the m5 `coop_away` step (#2394, PLT-7): the hosting headset's own
## input, which takes the headset off at a set tick, as losing focus would.
## Before that it is the step's replay; after it, the game's `HeadsetAway`
## gives the ship neutral input and asks this source for none.

var _inner: ShipInputSource
var _coop: HostedCoop
var _at_tick: int


func _init(inner: ShipInputSource, coop: HostedCoop, at_tick: int) -> void:
	_inner = inner
	_coop = coop
	_at_tick = at_tick


func next_input(tick: int) -> ShipInput:
	if tick >= _at_tick and _coop.away != null and not _coop.away.away:
		_coop.away.lose_focus()
	return _inner.next_input(tick)
