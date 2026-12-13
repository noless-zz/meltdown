class_name ChecklistBoardMoving
extends RefCounted

## Moving and pinning the open checklist board (#2229, DEV-6, CMF-8, ARC-3):
## the aiming hand pointed at the board's top bar, the same hand's grip held
## drags it, and letting go leaves it there; the board's pin button
## (`ChecklistBoardModel.STAY`) pins it to the pilot or unpins it. Where it
## then stands is `ChecklistBoardPlace`'s, which this hands the rig-space
## head, aim and, at the home base, the room's transform under the rig.
##
## It is separate from `ChecklistWiring` so that file stays under the size
## limit; it sits beside it because it joins the `xr/` page to the hub's room.
## It moves only the board: no view, no rig, no simulation state (CMF-8, MP-2).

## A grip pulled past this holds the board; let go below `GRIP_UP` drops it,
## so a grip resting near one value does not flicker.
const GRIP_DOWN: float = 0.6
const GRIP_UP: float = 0.4

var page: ChecklistPage
var place: ChecklistBoardPlace
## The hub whose room an unpinned board stays in; null away from any base.
var hub: HubWiring = null
var _grip_was_down: bool = true


func _init(p_page: ChecklistPage, p_hub: HubWiring = null) -> void:
	page = p_page
	hub = p_hub
	var spec: ChecklistBoardSpec = page.board.spec
	place = ChecklistBoardPlace.new(spec.place_near_m, spec.place_far_m)


## True while the hub's room is around the pilot.
func at_base() -> bool:
	return hub != null and hub.is_open() and hub.room != null


## The room's transform under the rig at the base, else identity.
func room() -> Transform3D:
	return hub.room.transform if at_base() else Transform3D.IDENTITY


## Shows the board drawing `view` where the pilot put it, or in front of
## `head` (rig space) when he has not placed it, or placed it in a room that
## is not around him now. A grip still held from before must be let go first.
func open(view: Dictionary, head: Transform3D) -> void:
	_grip_was_down = true
	place.cancel()
	if place.has_pose(at_base()):
		page.show_board_at(view, place.pose_in_rig(room()))
	else:
		page.show_board(view, head)


## One frame of the open board: `values` the controllers', `hand` the aiming
## hand, `head` the head's pose in the rig's space.
func tend(values: Dictionary, hand: String, head: Transform3D) -> void:
	var grip: float = float(values.get(hand + "_grip", 0.0))
	var down: bool = grip >= GRIP_DOWN or (_grip_was_down and grip > GRIP_UP)
	var pressed: bool = down and not _grip_was_down
	_grip_was_down = down
	var held: Dictionary = AimHand.pose_on(page.get_parent())
	var aim: Transform3D = held["aim"]
	if place.dragging():
		if not down or not bool(held["tracked"]):
			place.drop(page.transform, room(), at_base())
		else:
			page.place(place.drag(aim, head))
		return
	if pressed and bool(held["tracked"]):
		var hit: Variant = page.bar_point(aim)
		if hit != null:
			place.grab(aim, page.transform, hit as Vector3)


## Pins the board to the pilot where it stands, or unpins it there.
func toggle_pin() -> void:
	place.set_pinned(not place.pinned, page.transform, room(), at_base())


## The board closed or shrank: a drag in progress ends where the board is.
func stop() -> void:
	if place.dragging():
		place.drop(page.transform, room(), at_base())
