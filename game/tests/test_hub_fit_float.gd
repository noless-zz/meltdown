extends RefCounted

## What fits the pin chosen, floating at it on the cradle ship (#3039, CRF-4,
## CRW-2, PLT-5, ARC-3, MP-2), through the real `HubStations` and `HubRoom`: at
## every pin each choice shows as a model in front of the ship, clear of the card,
## of the hull and of the other choices, the aim from the bay's place picks it,
## and A fits it; the other pins are gone meanwhile. What the choices are is
## `test_hub_fit_options.gd`'s.

const Stations: GDScript = preload("res://tests/test_hub_stations.gd")
const Sight: GDScript = preload("res://tests/test_hub_fit_bay_sight.gd")
const Bay: GDScript = preload("res://tests/test_hub_fit_bay.gd")
const View: GDScript = preload("res://tests/test_hub_fitting_view.gd")


## Chooses the pin of `slot` with the bay in use; false when it was not.
static func _choose(stations: HubStations, slot: String) -> bool:
	stations.hub.call("point_mount", slot)
	Stations._tap(stations, DevMenuModel.CONFIRM)
	return str(stations.hub.get("fit_slot")) == slot


## The bay's eye in the room's space.
static func _eye(stations: HubStations) -> Vector3:
	var mounts: HubShipMounts = HubShipMounts.of(stations.room())
	return HubScreenMeasure.in_space_of(mounts, stations.room()) * (mounts.bay_eye as Vector3)


func test_at_every_pin_each_choice_is_seen_and_picked_from_the_bays_place() -> String:
	var opened: Array = Sight._at_the_bay()  # The card where the places put it, fully forward.
	var room: HubRoom = opened[0]
	var stations: HubStations = opened[1]
	var hub: HubText = stations.hub as HubText
	Bay._build_all(hub)
	hub.move(0)
	stations.redraw()
	var mounts: HubShipMounts = HubShipMounts.of(room)
	var to_ship: Transform3D = HubScreenMeasure.in_space_of(mounts, room).affine_inverse()
	var eye: Vector3 = _eye(stations)
	var problem: String = ""
	for slot: Dictionary in hub.model.fit_slots():
		if problem == "" and not _choose(stations, slot["slot"]):
			problem = "%s was not chosen" % slot["slot"]
		if problem != "":
			break
		var choices: HubFitFloat = HubFitFloat.of(room)
		if choices.spots.size() != (hub.fit_options()["options"] as Array).size() or choices.spots.is_empty():
			problem = "%s floats %s for %s" % [slot["slot"], choices.spots.keys(), hub.fit_options()["options"]]
		var sheets: Dictionary[String, PackedVector3Array] = Sight._sheets(stations, room)
		for key: String in choices.spots:
			var at: Vector3 = choices.at(key, room)
			var named: String = "%s at %s" % [key, slot["slot"]]
			if problem != "":
				break
			if not choices.spots[key].visible or eye.distance_to(at) > HubFitFloat.AHEAD_M + 0.01 or eye.distance_to(at) < 0.95:
				problem = "%s floats %.2f m from the eye" % [named, eye.distance_to(at)]
			elif not ShipLookSight.seen(mounts.hull(), mounts.balls(), to_ship * eye, to_ship * at,
					HubFitFloat.SIZE_M * 0.5 * to_ship.basis.get_scale().x):
				problem = "the hull hides %s" % named
			elif choices.pick(eye, at - eye, room) != key:
				problem = "the aim at %s picks \"%s\"" % [named, choices.pick(eye, at - eye, room)]
			for sheet: String in sheets:
				for down: float in [-HubFitFloat.SIZE_M * 0.5, 0.0, HubFitFloat.NAME_DROP_M + 0.02]:
					if problem == "" and Sight._behind(eye, eye + (at + Vector3.DOWN * down - eye) * 4.0, sheets[sheet]):
						problem = "%s and its name are over the %s" % [named, sheet]
			for other: String in choices.spots:
				if problem == "" and other != key and choices.at(other, room).distance_to(at) < HubFitFloat.SIZE_M * 1.1:
					problem = "%s touches %s" % [named, other]
		hub.back()
		stations.redraw()
	room.free()
	return problem


func test_only_the_chosen_pin_stays_while_its_choices_float() -> String:
	var opened: Array = View._on_the_bay()
	var stations: HubStations = opened[1]
	var mounts: HubShipMounts = HubShipMounts.of(stations.room())
	var problem: String = "" if _choose(stations, "secondary[1]") else "secondary[1] was not chosen"
	for slot: String in mounts.marks:
		if problem == "" and mounts.marks[slot].visible != (slot == "secondary[1]"):
			problem = "with secondary[1] chosen %s's pin shows: %s" % [slot, mounts.marks[slot].visible]
	Stations._tap(stations, HubStickRepeat.LEAVE)
	if problem == "" and (HubFitFloat.of(stations.room()).visible or not mounts.marks["engine"].visible):
		problem = "back at the pins the choices still float or the pins are gone"
	Stations._free(stations)
	return problem


func test_pointing_at_a_choice_rings_and_names_it_and_a_puts_it_on_the_ship() -> String:
	var opened: Array = View._on_the_bay()
	var hub: HubText = opened[0]
	var stations: HubStations = opened[1]
	var room: HubRoom = stations.room()
	var problem: String = "" if _choose(stations, "primary[1]") else "primary[1] was not chosen"
	var choices: HubFitFloat = HubFitFloat.of(room)
	var key: String = choices.spots.keys()[-1]
	var eye: Vector3 = _eye(stations)
	if problem == "" and stations.point(eye, choices.at(key, room) - eye) != key:
		problem = "the aim at %s is on \"%s\"" % [key, stations.aim_point.pointed]
	elif problem == "" and (choices.selected != key or choices.name_shown() != hub.model.tree.get_upgrade(key).display_name):
		problem = "\"%s\" is ringed and named \"%s\"" % [choices.selected, choices.name_shown()]
	elif problem == "" and stations.point(eye, Vector3.UP) != "":
		problem = "the aim at the ceiling is on \"%s\"" % stations.aim_point.pointed
	Stations._tap(stations, DevMenuModel.CONFIRM)
	var mounts: HubShipMounts = HubShipMounts.of(room)
	if problem == "" and (hub.model.fitting.primary[1] != key or mounts.piece_items.get("primary[1]", "") != key):
		problem = "A left %s, the ship shows %s" % [hub.model.fitting.primary, mounts.piece_items]
	Stations._free(stations)
	return problem


## Rows stand over a pin below the eye and under one above it, never lower than the card allows.
func test_the_rows_keep_off_the_pin_and_over_the_card() -> String:
	for pitch: float in [-18.0, -6.0, 1.0, 12.0]:
		var pin: Vector3 = Basis(Vector3.RIGHT, deg_to_rad(pitch)) * Vector3(0.0, 0.0, -2.5)
		var seen: Array[float] = []
		for index: int in 8:
			var at: Vector3 = HubFitFloat.place(index, 8, Vector3.ZERO, pin, 1.0).origin
			seen.append(rad_to_deg(asin(at.normalized().y)))
			if absf(at.length() - HubFitFloat.AHEAD_M) > 0.001:
				return "choice %d stands %.2f m away" % [index, at.length()]
		if not is_equal_approx(snappedf(seen[0] - seen[4], 0.01), HubFitFloat.STEP_DEG.y):
			return "for a pin at %.0f degrees the rows stand at %.1f and %.1f" % [pitch, seen[0], seen[4]]
		if seen[4] < HubFitFloat.LOWEST_DEG - 0.01 or absf(seen[4] - pitch) < 5.0 and absf(seen[0] - pitch) < 5.0:
			return "for a pin at %.0f degrees the rows stand at %.1f and %.1f" % [pitch, seen[0], seen[4]]
	return ""
