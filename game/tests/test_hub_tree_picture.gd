extends RefCounted

## The Workbench's tree filling its screen (#1556, CRW-2, GFX-2, ARC-3,
## ARC-4, MP-2): on every node the stick reaches, the picture paints at least
## the look file's share and no caption line is taller than the icon it
## describes; nodes are large and their states told apart by shape; branches
## by place and colour; a cost is component icons with have / need, a short
## one marked; only the selected node is described in words; and the drawn
## station does exactly what the bare hub text does for the same presses.

const Stations: GDScript = preload("res://tests/test_hub_stations.gd")
const TreeView: GDScript = preload("res://tests/test_hub_tree_view.gd")


## A Workbench with part of the bank spent, so some costs are short.
static func _thin_bench() -> Array:
	var profile: Profile = Profile.new()
	profile.bank({"scrap_alloy": 4, "cell_salts": 2, "circuit_shards": 1})
	var hub: HubText = Stations._hub(profile)
	hub.model.parts = HubPartInfo.load_shipped()
	var stations: HubStations = Stations._open(hub)
	Stations._use(stations, HubCraftTree.STATION)
	return [hub, stations]


func test_every_node_fills_the_face_with_short_captions() -> String:
	var opened: Array = TreeView._on_the_bench()
	var hub: HubText = opened[0]
	var stations: HubStations = opened[1]
	var view: HubTreeView = stations.tree_view(HubCraftTree.STATION)
	var size: float = hub.model.config.craft_tree.node_size_m
	var problem: String = ""
	var seen: Dictionary = {}
	hub.move(-1000)
	for i: int in 80:
		Stations._tap(stations, DevMenuModel.DOWN)
		if view.selected_node == "" or seen.has(view.selected_node):
			continue
		seen[view.selected_node] = true
		problem = view.picture.problem(size)
		if problem != "":
			problem = "on %s: %s" % [view.selected_node, problem]
			break
	if problem == "" and seen.size() != hub.model.tree.upgrades.size():
		problem = "the stick reached %d of %d nodes" % [seen.size(), hub.model.tree.upgrades.size()]
	Stations._free(stations)
	return problem


func test_only_the_selected_node_is_described_in_words() -> String:
	var opened: Array = TreeView._on_the_bench()
	var hub: HubText = opened[0]
	var stations: HubStations = opened[1]
	Stations._tap(stations, DevMenuModel.DOWN)
	var view: HubTreeView = stations.tree_view(HubCraftTree.STATION)
	var caption: HubTreeCaptionView = view.picture.caption
	var upgrade: UpgradeDef = hub.model.tree.get_upgrade(view.selected_node)
	var problem: String = ""
	if stations.texts() != [hub.lines()[0]]:
		problem = "the screen still shows rows of words: %s" % [stations.texts()]
	elif caption.words().is_empty() or caption.words()[0] != upgrade.display_name:
		problem = "the caption reads %s, the selected node is %s" % [caption.words(), upgrade.display_name]
	elif HubTreeCaption.of(hub.model, upgrade.id)["numbers"].size() > 0 and caption.numbers_shown == 0:
		problem = "the caption gives none of %s's numbers" % upgrade.display_name
	for found: Node in view.find_children("*", "Label3D", true, false):
		var label: Label3D = found as Label3D
		if problem == "" and HubScreenMeasure.shown_under(label, view) and label.text.strip_edges() != "" \
				and not caption.is_ancestor_of(label):
			problem = "\"%s\" is written on the tree outside the caption" % label.text
	Stations._free(stations)
	return problem


func test_a_cost_is_component_icons_with_have_and_need_and_short_is_marked() -> String:
	var opened: Array = _thin_bench()
	var hub: HubText = opened[0]
	var stations: HubStations = opened[1]
	var view: HubTreeView = stations.tree_view(HubCraftTree.STATION)
	var caption: HubTreeCaptionView = view.picture.caption
	var problem: String = "no node with a short cost was reached"
	for i: int in 40:
		Stations._tap(stations, DevMenuModel.DOWN)
		var words: Dictionary = HubTreeCaption.of(hub.model, view.selected_node)
		if words.is_empty() or (words["costs"] as Array).is_empty():
			continue
		var costs: Array = words["costs"]
		var shown: Array[String] = caption.words()
		var short: int = costs.filter(func(cost: Dictionary) -> bool: return cost["short"]).size()
		if caption.cost_icons.size() != costs.size():
			return _done(stations, "%s shows %d cost icons for %d components" % [view.selected_node, caption.cost_icons.size(), costs.size()])
		for j: int in costs.size():
			var want: String = "%d/%d" % [costs[j]["have"], costs[j]["need"]]
			if not shown.has(want) or (caption.cost_icons[j].get_meta(&"icon", {}) as Dictionary) != costs[j]["icon"]:
				return _done(stations, "%s: cost %s is not its icon beside %s (%s)" % [view.selected_node, costs[j], want, shown])
		if caption.short_marks() != short:
			return _done(stations, "%s is short of %d components and %d are ringed" % [view.selected_node, short, caption.short_marks()])
		for line: String in shown:
			if line.begins_with("Cost") or line.contains(":"):
				return _done(stations, "the caption still writes a sentence: %s" % line)
		var read_back: Array[String] = AcceptanceWorkbenchCosts.caption_lines(hub.model, caption)
		if read_back != HubCraftRows.texts(HubCraftRows.cost_lines(hub.model, view.selected_node)):
			return _done(stations, "the cost icons read back as %s" % [read_back])
		if short > 0:
			problem = ""
			break
	return _done(stations, problem)


func test_branches_are_told_apart_by_place_and_colour() -> String:
	var opened: Array = TreeView._on_the_bench()
	var hub: HubText = opened[0]
	var stations: HubStations = opened[1]
	var picture: HubTreePicture = stations.tree_view(HubCraftTree.STATION).picture
	var look: Dictionary = HubTreeLook.load_file()
	var colors: Array[Color] = []
	for branch: String in UpgradeDef.BRANCHES:
		if colors.has(look["band_colors"][branch]) or colors.has(look["stripe_colors"][branch]):
			return _done(stations, "branch %s shares a colour with another" % branch)
		colors.append(look["band_colors"][branch])
		colors.append(look["stripe_colors"][branch])
	var gap: float = hub.model.config.craft_tree.branch_gap_m
	for i: int in 30:
		var bands: Array = hub.drawing()["bands"]
		for j: int in bands.size() - 1:
			if float(bands[j + 1]["left"]) - float(bands[j]["right"]) < gap - 0.0001:
				return _done(stations, "bands %s and %s touch" % [bands[j], bands[j + 1]])
		for node: Dictionary in hub.drawing()["nodes"]:
			var x: float = (node["at"] as Vector2).x
			var inside: Array = bands.filter(func(band: Dictionary) -> bool:
				return band["branch"] == node["branch"] and x >= float(band["left"]) and x <= float(band["right"]))
			if inside.is_empty():
				return _done(stations, "node %s stands on no band of its branch %s" % [node["id"], node["branch"]])
		for band: Dictionary in bands:
			if not picture.bands[band["branch"]].visible:
				return _done(stations, "the %s band is not drawn" % band["branch"])
		Stations._tap(stations, DevMenuModel.DOWN)
	return _done(stations, "")


func test_nodes_are_large_and_their_states_shapes() -> String:
	var opened: Array = TreeView._on_the_bench()
	var hub: HubText = opened[0]
	var stations: HubStations = opened[1]
	var view: HubTreeView = stations.tree_view(HubCraftTree.STATION)
	var face: Vector2 = stations.screen(HubCraftTree.STATION).face_size()
	var size: float = hub.model.config.craft_tree.node_size_m
	# Before #1556 a node was 16 mm on a 344 mm face; the owner asked for the picture to lead.
	if size < face.x * 0.075 or view.picture.node_share <= 0.0:
		return _done(stations, "nodes are %.3f m on a %.3f m face" % [size, face.x])
	return _done(stations, TreeView.new().test_each_state_is_a_shape())


func test_the_drawing_changes_nothing_the_hub_text_does() -> String:
	var opened: Array = _thin_bench()
	var drawn: HubText = opened[0]
	var stations: HubStations = opened[1]
	var profile: Profile = Profile.new()
	profile.bank({"scrap_alloy": 4, "cell_salts": 2, "circuit_shards": 1})
	var bare: HubText = Stations._hub(profile)
	bare.model.parts = HubPartInfo.load_shipped()
	bare.choose_station(HubCraftTree.STATION)
	var presses: Array[String] = [DevMenuModel.DOWN, DevMenuModel.CONFIRM, DevMenuModel.DOWN, DevMenuModel.DOWN,
		DevMenuModel.CONFIRM, DevMenuModel.UP, DevMenuModel.CONFIRM, DevMenuModel.DOWN, DevMenuModel.DOWN,
		DevMenuModel.DOWN, DevMenuModel.CONFIRM, DevMenuModel.UP, DevMenuModel.UP, DevMenuModel.CONFIRM]
	for action: String in presses:
		var result: Dictionary = Stations._tap(stations, action)
		var plain: Dictionary = {}
		if action == DevMenuModel.CONFIRM:
			var picked: Dictionary = bare.selected()
			plain = {"pressed": picked, "reason": bare.press()}
		else:
			bare.move(HubPanel.ROW_STEPS[action])
		if result != plain or drawn.selected_line() != bare.selected_line() or drawn.lines() != bare.lines() \
				or drawn.model.profile.crafted != bare.model.profile.crafted \
				or drawn.model.profile.banked != bare.model.profile.banked:
			return _done(stations, "after %s the station gave %s on line %d, the bare hub text %s on line %d" % [
				action, result, drawn.selected_line(), plain, bare.selected_line()])
	return _done(stations, "")


func test_a_refusal_takes_the_titles_line_off_the_picture() -> String:
	var opened: Array = _thin_bench()
	var hub: HubText = opened[0]
	var stations: HubStations = opened[1]
	var view: HubTreeView = stations.tree_view(HubCraftTree.STATION)
	for i: int in 40:
		if view.states.get(view.selected_node, "") == HubTreeView.LOCKED:
			break
		Stations._tap(stations, DevMenuModel.DOWN)
	var refused: Dictionary = Stations._tap(stations, DevMenuModel.CONFIRM)
	var reason: String = str(refused.get("reason", ""))
	var words: Node3D = stations.screen(HubCraftTree.STATION).get_node("Reason") as Node3D
	var title: Node3D = stations.screen(HubCraftTree.STATION).get_node("Title") as Node3D
	if reason == "" or stations.texts() != [reason]:
		return _done(stations, "a refused build left %s on the screen for reason \"%s\"" % [stations.texts(), reason])
	if words == null or title == null or words.position != title.position:
		return _done(stations, "the refusal is not on the title's line")
	Stations._tap(stations, DevMenuModel.DOWN)
	if stations.texts() != [hub.lines()[0]]:
		return _done(stations, "after the next step the screen shows %s" % [stations.texts()])
	return _done(stations, "")


func test_the_picture_writes_nothing_and_names_no_meta_class() -> String:
	for path: String in ["res://xr/hub_tree_picture.gd", "res://xr/hub_tree_caption_view.gd", "res://xr/hub_tree_look.gd"]:
		var source: String = FileAccess.get_file_as_string(path)
		for banned: String in ["Profile", "Fitting.", "ComfortSettings", "Input.", "HubModel", "HubCraftTree", "HubText"]:
			if source.find(banned) >= 0:
				return "%s names %s" % [path, banned]
		if source.split("\n").size() > 300:
			return "%s is over 300 lines" % path
	return ""


func test_a_painted_share_counts_each_spot_once_and_leaves_out_words() -> String:
	var face: Vector2 = Vector2(0.2, 0.1)
	var halves: Array[Rect2] = [Rect2(-0.1, -0.05, 0.1, 0.1), Rect2(-0.05, -0.05, 0.1, 0.1)]
	var none: Array[Rect2] = []
	var word: Array[Rect2] = [Rect2(-0.1, -0.05, 0.02, 0.1)]
	var icon: Array[Rect2] = [Rect2(-0.1, -0.05, 0.01, 0.1)]
	var overlap: float = HubTreePicture.painted_share(halves, none, none, face)
	var worded: float = HubTreePicture.painted_share(halves, none, word, face)
	var iconed: float = HubTreePicture.painted_share(halves, icon, word, face)
	if not is_equal_approx(overlap, 0.75) or not is_equal_approx(worded, 0.65) or not is_equal_approx(iconed, 0.7):
		return "shares %s, %s, %s; expected 0.75, 0.65, 0.7" % [overlap, worded, iconed]
	return ""


static func _done(stations: HubStations, problem: String) -> String:
	Stations._free(stations)
	return problem
