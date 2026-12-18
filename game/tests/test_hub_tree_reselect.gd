extends RefCounted

## A Workbench move that only changes the selection (#2509, PRF-1, PRF-2,
## CRW-2): the window holds, so the hub text reselects its kept drawing instead
## of working it out again (`HubTextReselect`), and the tree view places no node
## and colours again only the edges whose light changed (`HubTreeReselect`). A
## move that scrolls the window still draws afresh. The captions are read ahead
## with the nodes' rows, so no row step works one out.

const Stations: GDScript = preload("res://tests/test_hub_stations.gd")
const Keep: GDScript = preload("res://tests/test_hub_station_keep.gd")
const MOST_MOVES: int = 60


static func _open_bench() -> Array:
	var hub: HubText = Stations._hub(Stations._rich_profile())
	var stations: HubStations = Stations._open(hub)
	Stations._use(stations, HubCraftTree.STATION)
	return [hub, stations]


static func _fresh(hub: HubText) -> Dictionary:
	return HubCraftTree.drawing(hub.model, hub.rows(), hub.selected_line() - 1, hub.window_on)


static func _middle(hub: HubText) -> float:
	var chosen: String = HubCraftTree.selected_node(hub.rows(), hub.selected_line() - 1)
	var on: String = chosen if hub.window_on == null else str(hub.window_on)
	return HubCraftTree.window_middle(hub.model, on, hub.keep.tree_layout(hub.model))


static func _lit_changes(was: Dictionary, now: Dictionary) -> int:
	var changed: int = 0
	for i: int in (now["edges"] as Array).size():
		changed += 1 if bool(was["edges"][i]["lit"]) != bool(now["edges"][i]["lit"]) else 0
	return changed


func test_a_move_that_holds_the_window_reselects_and_places_no_node() -> String:
	var opened: Array = _open_bench()
	var hub: HubText = opened[0]
	var stations: HubStations = opened[1]
	var view: HubTreeView = stations._views.get(HubCraftTree.STATION) as HubTreeView
	var problem: String = "the Workbench drew no tree" if view == null or not view.picture.visible else ""
	var held: int = 0
	var scrolled: int = 0
	for i: int in MOST_MOVES:
		if problem != "":
			break
		var was: Dictionary = hub.drawing()
		var middle: float = _middle(hub)
		var line: int = hub.selected_line()
		hub.move(1)
		if hub.selected_line() == line:
			break
		var made: int = hub.keep.drawings_made
		var reselects: int = hub.keep.reselects
		var now: Dictionary = hub.drawing()
		if now != _fresh(hub):
			problem = "move %d: the drawing differs from a fresh one" % i
		elif _middle(hub) == middle and hub.keep.drawings_made != made:
			problem = "move %d kept the window but worked the drawing out again" % i
		elif _middle(hub) == middle and hub.keep.reselects != reselects + 1:
			problem = "move %d kept the window but did not reselect the kept drawing" % i
		elif _middle(hub) != middle and hub.keep.drawings_made != made + 1:
			problem = "move %d scrolled the window but did not draw afresh" % i
		if problem != "":
			break
		stations._refresh_row()
		var chosen: String = HubCraftTree.selected_node(hub.rows(), hub.selected_line() - 1)
		if view.selected_node != chosen or view._chosen.get_parent() != view.nodes.get(chosen, null):
			problem = "move %d: the ring is not on %s" % [i, chosen]
		elif _middle(hub) == middle:
			held += 1
			if view.placed != 0:
				problem = "move %d kept the window but placed %d nodes" % [i, view.placed]
			elif view.recoloured != _lit_changes(was, now):
				problem = "move %d coloured %d edges again, %d changed light" % [i, view.recoloured, _lit_changes(was, now)]
		else:
			scrolled += 1
			if view.placed != (now["nodes"] as Array).size():
				problem = "move %d scrolled the window but placed %d of %d nodes" % [i, view.placed, (now["nodes"] as Array).size()]
	if problem == "" and (held == 0 or scrolled == 0):
		problem = "the walk down the tree held the window %d times and scrolled it %d" % [held, scrolled]
	Stations._free(stations)
	return problem


func test_a_reselected_view_looks_as_a_fresh_one() -> String:
	var opened: Array = _open_bench()
	var hub: HubText = opened[0]
	var stations: HubStations = opened[1]
	var view: HubTreeView = stations._views.get(HubCraftTree.STATION) as HubTreeView
	var problem: String = ""
	for i: int in MOST_MOVES:  # On to a move that holds the window.
		var middle: float = _middle(hub)
		hub.move(1)
		stations._refresh_row()
		if _middle(hub) == middle and view.placed == 0:
			break
	var lit: int = view.lit_edges
	var picture: Dictionary = view.picture.legend()
	var card: Array[String] = view.picture.card.words()
	view.visible = false  # Shown again, it draws afresh.
	stations._refresh_row()
	if view.placed == 0:
		problem = "the view shown again did not draw afresh"
	elif view.lit_edges != lit:
		problem = "the reselected view lit %d edges, a fresh one %d" % [lit, view.lit_edges]
	elif view.picture.legend() != picture or view.picture.card.words() != card:
		problem = "the reselected view's bands or card differ from a fresh one's"
	Stations._free(stations)
	return problem


func test_pointing_at_a_node_holds_the_window_and_reselects() -> String:
	var opened: Array = _open_bench()
	var hub: HubText = opened[0]
	var stations: HubStations = opened[1]
	var problem: String = ""
	var drawing: Dictionary = hub.drawing()
	var nodes: Array = drawing["nodes"]
	var target: Dictionary = nodes[nodes.size() - 1]
	var made: int = hub.keep.drawings_made
	if hub.point_slot(target["at"]) != target["id"]:
		problem = "pointing at %s selected something else" % target["id"]
	elif hub.drawing() != _fresh(hub):
		problem = "the drawing after pointing differs from a fresh one"
	elif hub.keep.drawings_made != made:
		problem = "pointing held the window but worked the drawing out again"
	Stations._free(stations)
	return problem


func test_the_captions_are_read_ahead_with_the_nodes() -> String:
	var hub: HubText = Keep._hub()
	while hub.read_ahead(HubCraftTree.STATION):
		pass
	var order: Array = hub.keep.tree_layout(hub.model)["order"]
	for id: String in order:
		if not hub.keep._captions.has(id):
			return "%s's caption was not read ahead" % id
		if hub.keep._captions[id] != HubTreeCaption.of(hub.model, id):
			return "%s's caption read ahead differs from one worked out now" % id
	var kept: Dictionary = hub.keep._captions.duplicate()
	hub.choose_station(HubCraftTree.STATION)
	for i: int in MOST_MOVES:
		var caption: Dictionary = hub.drawing()["caption"]
		if caption.has("id") and str(caption["id"]) != "" and not is_same(caption, kept[caption["id"]]):
			return "row %d worked %s's caption out again" % [i, caption["id"]]
		var line: int = hub.selected_line()
		hub.move(1)
		if hub.selected_line() == line:
			break
	return ""


func test_the_selectable_rows_are_kept_while_the_rows_listed_are() -> String:
	var hub: HubText = Keep._hub()
	hub.choose_station(HubCraftTree.STATION)
	var kept: Array[int] = hub.keep.selectable(hub.rows())
	if not is_same(kept, hub.keep.selectable(hub.rows())):
		return "the selectable rows were worked out again with nothing changed"
	hub.move(1)
	if hub.keep.selectable(hub.rows()) != HubTextRows.selectable(hub.rows()):
		return "after a move the kept selectable rows differ from fresh ones"
	return ""


func test_a_measured_height_is_the_fonts() -> String:
	var screen: Dictionary = {"pixel_size": 0.0005}
	var text: String = "A line long enough to wrap once or twice at this width"
	var across: float = PackedFloat32Array([0.05 / 0.0005])[0]
	var want: float = maxf(ThemeDB.fallback_font.get_multiline_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, across,
		20, -1, HubCardWords.WRAP_FLAGS).y * 0.0005, HubCardWords.line_m(screen, 20))
	for i: int in 2:  # Worked out, then kept.
		if not is_equal_approx(HubCardWords.height_of(text, 0.05, screen, 20), want):
			return "height %d is %f, the font's %f" % [i, HubCardWords.height_of(text, 0.05, screen, 20), want]
		var width: float = ThemeDB.fallback_font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, 20).x * 0.0005
		if not is_equal_approx(HubCardWords.width(text, screen, 20), width):
			return "width %d differs from the font's" % i
	return ""
