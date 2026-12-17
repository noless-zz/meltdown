extends RefCounted

## Every gun slot on the cradle ship can be seen and pointed at from the
## Fitting Bay, the far side included (#2531, CRF-4, CRF-5, CRW-2, DEV-7):
## the owner could reach only the guns on the bay's side. Through the real
## `HubStations` and `HubRoom`, from the bay's eye as `HubPlaces` gives it: no
## hull piece stands between the eye and any weapon slot's mark, the aim along
## that line selects the slot's row, and fitting through a far mark changes
## the fitting exactly as the bay's row does (MP-2).

const Stations: GDScript = preload("res://tests/test_hub_stations.gd")
const Bay: GDScript = preload("res://tests/test_hub_fit_bay.gd")
const Mounts: GDScript = preload("res://tests/test_hub_ship_mounts.gd")
const GUN_KINDS: Array[String] = ["primary", "secondary"]


## The bay's eye in the room's space, read from the places file itself.
static func _bay_eye(room: HubRoom) -> Vector3:
	var places: HubPlaces = HubPlaces.load_for(room.spec)
	return places.eye(places.index_of(HubFitBay.STATION)).origin


## Every weapon slot the ship look places a mount for.
static func _gun_slots() -> Array[String]:
	var slots: Array[String] = []
	for kind: String in GUN_KINDS:
		for index: int in ShipLookMounts.count_of(kind):
			slots.append("%s[%d]" % [kind, index])
	return slots


## The weapon slot of `kind` whose mount sits farther from the bay's eye.
static func _far_slot(mounts: HubShipMounts, kind: String) -> String:
	var far: String = ""
	var most: float = -1.0
	var look: Dictionary = ShipLook.load_file().mounts()
	for index: int in ShipLookMounts.count_of(kind):
		var away: float = (ShipLookMounts.point(look, kind, index) as Vector3).distance_to(mounts.bay_eye)
		if away > most:
			most = away
			far = "%s[%d]" % [kind, index]
	return far


## An item of `kind` the hub's profile has built, or "".
static func _built_of(hub: HubText, kind: String) -> String:
	for id: String in hub.model.crafted():
		if hub.model.tree.get_upgrade(id).kind == HubTextState.FITS[kind]:
			return id
	return ""


func test_no_hull_piece_hides_a_weapon_slots_mark_from_the_bay() -> String:
	var opened: Array = Mounts._at_the_bay()
	var stations: HubStations = opened[1]
	var room: HubRoom = Mounts._room(stations)
	var mounts: HubShipMounts = HubShipMounts.of(room)
	var problem: String = "the ship has no mounts or the room no bay" if mounts == null or mounts.bay_eye == null else ""
	var to_ship: Transform3D = HubScreenMeasure.in_space_of(mounts, room).affine_inverse() if problem == "" else Transform3D()
	var eye: Vector3 = to_ship * _bay_eye(room)
	var radius: float = float(ShipLook.load_file().mounts()["mark_m"]) * 0.5
	for slot: String in _gun_slots():
		if problem != "":
			break
		if not mounts.marks.has(slot) or not mounts.marks[slot].visible:
			problem = "%s shows no mark at the bay" % slot
		elif not ShipLookSight.seen(mounts.hull(), mounts.balls(), eye, mounts.marks[slot].position, radius):
			problem = "the hull hides %s's mark at %s from the bay's eye" % [slot, mounts.marks[slot].position]
	Stations._free(stations)
	return problem


func test_the_aim_from_the_bay_along_each_line_selects_that_slots_row() -> String:
	var opened: Array = Mounts._at_the_bay()
	var hub: HubText = opened[0]
	var stations: HubStations = opened[1]
	var room: HubRoom = Mounts._room(stations)
	var mounts: HubShipMounts = HubShipMounts.of(room)
	var eye: Vector3 = _bay_eye(room)
	var problem: String = ""
	for slot: String in _gun_slots():
		var toward: Vector3 = mounts.place(slot, room) - eye
		if HubStationAim.pick(eye, toward, {slot: mounts.place(slot, room)}, 0.01) != slot:
			problem = "the stations' pick along the line misses %s" % slot
		elif stations.point(eye, toward) != slot:
			problem = "the aim at %s's mark points at \"%s\"" % [slot, stations.aim_point.pointed]
		elif hub.selected() != {"action": HubFitBay.ACTION_SLOT, "slot": slot}:
			problem = "the aim at %s's mark selects %s" % [slot, hub.selected()]
		if problem != "":
			break
	Stations._free(stations)
	return problem


func test_a_far_mark_stands_on_a_stalk_and_its_fitted_piece_stays_at_the_mount() -> String:
	var opened: Array = Mounts._at_the_bay()
	var hub: HubText = opened[0]
	var stations: HubStations = opened[1]
	var mounts: HubShipMounts = HubShipMounts.of(Mounts._room(stations))
	var look: Dictionary = ShipLook.load_file().mounts()
	var problem: String = ""
	for kind: String in GUN_KINDS:
		var slot: String = _far_slot(mounts, kind)
		var at: Vector3 = ShipLookMounts.point(look, kind, int(slot.get_slice("[", 1).to_int()))
		var item: String = _built_of(hub, kind)
		if item == "" or hub.model.fit(slot, item) != "":
			problem = "nothing of kind %s to fit in %s" % [kind, slot]
		elif not mounts.stalks.has(slot) or not mounts.stalks[slot].visible:
			problem = "%s's mark stands on no shown stalk" % slot
		elif mounts.marks[slot].position.distance_to(at) > float(look[ShipLookMounts.LIFT_MAX]) + 0.001:
			problem = "%s's mark is %.2f m from its mount" % [slot, mounts.marks[slot].position.distance_to(at)]
		if problem != "":
			break
		mounts.show_mounts(hub.ship_mounts())  # As the stations redraw it.
		if not mounts.pieces.has(slot) or not mounts.pieces[slot].visible:
			problem = "%s holds %s but shows no piece" % [slot, item]
		elif mounts.pieces[slot].position.distance_to(at) > 0.001:
			problem = "%s's fitted piece is at %s, its mount at %s" % [slot, mounts.pieces[slot].position, at]
			break
	Stations._free(stations)
	return problem


func test_fitting_through_a_far_mark_fits_as_the_bays_row_does() -> String:
	var problem: String = ""
	for kind: String in GUN_KINDS:
		var opened: Array = Mounts._at_the_bay()
		var hub: HubText = opened[0]
		var stations: HubStations = opened[1]
		var room: HubRoom = Mounts._room(stations)
		var mounts: HubShipMounts = HubShipMounts.of(room)
		var slot: String = _far_slot(mounts, kind)
		var item: String = _built_of(hub, kind)
		var eye: Vector3 = _bay_eye(room)
		var by_row: HubText = Bay._built_hub()
		var want: Dictionary = {"action": HubText.ACTION_FIT, "slot": slot, "id": item}
		var row_gave: String = Bay._fit(by_row, slot, want)
		if item == "" or row_gave != "":
			problem = "the bay's row could not fit %s in %s: \"%s\"" % [item, slot, row_gave]
		elif stations.point(eye, mounts.place(slot, room) - eye) != slot:
			problem = "the aim from the bay does not point at %s" % slot
		else:
			Stations._tap(stations, DevMenuModel.CONFIRM)
			if hub.fit_slot != slot:
				problem = "A on %s's mark chose \"%s\"" % [slot, hub.fit_slot]
			elif not Bay._select(hub, want) or hub.press() != "":
				problem = "%s's list does not fit %s: %s" % [slot, item, hub.lines()]
			elif hub.model.fitting.to_json() != by_row.model.fitting.to_json():
				problem = "the mark fitted %s, the bay's row %s" % [hub.model.fitting.to_json(), by_row.model.fitting.to_json()]
			elif hub.model.profile.to_json() != by_row.model.profile.to_json():
				problem = "fitting %s at the mark and at the row left different profiles" % slot
		Stations._free(stations)
		if problem != "":
			return problem
	return problem
