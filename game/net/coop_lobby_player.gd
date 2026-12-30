class_name CoopLobbyPlayer
extends RefCounted

## One player in a co-op lobby (#2296). `id` is given by the host on joining
## and never reused in that lobby, so a ready mark sent just as someone else
## leaves still reaches the right player. Only the host holds `ship`; every
## lobby holds what the slot tiles show of it (#2702): its guns and how well
## the player is connected.

## The host's own place, a joiner whose round trip is quick, one whose is not.
const LINK_HOST: int = 0
const LINK_GOOD: int = 1
const LINK_SLOW: int = 2
## A joiner turns slow above this round trip and good again below the lower
## one, so a link near the line does not flicker between the two.
const SLOW_ABOVE_MS: float = 200.0
const GOOD_BELOW_MS: float = 120.0

var id: int = 0
var name: String = ""
var ready: bool = false
## The player's fitted ship as `ReplayShipLines.ship_text`; empty on clients.
var ship: String = ""
## The fitted ship's primary weapon ids, each once, in slot order, joined by
## ","; the tiles name them from the weapon files.
var guns: String = ""
var link: int = LINK_GOOD
## The id of the player whose home base this one is in (#3296): their own at first.
var base: int = 0


func _init(p_id: int = 0, p_name: String = "", p_ready: bool = false, p_ship: String = "") -> void:
	id = p_id
	base = p_id
	name = p_name
	ready = p_ready
	ship = p_ship


## A joiner's link after a round trip of `round_trip_ms`, from `was`.
static func link_for(round_trip_ms: float, was: int) -> int:
	if round_trip_ms > SLOW_ABOVE_MS:
		return LINK_SLOW
	if round_trip_ms < GOOD_BELOW_MS:
		return LINK_GOOD
	return LINK_SLOW if was == LINK_SLOW else LINK_GOOD
