extends RefCounted

## The stations' pictures are built once, as the home base opens, and kept
## (#1537, PRF-1, CRW-2, CMF-8, ARC-3, MP-2): ten rounds of opening, stepping
## through and closing every station make no node, mesh, material or texture;
## the walk that builds them changes no profile or fitting and leaves the hub
## choosing a station; what is no longer shown is freed at a later opening;
## and the warm pieces show under the fade and hide after.

const Stations: GDScript = preload("res://tests/test_hub_stations.gd")
const ROUNDS: int = 10
const MAX_ROWS: int = 80


static func _hub() -> HubText:
	var hub: HubText = Stations._hub(Stations._rich_profile())
	hub.model.parts = HubPartInfo.load_shipped()
	hub.model.craft("ember_coil")
	return hub


## Steps down until the selection stops; returns the steps taken.
static func _down(stations: HubStations, hub: HubText) -> int:
	for step: int in MAX_ROWS:
		var line: int = hub.selected_line()
		Stations._tap(stations, DevMenuModel.DOWN)
		if hub.selected_line() == line:
			return step
	return MAX_ROWS


## Opens every station in turn, steps through its rows, looks behind the rows
## that only change the view (a slot's items, the Workbench's other face) and
## closes it.
static func _round(stations: HubStations, hub: HubText) -> void:
	for id: String in stations.ids:
		Stations._use(stations, id)
		_down(stations, hub)
		if hub.flips_pages():  # The Workbench's pages, there and back, as its stick flips them (#1771).
			for action: String in [DevMenuModel.RIGHT, DevMenuModel.LEFT]:
				for page: int in HubBenchPages.pages(hub.model).size() - 1:
					Stations._tap(stations, action)
		for step: int in MAX_ROWS:
			Stations._tap(stations, DevMenuModel.UP)
		if HubStationKeep.VIEW_ACTIONS.has(str(hub.selected().get("action", ""))):
			Stations._tap(stations, DevMenuModel.CONFIRM)
			_down(stations, hub)
		for step: int in 3:
			if stations.in_use != "":
				Stations._tap(stations, DevMenuModel.LEFT)
		stations.advance(HubStations.SETTLE_SECONDS)


func test_ten_rounds_of_every_station_make_nothing() -> String:
	var hub: HubText = _hub()
	var stations: HubStations = Stations._open(hub)
	var room: Node = stations.get_parent()
	var built: Dictionary = HubCensus.take(room)
	var views: int = stations._views.size()
	var result: String = ""
	# The Workbench, the Fitting Bay and the Crew Quarters; the Logbook's console draws nothing (#1827).
	if views < 3 or stations.keep.drawn < stations.ids.size():
		result = "opening drew %d station drawings in %d walked rows" % [views, stations.keep.drawn]
	for turn: int in ROUNDS:
		if result != "":
			break
		_round(stations, hub)
		var made: Dictionary[String, int] = HubCensus.made(built, HubCensus.take(room))
		if HubCensus.total(made) > 0:
			result = "round %d made %s after the base was built" % [turn + 1, made]
	Stations._free(stations)
	return result


func test_the_census_sees_what_is_made_and_remade() -> String:
	var room: Node3D = Node3D.new()
	var kept: MeshInstance3D = HubFlat.box(Vector3.ZERO, Vector3.ONE, Color.RED, 1)
	room.add_child(kept)
	var before: Dictionary = HubCensus.take(room)
	var same: Dictionary[String, int] = HubCensus.made(before, HubCensus.take(room))
	room.remove_child(kept)
	kept.free()
	var again: MeshInstance3D = HubFlat.box(Vector3.ZERO, Vector3.ONE, Color.RED, 1)  # The shared mesh and material.
	room.add_child(again)
	var remade: Dictionary[String, int] = HubCensus.made(before, HubCensus.take(room))
	var sheet: MeshInstance3D = HubWarm._sheet("Sheet", QuadMesh.new(), true, Color.RED, 1)
	room.add_child(sheet)
	var added: Dictionary[String, int] = HubCensus.made(before, HubCensus.take(room))
	room.free()
	if HubCensus.total(same) != 0:
		return "nothing changed, yet the census counts %s" % same
	if remade[HubCensus.PIECES] != 1 or remade[HubCensus.MESHES] != 0 or remade[HubCensus.MATERIALS] != 0:
		return "a bar freed and made again counts as %s" % remade
	if added[HubCensus.PIECES] != 2 or added[HubCensus.MESHES] != 1 or added[HubCensus.MATERIALS] != 1:
		return "a new sheet with its own mesh and material counts as %s" % added
	return ""


func test_opening_changes_no_profile_or_fitting_and_ends_choosing() -> String:
	if HubStationKeep.VIEW_ACTIONS != [HubFitBay.ACTION_SLOT, HubText.ACTION_FACE]:
		return "the walk presses %s; the hub text's view-only actions are %s and %s" % [HubStationKeep.VIEW_ACTIONS,
			HubFitBay.ACTION_SLOT, HubText.ACTION_FACE]
	var hub: HubText = _hub()
	var profile: String = hub.model.profile.to_json()
	var fitting: String = hub.model.fitting.to_json()
	var stations: HubStations = Stations._open(hub)
	var result: String = ""
	if hub.model.profile.to_json() != profile or hub.model.fitting.to_json() != fitting:
		result = "opening the stations changed the profile or the fitting"
	elif stations.in_use != "" or hub.station != "" or hub.fit_slot != "" or hub.face != HubLocker.TREE \
			or stations.highlighted != 0:
		result = "after opening the hub is in \"%s\" (text \"%s\", slot \"%s\", face %s)" % [stations.in_use, hub.station,
			hub.fit_slot, hub.face]
	elif not hub.launched.is_empty() or not hub.resumed.is_empty():
		result = "opening launched or resumed a run"
	Stations._free(stations)
	return result


func test_a_later_opening_makes_nothing_new_and_frees_what_is_no_longer_shown() -> String:
	var hub: HubText = _hub()
	hub.model.profile.crew.append({Profile.CREW_ID: "crew-0", Profile.CREW_ROLE: "shield_tech"})
	var stations: HubStations = Stations._open(hub)
	var room: Node = stations.get_parent()
	var built: Dictionary = HubCensus.take(room)
	stations.close()
	stations.open(hub)
	var made: Dictionary[String, int] = HubCensus.made(built, HubCensus.take(room))
	var result: String = ""
	if HubCensus.total(made) > 0 or stations.keep.forgotten != 0:
		result = "opening again on the same profile made %s and freed %d" % [made, stations.keep.forgotten]
	# The Crew Quarters' figure changes (the Logbook's console draws nothing since #1827).
	hub.model.profile.crew.append({Profile.CREW_ID: "crew-1", Profile.CREW_ROLE: "shield_tech"})
	hub.move(0)
	stations.close()
	stations.open(hub)
	var kept: int = stations.board_view(HubBoard.CREW_STATION).kept_count()
	stations.close()
	stations.open(hub)
	stations.close()
	stations.open(hub)
	if result == "" and stations.keep.forgotten != 0:
		result = "a third opening on the same figures still freed %d pieces" % stations.keep.forgotten
	if result == "" and stations.board_view(HubBoard.CREW_STATION).kept_count() >= kept:
		result = "the old crew figures are still kept: %d pieces, %d before" % [
			stations.board_view(HubBoard.CREW_STATION).kept_count(), kept]
	Stations._free(stations)
	return result


func test_the_warm_pieces_show_under_the_fade_and_hide_after() -> String:
	var hub: HubText = _hub()
	var stations: HubStations = Stations._open(hub)
	var warm: HubWarm = stations.keep.warm
	var seconds: float = HubScreenLook.load_file()["warm_seconds"]
	var result: String = ""
	if not warm.visible or warm.get_parent() != stations.screen("craft") or warm.position.z >= 0.0:
		result = "the warm pieces are not shown behind the face of the screen the pilot arrives at"
	elif seconds < HubLaunch.new().fade.fade_in_seconds:
		result = "the warm pieces hide after %.2f s, before the arrival fade is clear" % seconds
	else:
		var kinds: Dictionary = {}
		for found: Node in warm.find_children("*", "MeshInstance3D", true, false):
			kinds[(found as MeshInstance3D).mesh.get_class()] = true
		for wanted: String in ["BoxMesh", "QuadMesh", "CylinderMesh", "TorusMesh", "PrismMesh", "ArrayMesh"]:
			if not kinds.has(wanted):
				result = "the warm pieces have no %s" % wanted
		var sizes: Array[int] = []
		for found: Node in warm.find_children("*", "Label3D", true, false):
			sizes.append((found as Label3D).font_size)
		var look: Dictionary = HubScreenLook.load_file()
		for key: String in ["title_font_size", "open_title_font_size", "row_font_size"]:
			if not sizes.has(int(look[key])):
				result = "no warm words at %s" % key
	stations.advance(seconds * 0.5)
	if result == "" and not warm.visible:
		result = "the warm pieces hid half way through their time"
	stations.advance(seconds)
	if result == "" and warm.visible:
		result = "the warm pieces still show after their time"
	stations.close()
	stations.open(hub)
	if result == "" and not warm.visible:
		result = "the warm pieces do not show again when the base opens again"
	Stations._free(stations)
	return result


func test_kept_pieces_are_handed_out_again_and_hidden_when_unused() -> String:
	var parent: Node3D = Node3D.new()
	var kept: HubKept = HubKept.new()
	kept.begin()
	var result: String = "" if kept.take("a") == null else "an empty store handed out a piece"
	var first: Node3D = kept.keep("a", Node3D.new())
	var second: Node3D = kept.keep("a", Node3D.new())
	var other: Node3D = kept.keep("b", Node3D.new())
	for piece: Node3D in [first, second, other]:
		parent.add_child(piece)
	kept.end()
	kept.begin()
	if result == "" and (kept.take("a") != first or kept.take("b") != other):
		result = "the kept pieces did not come back in order"
	kept.end()
	if result == "" and (not first.visible or second.visible or not other.visible or kept.made != 3 or kept.count() != 3):
		result = "after a drawing that used one \"a\": shown %s %s %s, made %d" % [first.visible, second.visible,
			other.visible, kept.made]
	kept.forget_unseen()  # Starts a new watch; "a" and "b" were both asked for.
	kept.begin()
	kept.take("a")
	kept.end()
	var freed: int = kept.forget_unseen()
	if result == "" and (freed != 1 or kept.count() != 2 or is_instance_valid(other)):
		result = "forgetting the unused key freed %d and kept %d" % [freed, kept.count()]
	parent.free()
	return result
