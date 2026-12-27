extends RefCounted

## Nothing of the cradle ship stands in front of the dialog over its pins
## (#2777, #3089, CRW-2, CRF-4, DEV-7): from the pilot's eye at the bay's place,
## with every pin picked and chosen in turn, no drawn piece of the ship, under
## every comfort preset's canopy, is between the dialog and the eye, whichever
## gun or part each slot holds. Every mark on the ship is still seen past the
## hull and the dialog, and the aim there picks it.
##
## The ship is judged triangle by triangle, as the room's pieces are in
## `test_hub_station_sight.gd`; a piece whose every corner is farther from the
## eye than the dialog cannot be in front of it and is passed over.

const SIGHT: GDScript = preload("res://tests/test_hub_station_sight.gd")
const PLACES_TEST: GDScript = preload("res://tests/test_hub_places.gd")
const STATIONS_TEST: GDScript = preload("res://tests/test_hub_stations.gd")
const PRESETS: Array[int] = [1, 2, 3, 4]
## Points of a mark's rim looked at, beside its middle.
const RIM: int = 8


## [room, stations, hop] with the bay in use and the pilot at its place.
static func _at_the_bay() -> Array:
	var opened: Array = PLACES_TEST._open_placed()
	var room: HubRoom = opened[0]
	var hop: HubHop = opened[2]
	hop.places.place_stations(room)
	STATIONS_TEST._use(opened[1], HubFitBay.STATION)
	hop.open_at(HubFitBay.STATION)
	(opened[1] as HubStations).advance(HubStations.SETTLE_SECONDS)
	return opened


## The triangles drawn by `node` and the shown nodes under it, in room space;
## `skip` and what hangs under it left out.
static func _drawn(node: Node, room: HubRoom, skip: Node = null) -> PackedVector3Array:
	var found: PackedVector3Array = PackedVector3Array()
	if node == skip or (node is Node3D and not (node as Node3D).visible):
		return found
	var drawn: MeshInstance3D = node as MeshInstance3D
	if drawn != null and drawn.mesh != null:
		found.append_array(HubScreenMeasure.in_space_of(drawn, room) * drawn.mesh.get_faces())
	for child: Node in node.get_children():
		found.append_array(_drawn(child, room, skip))
	return found


## Every item that can stand in a slot of `kind`: the tree's upgrades for it
## and, `stock`, what the ship carries there from the start.
static func _items(model: HubModel, kind: String, stock: String) -> Array[String]:
	var items: Array[String] = []
	if stock != "":
		items.append(stock)
	for upgrade: UpgradeDef in model.ordered_upgrades():
		if upgrade.kind == HubTextState.FITS[kind] and not items.has(upgrade.id):
			items.append(upgrade.id)
	return items


## "slot: item" to the triangles of that item drawn in that slot, for every
## slot and item, and "slot: mark" to its mark, grown as the selected one, and stalk.
static func _fitted(room: HubRoom, hub: HubText) -> Dictionary[String, PackedVector3Array]:
	var mounts: HubShipMounts = HubShipMounts.of(room)
	var mark_m: float = float(ShipLook.load_file().mounts()["mark_m"])
	var found: Dictionary[String, PackedVector3Array] = {}
	for mount: Dictionary in hub.ship_mounts()["mounts"]:
		var slot: String = mount["slot"]
		for item: String in _items(hub.model, mount["kind"], mount["item"]):
			var only: Dictionary = mount.duplicate()
			only.merge({"filled": true, "item": item}, true)
			mounts.show_mounts({"pointable": true, "marked": true, "mounts": [only] as Array[Dictionary]})
			found["%s: %s" % [slot, item]] = _drawn(mounts.pieces[slot], room)
		mounts.marks[slot].scale = Vector3.ONE * mark_m * 0.5 * HubShipMounts.SELECTED_GROW
		found["%s: mark" % slot] = _drawn(mounts.marks[slot], room)
		if mounts.stalks.has(slot):
			found["%s: mark" % slot].append_array(_drawn(mounts.stalks[slot], room))
	mounts.show_mounts(hub.ship_mounts())
	return found


## The corners of the screen and the card of station `id` in room space.
static func _sheets(stations: HubStations, room: HubRoom, id: String) -> Dictionary[String, PackedVector3Array]:
	var screen: HubStationScreen = stations.screen(id)
	var box: Vector2 = Vector2(HubRoomParts.SCREEN_SIZE_M.x, HubRoomParts.SCREEN_SIZE_M.y)
	return {SIGHT.SCREEN: SIGHT._corners(screen, room, Rect2(-box * 0.5, box)),
		SIGHT.CARD: SIGHT._corners(screen, room, HubStationTemplate.panel_rect(HubStationTemplate.load_file()))}


## The corners of the dialog's plate in room space.
static func _plate(stations: HubStations, room: HubRoom) -> PackedVector3Array:
	var lay: HubFitDialogLay = stations.dialog().lay
	var at: Transform3D = HubScreenMeasure.in_space_of(lay, room)
	var half: Vector2 = lay.size_m * 0.5
	var corners: PackedVector3Array = PackedVector3Array()
	for corner: Vector2 in [-half, Vector2(half.x, -half.y), half, Vector2(-half.x, half.y)]:
		corners.append(at * Vector3(corner.x, corner.y, 0.0))
	return corners


## The dialog's plate with each slot picked, and with it chosen, by "slot: picked" or "slot: chosen".
static func _plates(stations: HubStations, room: HubRoom) -> Dictionary[String, PackedVector3Array]:
	var hub: HubText = stations.hub as HubText
	var plates: Dictionary[String, PackedVector3Array] = {}
	for slot: Dictionary in hub.model.fit_slots():
		hub.point_mount(slot["slot"])
		stations.redraw()
		plates["%s: picked" % slot["slot"]] = _plate(stations, room)
		hub.press()
		stations.redraw()
		if hub.fit_slot == slot["slot"]:
			plates["%s: chosen" % slot["slot"]] = _plate(stations, room)
			hub.back()
	stations.redraw()
	return plates


## What of the ship stands before the dialog, each as "piece, slot: picked or
## chosen"; the piece named in `moved` is first put with its first corner at the
## point given.
static func _in_the_way(moved: Dictionary[String, Vector3] = {}) -> Array[String]:
	var opened: Array = _at_the_bay()
	var room: HubRoom = opened[0]
	var stations: HubStations = opened[1]
	var eye: Vector3 = (opened[2] as HubHop).eye().origin
	var pieces: Dictionary[String, PackedVector3Array] = _fitted(room, stations.hub as HubText)
	for number: int in PRESETS:  # Only the canopy differs between presets; what is fitted is the same.
		HubRoomShip.follow(room.ship(), ComfortPresetFiles.load_number(number).cockpit_file, HubRoom.LAYER_BIT)
		pieces["hull, preset %d" % number] = _drawn(room.ship(), room, HubShipMounts.of(room))
	var plates: Dictionary[String, PackedVector3Array] = _plates(stations, room)
	var found: Array[String] = []
	for id: String in pieces:
		if pieces[id].is_empty():
			found.append("%s draws nothing" % id)
			continue
		if moved.has(id):
			pieces[id] = Transform3D(Basis.IDENTITY, moved[id] - pieces[id][0]) * pieces[id]
		var near: float = _nearest(pieces[id], eye)
		for plate: String in plates:
			if not id.ends_with(": mark") and near < _farthest(plates[plate], eye) and SIGHT._crosses(pieces[id], eye, plates[plate]):
				found.append("%s, %s" % [id, plate])
	room.free()
	return found


## The least distance from `eye` that a triangle of `triangles` can have.
static func _nearest(triangles: PackedVector3Array, eye: Vector3) -> float:
	var least: float = INF
	for i: int in range(0, triangles.size(), 3):
		var reach: float = maxf(triangles[i].distance_to(triangles[i + 1]), triangles[i].distance_to(triangles[i + 2]))
		least = minf(least, eye.distance_to(triangles[i]) - reach)
	return least


static func _farthest(corners: PackedVector3Array, eye: Vector3) -> float:
	var most: float = 0.0
	for corner: Vector3 in corners:
		most = maxf(most, eye.distance_to(corner))
	return most


## Whether the straight line from `eye` to `at` meets the sheet `corners`.
static func _behind(eye: Vector3, at: Vector3, corners: PackedVector3Array) -> bool:
	return Geometry3D.segment_intersects_triangle(eye, at, corners[0], corners[1], corners[2]) != null \
		or Geometry3D.segment_intersects_triangle(eye, at, corners[0], corners[2], corners[3]) != null


func test_nothing_of_the_ship_is_in_front_of_the_dialog() -> String:
	var found: Array[String] = _in_the_way()
	return "" if found.is_empty() else "%d in the way: %s" % [found.size(), found.slice(0, 4)]


func test_a_gun_put_before_the_dialog_is_found() -> String:
	var opened: Array = _at_the_bay()
	var eye: Vector3 = (opened[2] as HubHop).eye().origin
	var plate: PackedVector3Array = _plates(opened[1], opened[0])["hull: picked"]
	(opened[0] as HubRoom).free()
	var gun: String = "primary[0]: pulse_cannon"
	var found: Array[String] = _in_the_way({gun: eye.lerp((plate[0] + plate[2]) * 0.5, 0.6)})
	return "" if found.has("%s, hull: picked" % gun) else "the gun before the dialog was not found: %s" % [found]


func test_every_mark_is_seen_past_the_hull_and_the_dialog_and_picked_from_the_place() -> String:
	var opened: Array = _at_the_bay()
	var room: HubRoom = opened[0]
	var stations: HubStations = opened[1]
	var eye: Vector3 = (opened[2] as HubHop).eye().origin
	var mounts: HubShipMounts = HubShipMounts.of(room)
	var to_ship: Transform3D = HubScreenMeasure.in_space_of(mounts, room).affine_inverse()
	var radius: float = float(ShipLook.load_file().mounts()["mark_m"]) * 0.5
	var plates: Dictionary[String, PackedVector3Array] = _plates(stations, room)
	var listed: Array = stations.hub.call("ship_mounts")["mounts"]
	var problem: String = "the bay lists no slots" if listed.is_empty() else ""
	for mount: Dictionary in listed:
		var slot: String = mount["slot"]
		if problem != "":
			break
		if not mounts.marks.has(slot) or not mounts.marks[slot].visible:
			problem = "%s shows no mark" % slot
			break
		var at: Vector3 = mounts.place(slot, room)
		if not ShipLookSight.seen(mounts.hull(), mounts.balls(), to_ship * eye, mounts.marks[slot].position, radius):
			problem = "the hull hides %s's mark" % slot
		elif mounts.pick(eye, at - eye, room) != slot:
			problem = "the aim at %s's mark picks \"%s\"" % [slot, mounts.pick(eye, at - eye, room)]
		var across: Basis = Basis.looking_at(at - eye)
		var rim_m: float = radius * to_ship.affine_inverse().basis.get_scale().x * HubShipMounts.SELECTED_GROW
		for i: int in RIM + 1:
			var off: Vector3 = Vector3.ZERO if i == RIM else Vector3(cos(TAU * i / RIM), sin(TAU * i / RIM), 0.0) * rim_m
			for plate: String in plates:
				if problem == "" and plate.ends_with(": picked") and _behind(eye, at + across * off, plates[plate]):
					problem = "the dialog of %s hides %s's mark" % [plate, slot]
	room.free()
	return problem


func test_a_mark_behind_a_sheet_is_found_and_one_beside_it_is_not() -> String:
	var sheet: PackedVector3Array = PackedVector3Array([Vector3(-0.5, -0.5, -1.0), Vector3(0.5, -0.5, -1.0),
		Vector3(0.5, 0.5, -1.0), Vector3(-0.5, 0.5, -1.0)])
	for case: Array in [[Vector3(0.4, -0.4, -2.0), true], [Vector3(-0.4, 0.4, -2.0), true],
			[Vector3(1.2, 0.0, -2.0), false], [Vector3(0.0, 0.0, -0.8), false]]:
		if _behind(Vector3.ZERO, case[0], sheet) != case[1]:
			return "a mark at %s is %s behind the sheet" % [case[0], "not found" if case[1] else "found"]
	return ""
