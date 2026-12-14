class_name HeadsetAway
extends ShipInputSource

## What happens when the headset loses focus (PLT-7, #2308): it was taken off
## or the system menu is up. Solo play pauses, as it always has. In co-op the
## shared game cannot wait for one player, so nothing pauses: this player's
## ship gets neutral input (no thrust, turn, fire or held button) until focus
## returns, and the view shows the safe overlay (`AwayOverlay`).
##
## It sits between the session and the real input source, so the network and
## the simulation see an ordinary input either way (MP-2, ARC-3).

## True when this player is in a co-op session; false for solo.
var coop: bool = false
## True from losing focus until it comes back.
var away: bool = false

var _inner: ShipInputSource


func _init(inner: ShipInputSource = null, p_coop: bool = false) -> void:
	_inner = inner if inner != null else ShipInputSource.new()
	coop = p_coop


func lose_focus() -> void:
	away = true


func regain_focus() -> void:
	away = false


## Whether the session should pause now: only in solo play.
func pauses_session() -> bool:
	return away and not coop


## Whether the safe overlay should show now: only in co-op.
func shows_overlay() -> bool:
	return away and coop


## The real input, or neutral input while away in co-op. In solo the session
## is paused then and asks for none.
func next_input(tick: int) -> ShipInput:
	if away and coop:
		return ShipInput.new()
	return _inner.next_input(tick)
