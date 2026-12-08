extends RefCounted

## A craft at the Workbench makes nothing, and a step reuses the tree's layout
## (#1568, PRF-1, PRF-2, CRF-3, CRW-2, MP-2): three crafts in a row after the
## base opened make no node, mesh, material or texture, the moment still plays;
## the walk as the base opens works the layout out, and opening the Workbench
## and ten steps after it never again (#1863); the drawing after a craft or a step
## is the drawing built afresh; and none of it changes the profile or the
## fitting beyond what the craft itself does.

const Stations: GDScript = preload("res://tests/test_hub_stations.gd")
const Bench: GDScript = preload("res://tests/test_hub_craft_moment.gd")
const FRAME_S: float = 1.0 / 60.0
const STEPS: int = 10


static func _hub() -> HubText:
	var hub: HubText = Stations._hub(Stations._rich_profile())
	hub.model.parts = HubPartInfo.load_shipped()
	return hub


## The first node in the tree's order that can be built now, or "".
static func _buildable(model: HubModel) -> String:
	for id: String in HubCraftTree.order(model):
		if HubCraftTree.state(model, id) == HubCraftTree.READY:
			return id
	return ""


## The hub text's drawing against one built from nothing, or "" when they match.
static func _matches_fresh(hub: HubText, when: String) -> String:
	var kept: Dictionary = hub.drawing()
	var fresh: Dictionary = HubCraftTree.drawing(hub.model, hub.rows(), hub.selected_line() - 1, hub.window_on)
	if kept.is_empty() or str(kept) != str(fresh):
		return "%s the drawing differs from one built afresh" % when
	return ""


func test_three_crafts_in_a_row_make_nothing_after_the_base_opened() -> String:
	var hub: HubText = _hub()
	var stations: HubStations = Stations._open(hub)
	var room: Node = stations.get_parent()
	var built: Dictionary = HubCensus.take(room)
	Stations._use(stations, HubCraftTree.STATION)
	var view: HubTreeView = stations.tree_view(HubCraftTree.STATION)
	var result: String = ""
	var flown: int = 0
	var unlocked: int = 0
	for turn: int in 3:
		var id: String = _buildable(hub.model)
		if id == "" or not Bench._craft(stations, hub, id):
			result = "craft %d: nothing could be built (%s)" % [turn + 1, id]
			break
		if not view.moment.running() or view.moment.crafted != id:
			result = "building %s started no moment" % id
			break
		flown += view.moment.flying_count()
		unlocked += view.moment.unlocked.size()
		for frame: int in 10:  # The next craft comes while this one still plays.
			view.advance(FRAME_S)
		var made: Dictionary[String, int] = HubCensus.made(built, HubCensus.take(room))
		if HubCensus.total(made) > 0:
			result = "craft %d (%s) made %s after the base was built" % [turn + 1, id, made]
			break
	view.advance(view.moment.duration())
	if result == "" and (flown == 0 or unlocked == 0):
		result = "the three crafts flew %d component icons and unlocked %d nodes" % [flown, unlocked]
	if result == "" and Bench._shown_pieces(view.moment) != 0:
		result = "the moment left %d pieces shown" % Bench._shown_pieces(view.moment)
	if result == "":
		result = _matches_fresh(hub, "after three crafts")
	Stations._free(stations)
	return result


func test_opening_and_ten_steps_reuse_the_layout_the_walk_worked_out() -> String:
	var hub: HubText = _hub()
	var walked: int = HubCraftTree.layouts_made
	var stations: HubStations = Stations._open(hub)
	var before: int = HubCraftTree.layouts_made
	if before == walked:
		Stations._free(stations)
		return "the walk as the base opened did not work the layout out"
	Stations._use(stations, HubCraftTree.STATION)
	var result: String = ""
	for step: int in STEPS:  # A Workbench step flips a page (#1771), here among the tree's branches.
		Stations._tap(stations, DevMenuModel.RIGHT if step % 6 < 3 else DevMenuModel.LEFT)
		result = _matches_fresh(hub, "after step %d" % (step + 1)) if result == "" else result
	var counted: int = HubCraftTree.layouts_made - before - STEPS  # The fresh drawings above each worked one out.
	if result == "" and counted != 0:
		result = "opening the Workbench and %d steps worked the layout out %d times" % [STEPS, counted]
	Stations._free(stations)
	return result


func test_the_drawing_after_a_craft_matches_a_fresh_build() -> String:
	var hub: HubText = _hub()
	var stations: HubStations = Stations._open(hub)
	Stations._use(stations, HubCraftTree.STATION)
	var id: String = _buildable(hub.model)
	var before: int = HubCraftTree.layouts_made
	var result: String = "" if Bench._craft(stations, hub, id) else "nothing could be built"
	if result == "" and HubCraftTree.layouts_made != before:
		result = "a craft worked the layout out again; it only takes the new states (#1993)"
	if result == "" and not hub.keep.reads.has("states"):
		result = "a craft did not read the layout's node states again: %s" % [hub.keep.reads]
	if result == "" and (hub.drawing()["nodes"] as Array).filter(func(node: Dictionary) -> bool:
			return node["id"] == id and node["state"] == HubCraftTree.BUILT).is_empty():
		result = "the drawing after building %s does not show it built" % id
	result = _matches_fresh(hub, "after building %s" % id) if result == "" else result
	Stations._free(stations)
	return result


func test_steps_change_nothing_and_a_craft_only_what_it_builds() -> String:
	var hub: HubText = _hub()
	var stations: HubStations = Stations._open(hub)
	var profile: String = hub.model.profile.to_json()
	var fitting: String = hub.model.fitting.to_json()
	Stations._use(stations, HubCraftTree.STATION)
	for step: int in STEPS:
		Stations._tap(stations, DevMenuModel.RIGHT)  # A Workbench step flips a page (#1771).
	var result: String = ""
	if hub.model.profile.to_json() != profile or hub.model.fitting.to_json() != fitting:
		result = "stepping through the Workbench changed the profile or the fitting"
	var alone: HubText = _hub()  # The same craft straight through the model, nothing drawn.
	var id: String = _buildable(hub.model)
	alone.model.craft(id)
	if result == "" and not Bench._craft(stations, hub, id):
		result = "nothing could be built"
	if result == "" and (hub.model.profile.to_json() != alone.model.profile.to_json()
			or hub.model.fitting.to_json() != alone.model.fitting.to_json()):
		result = "building %s at the drawn Workbench left another profile or fitting than the model alone" % id
	Stations._free(stations)
	return result
