class_name ShipSoundFeed
extends RefCounted

## What every ship sounds like on this headset, taken once per frame (#2742,
## AUD-1, MP-1, MP-10): the ships in the sim's order, so a cue is placed at
## the ship it happened to, and the events to hear.
##
## Before #2742 the cues were handed the local ship alone as ship 0, so on a
## joiner the host's wall hits and robot hits sounded at the joiner's own ship,
## and the joiner's own were placed at the origin. Now the local ship sits at
## its own number (`LocalSession.own_ship`) and every other ship at its own.
##
## In hosted co-op the drawn sim is this pilot's prediction, whose other ships
## are guesses (decision record 0016). So the other ships' body events and every
## escape pod's (`NetOthers.heard_agreed`) are heard from the agreed sim instead
## (`NetOthers.take_heard`), a round trip late but once, at the ship or pod
## as it is drawn; every other event is heard as the session reports it.
##
## It sits beside `main.gd` because it reads the `net/` session; it hands the
## view copies and writes nothing back (MP-2).

## Every ship after the latest tick, in the sim's order.
var fleet: Array[ShipState] = []
## The other ships before and after the latest tick, and each one's number in the sim.
var others_before: Array[ShipState] = []
var others_now: Array[ShipState] = []
var other_numbers: Array[int] = []
## The events of this frame: the engines hear them.
var events: Array[SimEvent] = []

## The agreed events the cues have not heard yet: a frame with no new
## tick plays no cue, so what arrived on it waits for the next (`cue_events`).
var _cue_backlog: Array[SimEvent] = []
var _frame: Array[SimEvent] = []
var _own_ship: int = 0
var _hosted: bool = false


## Takes this frame's ships and events from `session`. Call it once a frame,
## before anything hears them: it takes the agreed events it uses.
func take(session: LocalSession) -> void:
	others_before = session.previous_others()
	others_now = session.current_others()
	other_numbers = numbers_of(session)
	# Placed as the bolt view places them (`ShotShips`): own at its number, others at theirs.
	fleet = ShotShips.build(session.own_ship, Transform3D.IDENTITY, session.current_ship(), other_numbers,
		others_before, others_now, 1.0).ships
	var heard: Array[SimEvent] = []
	_hosted = session.hosted != null
	if _hosted:
		heard = session.hosted.others.take_heard()
	_frame = session.frame_events()
	_own_ship = session.own_ship
	_cue_backlog.append_array(heard)
	if _cue_backlog.size() > NetOthers.HEARD_LIMIT:
		_cue_backlog = _cue_backlog.slice(_cue_backlog.size() - NetOthers.HEARD_LIMIT)
	events = events_of(_frame, _own_ship, heard, _hosted)


## The prediction's SHIP_HITs of other ships this frame: not heard (the
## agreed game's are), but each still takes the robot bolt that ended on that
## ship, so the bolt does not also knock (`SoundCueEvents.feed`'s claims).
func cue_claims() -> Array[SimEvent]:
	return claims_of(_frame, _own_ship, _hosted)


## `frame`'s SHIP_HITs of ships other than `own_ship` in hosted co-op (`hosted`).
static func claims_of(frame: Array[SimEvent], own_ship: int, hosted: bool) -> Array[SimEvent]:
	var claims: Array[SimEvent] = []
	if not hosted:
		return claims
	for event: SimEvent in frame:
		if event.ship != own_ship and event.kind == SimEvent.Kind.SHIP_HIT:
			claims.append(event)
	return claims


## The events for the cues: this frame's, with every agreed event not yet
## heard; the backlog starts empty again.
func cue_events() -> Array[SimEvent]:
	var placed: Array[SimEvent] = []
	for event: SimEvent in _cue_backlog:
		placed.append(at_drawn_ship(event, fleet))
	_cue_backlog = []
	return events_of(_frame, _own_ship, placed, _hosted)


## `event`, or for a ship lost or brought back a copy placed at that ship in
## `ships`: the event says where the agreed game had it, and it is drawn ahead of
## that (#3106). A pod's events stay: up to then the pod is drawn where they say.
static func at_drawn_ship(event: SimEvent, ships: Array[ShipState]) -> SimEvent:
	if event.kind != SimEvent.Kind.SHIP_DESTROYED and event.kind != SimEvent.Kind.SHIP_RESTORED \
			or event.ship < 0 or event.ship >= ships.size():
		return event
	return SimEvent.new(event.kind, event.ship, event.magnitude, ships[event.ship].position)


## The sim's number of each of `session`'s other ships, in their order: the
## hosted game's own list, else 1 and up (the stress scene's extra ships).
static func numbers_of(session: LocalSession) -> Array[int]:
	if session.hosted != null:
		return session.hosted.others.ships.duplicate()
	var numbers: Array[int] = []
	for index: int in session.current_others().size():
		numbers.append(index + 1)
	return numbers


## The events to hear: `frame`'s, except that in hosted co-op (`hosted`) the
## events `NetOthers.heard_agreed` names are `agreed`'s and not the prediction's.
static func events_of(frame: Array[SimEvent], own_ship: int, agreed: Array[SimEvent],
		hosted: bool) -> Array[SimEvent]:
	if not hosted:
		return frame
	var kept: Array[SimEvent] = []
	for event: SimEvent in frame:
		if not NetOthers.heard_agreed(event, own_ship):
			kept.append(event)
	kept.append_array(agreed)
	return kept
