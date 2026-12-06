extends RefCounted

## The Fitting Bay's mounts on the cradle ship, through the real `HubStations`
## and `HubRoom` (#1776, CRF-4, CRW-2, ARC-3, MP-2): a mark on every weapon and
## utility slot while the bay is in use and none elsewhere, a piece on every
## filled slot, the aim at a mount selecting that slot's row so A opens its
## list, and the ray's dot ending at the mount. The hub text's side is
## `test_hub_fit_mounts.gd`'s.

const Stations: GDScript = preload("res://tests/test_hub_stations.gd")
const Bay: GDScript = preload("res://tests/test_hub_fit_bay.gd")
## The aim comes from the seat, as the stations' own tests aim.
const SEAT: Vector3 = Vector3.ZERO


## The room's stations open at the Fitting Bay over a hub that built what it can.
static func _at_the_bay() -> Array:
	var hub: HubText = Bay._built_hub()
	hub.leave_station()
	var stations: HubStations = Stations._open(hub)
	Stations._use(stations, HubFitBay.STATION)
	stations.advance(HubStations.SETTLE_SECONDS)
	return [hub, stations]


static func _room(stations: HubStations) -> HubRoom:
	return stations.get_parent() as HubRoom


func test_the_cradle_ship_carries_a_mount_for_every_weapon_and_utility_slot() -> String:
	var opened: Array = _at_the_bay()
	var hub: HubText = opened[0]
	var stations: HubStations = opened[1]
	var mounts: HubShipMounts = HubShipMounts.of(_room(stations))
	var problem: String = ""
	var want: int = (hub.ship_mounts()["mounts"] as Array).size()
	if mounts == null:
		problem = "the room's ship has no mounts"
	elif mounts.marks.size() != want:
		problem = "%d marks on the ship, %d slots with a mount" % [mounts.marks.size(), want]
	else:
		for slot: String in mounts.marks:
			if not mounts.marks[slot].visible or mounts.marks[slot].layers != HubRoom.LAYER_BIT:
				problem = "%s's mark is hidden or off the room's layer" % slot
	Stations._free(stations)
	return problem


func test_the_marks_hide_away_from_the_bay_and_fitted_pieces_stay() -> String:
	var opened: Array = _at_the_bay()
	var hub: HubText = opened[0]
	var stations: HubStations = opened[1]
	var weapon: String = Bay._weapon(hub)
	var problem: String = hub.model.fit("primary[1]", weapon) if weapon != "" else "no weapon built"
	Stations._tap(stations, DevMenuModel.LEFT)
	var mounts: HubShipMounts = HubShipMounts.of(_room(stations))
	if problem == "" and hub.station != "":
		problem = "back did not leave the bay"
	if problem == "":
		for slot: String in mounts.marks:
			if mounts.marks[slot].visible:
				problem = "%s's mark shows away from the bay" % slot
	if problem == "" and (not mounts.pieces.has("primary[1]") or not mounts.pieces["primary[1]"].visible):
		problem = "%s fitted in primary[1] shows no piece on the ship" % weapon
	if problem == "" and mounts.pick(SEAT, mounts.place("primary[1]", _room(stations)) - SEAT, _room(stations)) != "":
		problem = "a mount was picked away from the bay"
	Stations._free(stations)
	return problem


func test_pointing_at_a_mount_selects_its_slot_and_a_opens_its_list() -> String:
	var opened: Array = _at_the_bay()
	var hub: HubText = opened[0]
	var stations: HubStations = opened[1]
	var room: HubRoom = _room(stations)
	var mounts: HubShipMounts = HubShipMounts.of(_room(stations))
	var problem: String = ""
	var at: Vector3 = mounts.place("secondary[1]", room)
	if stations.point(SEAT, at - SEAT) != "secondary[1]":
		problem = "the aim at secondary[1]'s mount points at \"%s\"" % stations.aim_point.pointed
	elif hub.selected() != {"action": HubFitBay.ACTION_SLOT, "slot": "secondary[1]"}:
		problem = "the selected row is %s" % hub.selected()
	elif mounts.selected != "secondary[1]":
		problem = "the ship rings \"%s\"" % mounts.selected
	if problem == "":
		var hit: Variant = AimTargets.slot_hit(stations, room, SEAT, at - SEAT)
		if not hit is Vector3 or (hit as Vector3).distance_to(at) > 0.01:
			problem = "the ray's dot ends at %s, the mount is at %s" % [hit, at]
	if problem == "":
		Stations._tap(stations, DevMenuModel.CONFIRM)
		if hub.fit_slot != "secondary[1]":
			problem = "A on the pointed mount chose \"%s\"" % hub.fit_slot
		elif mounts.pointable or mounts.selected != "secondary[1]":
			problem = "with the list open the mounts are pointable %s, ringed \"%s\"" % [mounts.pointable, mounts.selected]
	Stations._free(stations)
	return problem


func test_a_ray_past_every_mount_picks_none() -> String:
	var opened: Array = _at_the_bay()
	var stations: HubStations = opened[1]
	var mounts: HubShipMounts = HubShipMounts.of(_room(stations))
	var picked: String = mounts.pick(SEAT, Vector3.UP, _room(stations))
	Stations._free(stations)
	return "" if picked == "" else "a ray at the ceiling picked %s" % picked
