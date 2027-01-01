class_name HubRenewal
extends RefCounted

## Has the base follow what was handed over at a transfer terminal (#3338; COOP-8, COOP-7,
## CRW-1, CRW-2, CRW-5, PRF-2, CMF-8): the pilot's own after a deal of his, and the one he
## visits when a new card of it comes.
##
## On the frame after the deal what was kept of the base's words is dropped, so that each
## is right the next time it is asked for (`HubKeepRenew.after_deal`); then the crew is
## counted and the stations are drawn, a frame each. The lobby is given the new ship and
## card next (`CoopStationCards.renew`, #3367), so that none of it shares a frame. Miners who
## came or went are then put in the tavern under the full cover of `HubVisit.renew`, so nobody
## is seen to appear. A deal of components alone covers nothing.
##
## It looks at the saves and cards and writes neither (MP-2). Beside `main.gd`, as the
## cards are the net layer's lobby's.

## The pilot's crew as his base was last told of it: a copy, since a deal changes the array.
var _crew: Array[Dictionary] = []
var _opened: HubText = null
## What is left to do for the last deal, a frame each.
var _steps: Array[Callable] = []
## Whether the tavern has the crew of `_crew`.
var _seated: bool = true
## The card of the base being visited, and the bytes it was last compared with.
var _card: BaseCard = null
var _bytes: PackedByteArray = PackedByteArray()


## One frame at the open base of `hub`, after its deals, on which no save was written and
## nothing is drawn yet: each step here is long with a large crew, and is the only one.
func follow(hub: HubWiringBase) -> void:
	var own: HubText = hub.visit.own(hub)
	if own != _opened:
		_opened = own
		_crew = own.model.profile.crew.duplicate()
		_steps.clear()
		_seated = true
	elif hub.visit.working():
		return  # The tavern of an earlier deal has a step of its own on this frame.
	elif hub.coop.deals.moved:
		hub.coop.deals.moved = false
		_steps = [HubKeepRenew.after_deal.bind(own), own.model.crew_count, _draw.bind(hub, own)]
	if not _steps.is_empty():
		(_steps.pop_front() as Callable).call()
		return
	if hub.coop.cards.go_on(hub.coop):
		return
	if hub.visit.changing() or (hub.coop.lobby != null and hub.coop.lobby.gather.on):
		return
	if hub.visit.card == null:
		_card = null
		if not _seated and hub.visit.renew(hub, null) == "":
			_seated = true
		return
	_seated = true  # Going home reads the crew again.
	_look_at_card(hub)


## The base closes.
func close() -> void:
	_opened = null
	_steps.clear()
	_crew = []
	_card = null
	_bytes = PackedByteArray()


func _draw(hub: HubWiringBase, own: HubText) -> void:
	hub.coop.changed = true  # Later in this frame.
	_seated = _seated and _crew == own.model.profile.crew
	_crew = own.model.profile.crew.duplicate()


func _look_at_card(hub: HubWiringBase) -> void:
	if hub.coop.lobby == null:
		return  # On his way home (`HubDock.follow`).
	var bytes: PackedByteArray = hub.coop.lobby.cards.bytes_of(hub.dock.host_id)
	if hub.visit.card == _card and bytes == _bytes:
		return
	var fresh: BaseCard = hub.coop.cards.of(hub.coop.lobby, hub.dock.host_id)
	if fresh != null and fresh.error == "" and not fresh.equals(hub.visit.card) and hub.visit.renew(hub, fresh) != "":
		return  # Asked again on the next frame.
	_card = hub.visit.card
	_bytes = bytes
