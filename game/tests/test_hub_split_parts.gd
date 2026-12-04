extends RefCounted

## The parts split from `HubText`, `HubTreeView` and `BaseStationFrames` to keep
## those files under the size limit (#1818, ARC-3, DEV-1): each part gives what
## the code it came from gave. The hub's own tests (`test_hub_text.gd`,
## `test_hub_tree_view.gd`, `test_m6_base_station_frames_step.gd`) cover the
## behaviour through the files that delegate to them.

const Stations: GDScript = preload("res://tests/test_hub_stations.gd")


func test_the_rows_part_lists_what_the_text_lists() -> String:
	var hub: HubText = Stations._hub(Stations._rich_profile())
	hub.choose_station(HubCraftTree.STATION)
	var rows: Array[Dictionary] = HubTextRows.listed(hub)
	if rows != hub.rows() or rows.is_empty():
		return "HubTextRows.listed gave %d rows, the text %d" % [rows.size(), hub.rows().size()]
	var picked: Array[int] = HubTextRows.selectable([{"selectable": false}, {"selectable": true}, {"selectable": true}])
	if picked != [1, 2]:
		return "selectable rows %s, wanted [1, 2]" % [picked]
	if HubTextRows.scrolled_top(hub) != hub.first_shown():
		return "the rows part scrolls to %d, the text shows from %d" % [HubTextRows.scrolled_top(hub), hub.first_shown()]
	return ""


func test_the_aim_part_draws_what_the_text_draws() -> String:
	var hub: HubText = Stations._hub(Stations._rich_profile())
	hub.model.parts = HubPartInfo.load_shipped()
	for station: String in ["", HubCraftTree.STATION, HubFitBay.STATION]:
		hub.choose_station(station)
		if HubTextAim.drawing(hub) != hub.drawing():
			return "the aim part's drawing differs from the text's at station '%s'" % station
	hub.choose_station("")
	if HubTextAim.slot_at(hub, Vector2.ZERO) != "" or HubTextAim.point_item(hub, "anything") != "":
		return "the pages, which draw nothing, picked something under the aim"
	return ""


func test_the_ray_meets_the_face_only_ahead() -> String:
	var room: Node3D = Node3D.new()
	var face: Node3D = Node3D.new()
	face.position = Vector3(0.0, 0.0, -2.0)
	room.add_child(face)
	var result: String = ""
	var hit: Variant = HubTreeRay.meet(face, Vector3(0.5, 0.25, 0.0), Vector3.FORWARD, room)
	if hit == null or not (hit as Vector3).is_equal_approx(Vector3(0.5, 0.25, 0.0)):
		result = "a ray straight at the face met it at %s" % [hit]
	elif HubTreeRay.meet(face, Vector3.ZERO, Vector3.BACK, room) != null:
		result = "a ray away from the face met it"
	elif HubTreeRay.meet(face, Vector3.ZERO, Vector3.RIGHT, room) != null:
		result = "a ray along the face met it"
	room.free()
	return result


func test_the_cue_counts_only_component_icons() -> String:
	var ring: Dictionary = HubTreeView._ring(Color.WHITE, 1.0)
	var spent: HubIcon = HubIcon.new(ring, 0.02, 1)
	spent.set_meta(&"icon", {"group": "component", "id": "scrap_alloy"})
	var other: HubIcon = HubIcon.new(ring, 0.02, 1)
	other.set_meta(&"icon", {"group": "upgrade", "id": "ember_coil"})
	var found: Array[Dictionary] = HubCraftCue.component_icons([spent, other])
	var result: String = ""
	if found.size() != 1 or (found[0]["icon"] as Dictionary)["id"] != "scrap_alloy" or found[0]["size"] != spent.size_m:
		result = "component icons found: %s" % [found]
	spent.free()
	other.free()
	return result


func test_the_press_part_steps_down_and_builds_only_at_the_workbench() -> String:
	var hub: HubText = Stations._hub(Stations._rich_profile())
	if BaseStationPress.step_stick(hub) != AcceptanceCraftAndFitCheck.STICK_DOWN:
		return "a step on the pages does not press the stick down"
	if BaseStationPress.buildable(hub, HubFitBay.STATION) != "":
		return "an upgrade was buildable away from the Workbench"
	return ""
