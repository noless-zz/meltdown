class_name HubVisit
extends RefCounted

## Shows another pilot's base in the home base's room, and the pilot's own again
## (#3293, COOP-7, MP-1, CRW-2, CRW-5, PRF-2, CMF-8). Every base is the same
## room, so a visit builds no second one: the miners in the tavern, the ship on
## the cradle and the Logbook's billboard are drawn from a `BaseCard`
## (`HubVisitText`), and the frame costs what it did.
##
##     STILL -> OUT (the view goes dark) -> WORK (dark) -> IN -> STILL
##
## The work is one step a frame under the full cover, each a part of what the
## base's own opening does in a frame (#1567), and the cover stays until the
## last miner is drawn. `HubWiring` shows the cover on the hops' quad and takes
## no input meanwhile. Afterwards the pilot stands at the dock hatch, facing in
## (`HubHop.arrive`, #3294), there as well as home again.
##
## While another base is shown only the Co-op station, the hatch (`HubDock`) and the
## transfer terminal (`HubTransfer`, #3337) are offered, and the tavern to look at. The pilot's own profile, fitting and waiting run are only read,
## to draw his base again (MP-2). What a visit had to make is freed on the way
## to the next base. `hub` is handed in each time, as it holds this object.
##
## `renew` draws the base being shown again in the same way, once its crew is another
## (#3338): the pilot stays where he stands, with the station he uses still in use.

enum Phase { STILL, OUT, WORK, IN }

## The stations that stay in use at another base: the pilot's own lobby, the way on and the
## terminal, which changes the two pilots' saves only once both approve (COOP-8).
const OFFERED: Array[String] = ["coop", HubDock.STATION, HubTransfer.STATION]

## Whose base the room shows; null for the pilot's own.
var card: BaseCard = null
var phase: Phase = Phase.STILL

var _elapsed: float = 0.0
var _steps: Array[Callable] = []
## The text of the base being shown.
var _next: HubText = null
## The pilot's own text while another base's is open; null at home.
var _home: HubText = null
## The slots whose pieces the pilot's own ship had made before the visit.
var _own_pieces: Array[String] = []


## Fades to the base of `to`, or to the pilot's own when `to` is null. Returns
## why it cannot, changing nothing, or "".
func show(hub: HubWiringBase, to: BaseCard) -> String:
	if to != null and to.error != "":
		return to.error
	if not hub.is_open() or hub.stations == null:
		return "the base is not open"
	if changing() or hub.stations.opening() or hub.launching.holding() or hub.launching.is_launching():
		return "the base is still changing"
	if to == null and card == null:
		return "the pilot is at home"
	hub.save_if_due()
	_steps = _work(hub, to)
	phase = Phase.OUT
	_elapsed = 0.0
	return ""


## Fades out and in again on the base being shown, drawn anew: another's as `to` has it
## now, or the pilot's own with null. Returns why it cannot, changing nothing, or "".
func renew(hub: HubWiringBase, to: BaseCard) -> String:
	if (to == null) != (card == null):
		return "another base is shown"
	if not hub.is_open() or hub.stations == null:
		return "the base is not open"
	if changing() or hub.stations.opening() or hub.launching.holding() or hub.launching.is_launching():
		return "the base is still changing"
	_steps = [_read_again.bind(hub, to), _count, _seat.bind(hub), _tell.bind(hub), _write_log.bind(hub),
		_fit_ship.bind(hub), _show_again.bind(hub)]
	phase = Phase.OUT
	_elapsed = 0.0
	return ""


## The text of the pilot's own base, also while he is away.
func own(hub: HubWiringBase) -> HubText:
	return _home if _home != null else hub.text


## Whether the view is on its way to another base: nothing is pressed or walked then.
func changing() -> bool:
	return phase != Phase.STILL


## Whether the base is being drawn anew, so nobody else needs to.
func working() -> bool:
	return phase == Phase.WORK


## The cover over the room, 0..1: full on every frame anything changes.
func cover(fade: LaunchFade) -> float:
	match phase:
		Phase.OUT:
			return clampf(_elapsed / fade.fade_out_seconds, 0.0, 1.0)
		Phase.WORK:
			return 1.0
		Phase.IN:
			return 1.0 - clampf(_elapsed / fade.fade_in_seconds, 0.0, 1.0)
	return 0.0


## One frame of `seconds`; 0 holds everything still. Returns the cover.
func advance(hub: HubWiringBase, seconds: float) -> float:
	var fade: LaunchFade = hub.launching.fade
	if phase == Phase.STILL or seconds <= 0.0:
		return cover(fade)
	_elapsed += seconds
	if phase == Phase.OUT and _elapsed >= fade.fade_out_seconds:
		phase = Phase.WORK
	if phase == Phase.WORK:
		if not _steps.is_empty():
			(_steps.pop_front() as Callable).call()
		elif hub.room.crowd == null or hub.room.crowd.settled():
			phase = Phase.IN
			_elapsed = 0.0
		else:
			hub.room.crowd.work()  # Besides its own share (#2584): these frames do nothing else.
	elif phase == Phase.IN and _elapsed >= fade.fade_in_seconds:
		phase = Phase.STILL
	return cover(fade)


## The base closes: the stations are the pilot's own again, at once. The room
## is drawn anew as the base next opens.
func end(hub: HubWiringBase) -> void:
	phase = Phase.STILL
	_steps.clear()
	_next = null
	if _home == null:
		return
	_tidy(hub)
	_leave(hub)


## What changing to `to` does, a frame each.
func _work(hub: HubWiringBase, to: BaseCard) -> Array[Callable]:
	return [_read.bind(hub, to), _seat.bind(hub), _tell.bind(hub), _tidy.bind(hub), _write_log.bind(hub),
		_fit_ship.bind(hub), _open.bind(hub, to)]


func _read(hub: HubWiringBase, to: BaseCard) -> void:
	if _home == null:
		var mounts: HubShipMounts = HubShipMounts.of(hub.room)
		_own_pieces = mounts.pieces.keys() if mounts != null else [] as Array[String]
	_next = HubVisitText.of(to, own(hub)) if to != null else own(hub)
	_next.model.crew_count()  # Kept for the Crew board's drawing.


func _read_again(hub: HubWiringBase, to: BaseCard) -> void:
	if to != null:
		card = to
		(hub.text as HubVisitText).take(to)
	_next = hub.text


## A frame of its own: a full hall takes the longest of these steps but the stories.
func _count() -> void:
	_next.model.crew_count()


func _seat(hub: HubWiringBase) -> void:
	hub.room.seat_crew(CrewRoster.roles_of(_next.model.profile), CrewRoster.ranks_of(_next.model.profile))


func _tell(hub: HubWiringBase) -> void:
	if hub.stories != null:
		hub.stories.open(_next.model.profile, _next.model.roles)


## Frees what the base shown until now had made for itself.
func _tidy(hub: HubWiringBase) -> void:
	hub.stations.forget_guests()
	var mounts: HubShipMounts = HubShipMounts.of(hub.room)
	if mounts != null and _home != null:
		for slot: String in mounts.pieces.keys():
			if not _own_pieces.has(slot):
				mounts.pieces[slot].free()
				mounts.pieces.erase(slot)
				mounts.piece_items.erase(slot)


func _write_log(hub: HubWiringBase) -> void:
	HubLogBillboard.draw_from(hub.stations.billboard, _next)


func _fit_ship(hub: HubWiringBase) -> void:
	HubShipMounts.draw_in(hub.room, _next, hub.stations.screen_look())


## Hands the stations the base's text; the signs, the door and the Crew board
## are drawn from it here, and the billboard and the ship already were.
func _open(hub: HubWiringBase, to: BaseCard) -> void:
	if to == null:
		_leave(hub)
	else:
		if _home == null:
			_home = hub.text
		card = to
		hub.text = _next
		hub.stations.change_hub(_next, OFFERED, HubDock.STATION)
	_next = null
	hub.stations.redraw()
	if hub.hop != null and hub.hop.places.arrival >= 0:
		hub.hop.arrive()


func _show_again(hub: HubWiringBase) -> void:
	_next = null
	hub.stations.redraw()
	hub.stations.stepper.hold_all()  # What was pressed in the dark acts on nothing.


## The stations hold the pilot's own text again, with the hatch chosen.
func _leave(hub: HubWiringBase) -> void:
	hub.text = _home
	hub.stations.change_hub(_home, [], HubDock.STATION)
	card = null
	_home = null
