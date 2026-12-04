class_name HubStationSelect
extends RefCounted

## Takes a home base station into use by pressing the stick and A as the
## pilot would (#1408, DEV-7, ARC-3): stick left until no station is in use,
## stick right along the room's order until the station is highlighted, then
## A. Each press goes through `HubStations.update` with a release after it, so
## the station rules, refusals and drawings are exactly the player's. Moving
## between stations changes no profile, fitting or simulation state (MP-2);
## A on a station only takes it into use. Used by the test checklist's
## `station` step action. On the Workbench, `point_at` flips its pages with
## the stick and selects with the aim, as the pilot does (#1771).

## Pages a flip search tries each way.
const FLIPS_MOST: int = 16


## Takes station `id` into use; true when it is. False, pressing nothing, for
## an unknown id or closed stations.
static func select(stations: HubStations, id: String) -> bool:
	if stations == null or not stations.visible or stations.hub == null or not stations.ids.has(id):
		return false
	if stations.in_use == id:
		return true
	stations.update({})  # Lets go of anything the last frame held, so the first press counts.
	# Stick left steps back inside a station that has depth (the Fitting Bay) before it leaves it.
	for i: int in stations.ids.size() * 4:
		if stations.in_use == "":
			break
		_press(stations, DevMenuModel.LEFT)
	for i: int in stations.ids.size():
		if stations.highlighted_id() == id:
			break
		_press(stations, DevMenuModel.RIGHT)
	if stations.in_use == "" and stations.highlighted_id() == id:
		_press(stations, DevMenuModel.CONFIRM)
	return stations.in_use == id


## One press of `action` and its release, as two frames of the stick or A.
static func _press(stations: HubStations, action: String) -> void:
	stations.update({action: true})
	stations.update({})


## The aim's ray (room space: [origin, direction]) from the seat's eye onto
## node or tile `id` drawn on the station in use, or [] when it is not drawn
## there now (#1771: on the Workbench only the aim selects).
static func aim_for(stations: HubStations, id: String) -> Array[Vector3]:
	var none: Array[Vector3] = []
	if stations == null or stations.in_use == "" or stations.room() == null:
		return none
	var drawn: Node3D = stations.tree_view(stations.in_use)
	if drawn == null:
		drawn = stations.view(stations.in_use)
	if drawn == null or not drawn.visible or not HubStationPoint.spots(drawn).has(id):
		return none
	var origin: Vector3 = stations.room().pilot_eye.origin  # The seat, or the station's place (#1772).
	return [origin, HubStationPoint.place(drawn, stations.room(), id) - origin]


## Flips the station in use's pages with the stick (its hub text's
## `page_shown`), as the pilot would, until node or tile `id` is drawn; true
## once it is. Back to the first page first, never past it (that would leave).
static func flip_to(stations: HubStations, id: String) -> bool:
	if not stations.hub.has_method("page_shown"):
		return not aim_for(stations, id).is_empty()
	for i: int in FLIPS_MOST:
		if not aim_for(stations, id).is_empty() or int(stations.hub.call("page_shown")) <= 0:
			break
		_press(stations, DevMenuModel.LEFT)
	for i: int in FLIPS_MOST:
		if not aim_for(stations, id).is_empty():
			return true
		var page: int = int(stations.hub.call("page_shown"))
		if page < 0:
			return false
		_press(stations, DevMenuModel.RIGHT)
		if int(stations.hub.call("page_shown")) == page:
			break
	return not aim_for(stations, id).is_empty()


## Points the aim at node or tile `id` on the station in use, flipping pages
## to it first; true when it is then the one selected.
static func point_at(stations: HubStations, id: String) -> bool:
	if not flip_to(stations, id):
		return false
	var ray: Array[Vector3] = aim_for(stations, id)
	return stations.point(ray[0], ray[1]) == id
