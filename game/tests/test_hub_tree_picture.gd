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
	for path: String in ["res://xr/hub_tree_picture.gd", "res://xr/hub_tree_caption_view.gd", "res://xr/hub_tree_look.gd",
			"res://xr/hub_tree_paint.gd"]:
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
	var overlap: float = _share({"rects": halves}, face)
	var worded: float = _share({"rects": halves, "words": word}, face)
	var iconed: float = _share({"rects": halves, "words": word, "icons": icon}, face)
	if not is_equal_approx(overlap, 0.75) or not is_equal_approx(worded, 0.65) or not is_equal_approx(iconed, 0.7):
		return "shares %s, %s, %s; expected 0.75, 0.65, 0.7" % [overlap, worded, iconed]
	# A disc, a ring and a line paint about their own area, not their box's.
	var disc: float = _share({"discs": [Vector3(0.0, 0.0, 0.03)]}, face)
	var ring: float = _share({"hoops": [Vector4(0.0, 0.0, 0.02, 0.03)]}, face)
	var line: float = _share({"lines": [Vector4(-0.08, -0.04, 0.08, 0.04)], "half_width": 0.002}, face)
	var area: float = face.x * face.y
	for each: Array in [[disc, PI * 0.0009], [ring, PI * 0.0005], [line, Vector2(0.16, 0.08).length() * 0.004]]:
		if absf(float(each[0]) * area - float(each[1])) > float(each[1]) * 0.12:
			return "a shape painted %.6f m², expected about %.6f m²" % [float(each[0]) * area, each[1]]
	return ""


func test_redrawing_the_tree_counts_no_cells() -> String:
	var opened: Array = TreeView._on_the_bench()
	var stations: HubStations = opened[1]
	var picture: HubTreePicture = stations.tree_view(HubCraftTree.STATION).picture
	var before: int = HubTreePaint.counts
	for i: int in 8:
		Stations._tap(stations, DevMenuModel.DOWN)
	if HubTreePaint.counts != before:
		return _done(stations, "eight stick steps counted the painted share %d times" % (HubTreePaint.counts - before))
	var first: float = picture.picture_share
	var again: float = picture.picture_share
	if HubTreePaint.counts != before + 1 or first != again:
		return _done(stations, "two reads counted %d times and gave %s, %s" % [HubTreePaint.counts - before, first, again])
	Stations._tap(stations, DevMenuModel.DOWN)
	var _read: float = picture.picture_share
	if HubTreePaint.counts != before + 2:
		return _done(stations, "a read after a stick step did not count afresh")
	return _done(stations, "")


func test_faint_bands_and_small_nodes_fall_under_the_share() -> String:
	var opened: Array = TreeView._on_the_bench()
	var hub: HubText = opened[0]
	var stations: HubStations = opened[1]
	var view: HubTreeView = stations.tree_view(HubCraftTree.STATION)
	var face: Vector2 = stations.screen(HubCraftTree.STATION).face_size()
	Stations._tap(stations, DevMenuModel.DOWN)
	var small: Dictionary = hub.drawing().duplicate(true)
	small["node_size_m"] = 0.005
	# The bands this pull request first shipped: about 1.2:1 from the screen.
	var faint: Dictionary = HubTreeLook.load_file()
	faint["band_colors"] = {"weapons": Color(0.2, 0.07, 0.06), "defence": Color(0.06, 0.1, 0.22),
		"engines": Color(0.19, 0.13, 0.03), "utility": Color(0.05, 0.16, 0.09)}
	var dim: HubTreePicture = HubTreePicture.new(view._icons, view._screen, 1, faint)
	var shipped: HubTreePicture = HubTreePicture.new(view._icons, view._screen, 1)
	var problem: String = ""
	for drawing: Dictionary in [small, hub.drawing()]:
		dim.fit(drawing, face)
		if problem == "" and dim.picture_share >= dim.min_picture_share():
			problem = "faint bands with %.3f m nodes still paint %.3f of the face" % [drawing["node_size_m"], dim.picture_share]
	shipped.fit(small, face)
	if problem == "" and not shipped.problem(0.005).contains("nodes paint"):
		return "bright bands carried a tree of 5 mm nodes: %s (share %.3f, nodes %.3f)" % [
			shipped.problem(0.005), shipped.picture_share, shipped.node_share]
	dim.free()
	shipped.free()
	return _done(stations, problem)


func test_every_caption_word_stands_on_a_plate_of_the_screen() -> String:
	var opened: Array = _thin_bench()
	var stations: HubStations = opened[1]
	var view: HubTreeView = stations.tree_view(HubCraftTree.STATION)
	var screen_color: Color = view._screen["screen_color"]
	for i: int in 12:
		Stations._tap(stations, DevMenuModel.DOWN)
		for found: Node in view.picture.caption.find_children("*", "Label3D", false, false):
			var label: Label3D = found as Label3D
			if not label.visible:
				continue
			var plate: MeshInstance3D = label.get_node_or_null("Plate") as MeshInstance3D
			if plate == null or not plate.is_visible_in_tree() or plate.material_override == null \
					or (plate.material_override as StandardMaterial3D).albedo_color != screen_color:
				return _done(stations, "\"%s\" stands on no plate of the screen's colour" % label.text)
			if plate.scale.x < view.picture.caption._width(label.text) or plate.scale.y < view.picture.caption.line_m():
				return _done(stations, "\"%s\"'s plate is %s, smaller than the word" % [label.text, plate.scale])
	return _done(stations, "")


static func _share(shapes: Dictionary, face: Vector2) -> float:
	var planned: Dictionary = {"face": face, "rects": [] as Array[Rect2], "discs": [] as Array[Vector3],
		"hoops": [] as Array[Vector4], "lines": [] as Array[Vector4], "half_width": 0.0,
		"icons": [] as Array[Rect2], "marks": [] as Array[Vector4], "words": [] as Array[Rect2]}
	planned.merge(shapes, true)
	return HubTreePaint.share_of(planned)


static func _done(stations: HubStations, problem: String) -> String:
	Stations._free(stations)
	return problem
