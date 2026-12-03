extends RefCounted

## The Workbench's stick and pointer (#1771, playtest of 3 Dec, CRW-2, CRF-3,
## PLT-5, ARC-3): the right stick's left and right flip between its pages (the
## tree's branches, then the Parts Locker), its up and down select nothing,
## only the aim selects, and A confirms what it selected; a stick push between
## pointing and pressing changes nothing. Driven through the stations' input
## path: `HubStations.update` with the analog stick (`HubStickRepeat`) and
## `HubStationSelect`. Choosing a station with the stick is unchanged.

const Stations: GDScript = preload("res://tests/test_hub_stations.gd")
const RIGHT_PUSH: Vector2 = Vector2(1.0, 0.0)
const LEFT_PUSH: Vector2 = Vector2(-1.0, 0.0)


## The rich profile at the Workbench: [hub, stations].
static func _at_the_bench() -> Array:
	var hub: HubText = Stations._hub(Stations._rich_profile())
	hub.model.parts = HubPartInfo.load_shipped()
	var stations: HubStations = Stations._open(hub)
	Stations._use(stations, HubCraftTree.STATION)
	stations.advance(HubStations.SETTLE_SECONDS)  # The screen at rest, so a still hand stays on its node.
	return [hub, stations]


## One push of the analog stick to `stick` and its release, as the aiming hand gives it.
static func _push(stations: HubStations, stick: Vector2) -> Dictionary:
	var result: Dictionary = stations.update({HubStickRepeat.STICK_KEY: stick})
	stations.update({HubStickRepeat.STICK_KEY: Vector2.ZERO})
	return result


static func _branches(hub: HubText) -> Array[String]:
	var out: Array[String] = []
	for id: String in HubCraftTree.order(hub.model):
		var branch: String = hub.model.tree.get_upgrade(id).branch
		if not out.has(branch):
			out.append(branch)
	return out


func test_the_pages_are_the_branches_then_the_lockers_lines() -> String:
	var hub: HubText = Stations._hub(Stations._rich_profile())
	hub.model.parts = HubPartInfo.load_shipped()
	var pages: Array[Dictionary] = HubBenchPages.pages(hub.model)
	var branches: Array[String] = _branches(hub)
	var columns: int = hub.model.config.locker.tile_columns
	var lines: int = ceili(float(HubLocker.kinds(hub.model).size()) / float(columns))
	if pages.size() != branches.size() + lines:
		return "%d pages for %d branches and %d Locker lines" % [pages.size(), branches.size(), lines]
	for i: int in branches.size():
		var first: String = str(pages[i]["first"])
		if pages[i]["face"] != HubLocker.TREE or hub.model.tree.get_upgrade(first).branch != branches[i]:
			return "page %d is %s, expected the %s branch" % [i, pages[i], branches[i]]
	if pages[branches.size()]["face"] != HubLocker.LOCKER \
			or pages[branches.size()]["first"] != HubLocker.ITEM_PREFIX + str(HubLocker.kinds(hub.model)[0]["id"]):
		return "the page after the branches is %s, not the Locker's first line" % [pages[branches.size()]]
	return ""


func test_every_node_is_drawn_on_its_branchs_page() -> String:
	var opened: Array = _at_the_bench()
	var hub: HubText = opened[0]
	var stations: HubStations = opened[1]
	var problem: String = ""
	for page: Dictionary in HubBenchPages.pages(hub.model):
		if page["face"] != HubLocker.TREE:
			continue
		HubBenchPages.turn_to(hub, page)
		var drawn: Array = (hub.drawing()["nodes"] as Array).map(func(node: Dictionary) -> String: return node["id"])
		for id: String in HubCraftTree.order(hub.model):
			if hub.model.tree.get_upgrade(id).branch == page["branch"] and not drawn.has(id):
				problem = "the %s page does not draw %s" % [page["branch"], id]
				break
		if problem != "":
			break
	Stations._free(stations)
	return problem


func test_stick_right_and_left_flip_pages_and_up_and_down_select_nothing() -> String:
	var opened: Array = _at_the_bench()
	var hub: HubText = opened[0]
	var stations: HubStations = opened[1]
	var pages: Array[Dictionary] = HubBenchPages.pages(hub.model)
	var problem: String = ""
	if hub.page_shown() != 0 or HubBoard.item_of(hub.selected_row()) != pages[0]["first"]:
		problem = "the Workbench opened on page %d (%s), not the first branch" % [hub.page_shown(), hub.selected_row()]
	for i: int in range(1, pages.size() + 1):  # One past the last: it stays there.
		if problem != "":
			break
		_push(stations, RIGHT_PUSH)
		var want: int = mini(i, pages.size() - 1)
		if hub.page_shown() != want or HubBoard.item_of(hub.selected_row()) != pages[want]["first"]:
			problem = "stick right %d showed page %d on %s" % [i, hub.page_shown(), HubBoard.item_of(hub.selected_row())]
	if problem == "" and hub.face != HubLocker.LOCKER:
		problem = "the last page is not the Parts Locker"
	var line: int = hub.selected_line()
	for stick: Vector2 in [Vector2(0.0, 1.0), Vector2(0.0, -1.0), Vector2(0.0, -1.0)]:
		_push(stations, stick)
		if problem == "" and hub.selected_line() != line:
			problem = "stick %s moved the selection on the Locker" % stick
	for i: int in range(pages.size() - 2, -1, -1):
		if problem != "":
			break
		_push(stations, LEFT_PUSH)
		if hub.page_shown() != i or stations.in_use != HubCraftTree.STATION:
			problem = "stick left back to page %d showed page %d" % [i, hub.page_shown()]
	if problem == "":
		_push(stations, LEFT_PUSH)
		if stations.in_use != "" or stations.highlighted_id() != HubCraftTree.STATION:
			problem = "stick left on the first page did not go back to choosing on the Workbench"
	Stations._free(stations)
	return problem


func test_only_the_pointer_selects_and_a_confirms_what_it_points_at() -> String:
	var opened: Array = _at_the_bench()
	var hub: HubText = opened[0]
	var stations: HubStations = opened[1]
	var ready: String = ""
	for id: String in HubCraftTree.order(hub.model):
		if HubCraftTree.state(hub.model, id) == HubCraftTree.READY and id != HubBoard.item_of(hub.selected_row()):
			ready = id
	var problem: String = "the rich profile can build nothing away from the first row" if ready == "" else ""
	for stick: Vector2 in [Vector2(0.0, -1.0), Vector2(0.0, -1.0), Vector2(0.0, 1.0)]:
		var before: String = HubBoard.item_of(hub.selected_row())
		_push(stations, stick)
		if problem == "" and HubBoard.item_of(hub.selected_row()) != before:
			problem = "stick %s selected %s" % [stick, HubBoard.item_of(hub.selected_row())]
	if problem == "" and not HubStationSelect.point_at(stations, ready):
		problem = "pointing at %s selected %s" % [ready, HubBoard.item_of(hub.selected_row())]
	if problem == "":
		var pressed: Dictionary = Stations._tap(stations, DevMenuModel.CONFIRM)
		if pressed.get("pressed", {}) != {"action": HubText.ACTION_CRAFT, "id": ready} \
				or not hub.model.profile.crafted.has(ready):
			problem = "A after pointing at %s pressed %s" % [ready, pressed]
	Stations._free(stations)
	return problem


func test_a_stick_push_between_pointing_and_pressing_keeps_the_item() -> String:
	var opened: Array = _at_the_bench()
	var hub: HubText = opened[0]
	var stations: HubStations = opened[1]
	var order: Array[String] = HubCraftTree.order(hub.model)
	var aimed: String = order[1]
	var problem: String = "" if HubStationSelect.point_at(stations, aimed) else "pointing never selected %s" % aimed
	var ray: Array[Vector3] = HubStationSelect.aim_for(stations, aimed)
	# Pushes a thumb makes reaching for A: up, down, a slight diagonal and a held one.
	var pushes: Array[Vector2] = [Vector2(0.0, 1.0), Vector2(0.0, -1.0), Vector2(0.3, -0.9), Vector2(-0.4, 0.8)]
	for stick: Vector2 in pushes:
		if problem != "":
			break
		stations.update({HubStickRepeat.STICK_KEY: stick})
		stations.point(ray[0], ray[1])  # The hand still on the node while the thumb moves.
		stations.advance(1.0)  # Held past the repeat delay.
		stations.update({HubStickRepeat.STICK_KEY: stick})
		stations.update({HubStickRepeat.STICK_KEY: Vector2.ZERO})
		if HubBoard.item_of(hub.selected_row()) != aimed:
			problem = "stick %s between pointing and pressing moved the selection to %s" % [
				stick, HubBoard.item_of(hub.selected_row())]
	if problem == "":
		var pressed: Dictionary = Stations._tap(stations, DevMenuModel.CONFIRM)
		if str((pressed.get("pressed", {}) as Dictionary).get("id", "")) != aimed:
			problem = "A pressed %s, not the %s pointed at" % [pressed, aimed]
	Stations._free(stations)
	return problem


func test_choosing_a_station_with_the_stick_is_unchanged() -> String:
	var stations: HubStations = Stations._open(Stations._hub(Profile.new()))
	var seen: Array[String] = []
	for i: int in stations.ids.size():
		seen.append(stations.highlighted_id())
		_push(stations, RIGHT_PUSH)
	_push(stations, LEFT_PUSH)
	var problem: String = ""
	if seen != Stations.ORDER or stations.highlighted_id() != Stations.ORDER[-1]:
		problem = "the stick stepped %s, then left to %s" % [seen, stations.highlighted_id()]
	Stations._free(stations)
	return problem


func test_the_station_files_stay_short() -> String:
	for path: String in ["res://xr/hub_stations.gd", "res://xr/hub_station_steps.gd", "res://meta/hub_bench_pages.gd"]:
		var lines: int = FileAccess.get_file_as_string(path).split("\n").size()
		if lines > 300:
			return "%s has %d lines" % [path, lines]
	return ""
