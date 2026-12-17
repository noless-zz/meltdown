extends RefCounted

## The middle slots on the cradle ship (#2532, CRF-4, CRF-5, CRW-2, DEV-7):
## the owner saw no sign of armour, shield and the other middle parts on the
## model. Every slot the Fitting Bay lists has a mount in the ship look's
## data (ARC-4), each non-gun mark can be pointed at from the bay's eye as the
## guns' can (#2531), and fitting a different item there changes the piece
## drawn, while the drawing writes no fitting or profile (MP-2, ARC-3).

const Stations: GDScript = preload("res://tests/test_hub_stations.gd")
const Bay: GDScript = preload("res://tests/test_hub_fit_bay.gd")
const Mounts: GDScript = preload("res://tests/test_hub_ship_mounts.gd")
const FarSide: GDScript = preload("res://tests/test_hub_ship_mounts_far_side.gd")
const GUN_KINDS: Array[String] = ["primary", "secondary"]


## The slots the bay lists that are not guns.
static func _middle_slots(hub: HubText) -> Array[Dictionary]:
	var slots: Array[Dictionary] = []
	for slot: Dictionary in hub.model.fit_slots():
		if not GUN_KINDS.has(slot["kind"]):
			slots.append(slot)
	return slots


## Every upgrade the tree has whose slot kind is `kind`, in the tree's order.
static func _items_of(hub: HubText, kind: String) -> Array[String]:
	var ids: Array[String] = []
	for upgrade: UpgradeDef in hub.model.ordered_upgrades():
		if upgrade.kind == HubTextState.FITS[kind]:
			ids.append(upgrade.id)
	return ids


func test_every_slot_the_bay_lists_has_a_mount_in_the_ship_look() -> String:
	var hub: HubText = Bay._built_hub()
	var mounts: Dictionary = ShipLook.load_file().mounts()
	for slot: Dictionary in hub.model.fit_slots():
		if ShipLookMounts.point(mounts, slot["kind"], int(slot["index"])) == null:
			return "the bay's %s has no mount in the ship look" % slot["slot"]
		if not HubFitMounts.KINDS.has(slot["kind"]):
			return "the bay's %s is not drawn as a mount" % slot["slot"]
	if ShipLookMounts.PARTS != Fitting.PART_KEYS:
		return "the look's part kinds %s, the fitting's %s" % [ShipLookMounts.PARTS, Fitting.PART_KEYS]
	return ""


func test_every_middle_mark_is_seen_and_picked_from_the_bay() -> String:
	var opened: Array = Mounts._at_the_bay()
	var hub: HubText = opened[0]
	var stations: HubStations = opened[1]
	var room: HubRoom = Mounts._room(stations)
	var mounts: HubShipMounts = HubShipMounts.of(room)
	var problem: String = "the ship has no mounts or the room no bay" if mounts == null or mounts.bay_eye == null else ""
	var eye: Vector3 = FarSide._bay_eye(room)
	var to_ship: Transform3D = HubScreenMeasure.in_space_of(mounts, room).affine_inverse() if problem == "" else Transform3D()
	var radius: float = float(ShipLook.load_file().mounts()["mark_m"]) * 0.5
	for slot: Dictionary in _middle_slots(hub):
		if problem != "":
			break
		var slot_name: String = slot["slot"]
		if not mounts.marks.has(slot_name) or not mounts.marks[slot_name].visible:
			problem = "%s shows no mark at the bay" % slot_name
		elif not ShipLookSight.seen(mounts.hull(), mounts.balls(), to_ship * eye, mounts.marks[slot_name].position, radius):
			problem = "the hull hides %s's mark from the bay's eye" % slot_name
		elif stations.point(eye, mounts.place(slot_name, room) - eye) != slot_name:
			problem = "the aim at %s's mark points at \"%s\"" % [slot_name, stations.aim_point.pointed]
		elif hub.selected() != {"action": HubFitBay.ACTION_SLOT, "slot": slot_name}:
			problem = "the aim at %s's mark selects %s" % [slot_name, hub.selected()]
	Stations._free(stations)
	return problem


## Each armour, shield, engine and module the tree has its own piece, and no
## two items of one slot kind draw alike, so any change of item shows.
func test_every_middle_item_has_its_own_piece() -> String:
	var hub: HubText = Bay._built_hub()
	var mounts: Dictionary = ShipLook.load_file().mounts()
	for kind: String in [ShipLookMounts.UTILITY] + ShipLookMounts.PARTS:
		var items: Array[String] = _items_of(hub, kind)
		if items.size() < 2:
			return "the tree has %d items for %s" % [items.size(), kind]
		var seen: Dictionary = {}
		for id: String in items:
			if not (mounts["kinds"][kind][ShipLookMounts.ITEMS] as Dictionary).has(id):
				return "%s has no piece of its own in the look's %s items" % [id, kind]
			var piece: Dictionary = ShipLookMounts.fitted_piece(mounts, kind, 0, id)
			var key: String = str([piece["shape"], piece["size"], piece["turn"], piece["material"]])
			if seen.has(key):
				return "%s draws as %s does" % [id, seen[key]]
			seen[key] = id
	return ""


func test_fitting_a_different_item_changes_the_piece_drawn() -> String:
	var opened: Array = Mounts._at_the_bay()
	var hub: HubText = opened[0]
	var stations: HubStations = opened[1]
	var mounts: HubShipMounts = HubShipMounts.of(Mounts._room(stations))
	var problem: String = ""
	for kind: String in ShipLookMounts.PARTS:
		var items: Array[String] = []
		for id: String in hub.model.crafted():
			if hub.model.tree.get_upgrade(id).kind == HubTextState.FITS[kind]:
				items.append(id)
		if items.size() < 2:
			problem = "the profile built %d items for %s" % [items.size(), kind]
			break
		var drawn: Array = []
		for id: String in items.slice(0, 2):
			var fit_problem: String = hub.model.fit(kind, id)
			var before: String = hub.model.fitting.to_json() + hub.model.profile.to_json()
			mounts.show_mounts(hub.ship_mounts())  # As the stations redraw it.
			if fit_problem != "" or not mounts.pieces.has(kind) or not mounts.pieces[kind].visible:
				problem = "%s holds %s (%s) but shows no piece" % [kind, id, fit_problem]
			elif hub.model.fitting.to_json() + hub.model.profile.to_json() != before:
				problem = "drawing %s changed the fitting or profile" % kind
			if problem != "":
				break
			var piece: MeshInstance3D = mounts.pieces[kind]
			drawn.append([piece, piece.mesh, piece.transform, piece.material_override])
		if problem == "" and drawn[0][0] != drawn[1][0]:
			problem = "%s's piece was made again, not reshaped" % kind
		elif problem == "" and drawn[0].slice(1) == drawn[1].slice(1):
			problem = "%s draws %s and %s alike" % [kind, items[0], items[1]]
		if problem != "":
			break
	Stations._free(stations)
	return problem
