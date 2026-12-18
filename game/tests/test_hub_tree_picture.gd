extends RefCounted

## The Workbench's tree filling its screen (#1556, CRW-2, GFX-2, ARC-3,
## ARC-4, MP-2): on every node the stick reaches, the picture paints at least
## the look file's share of the template's picture side and no card line is
## taller than the icon it describes; nodes are large and their states told
## apart by shape; branches by place and colour; and the drawn station does
## exactly what the bare hub text does for the same presses. The selected
## node's card is `test_hub_item_card.gd`, the painted share's counting
## `test_hub_tree_paint.gd` (split from here in #1647).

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
	for id: String in HubCraftTree.order(hub.model):  # Each by its page and the aim (#1771).
		if not HubStationSelect.point_at(stations, id) or view.selected_node != id:
			continue
		seen[view.selected_node] = true
		problem = view.picture.problem(size)
		if problem != "":
			problem = "on %s: %s" % [view.selected_node, problem]
			break
	if problem == "" and seen.size() != hub.model.tree.upgrades.size():
		problem = "the stick's pages and the aim reached %d of %d nodes" % [seen.size(), hub.model.tree.upgrades.size()]
	Stations._free(stations)
	return problem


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
				return _done(stations, "node %s at %s stands on no band of its branch %s: %s" % [node["id"], node["at"], node["branch"], bands])
		for band: Dictionary in bands:
			if not picture.bands[band["branch"]].visible:
				return _done(stations, "the %s band is not drawn" % band["branch"])
		Stations._tap(stations, DevMenuModel.RIGHT if i % 6 < 3 else DevMenuModel.LEFT)  # The tree's pages (#1771).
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
	# Stick left never on the first page, where it would leave the station (#1771).
	var presses: Array[String] = [DevMenuModel.CONFIRM, DevMenuModel.RIGHT, DevMenuModel.CONFIRM, DevMenuModel.RIGHT,
		DevMenuModel.CONFIRM, DevMenuModel.LEFT, DevMenuModel.CONFIRM, DevMenuModel.DOWN, DevMenuModel.CONFIRM,
		DevMenuModel.RIGHT, DevMenuModel.RIGHT, DevMenuModel.CONFIRM, DevMenuModel.LEFT, DevMenuModel.UP, DevMenuModel.CONFIRM]
	for action: String in presses:
		var result: Dictionary = Stations._tap(stations, action)
		var plain: Dictionary = {}
		if action == DevMenuModel.CONFIRM:
			var picked: Dictionary = bare.selected()
			plain = {"pressed": picked, "reason": bare.press()}
		elif HubPanel.PAGE_STEPS.has(action):
			bare.flip(HubPanel.PAGE_STEPS[action])
		# The lines a window shows: after a build the rows out of reach are read again over later frames (#1993).
		if result != plain or drawn.selected_line() != bare.selected_line() or _shown(drawn) != _shown(bare) \
				or drawn.model.profile.crafted != bare.model.profile.crafted \
				or drawn.model.profile.banked != bare.model.profile.banked:
			return _done(stations, "after %s the station gave %s on line %d, the bare hub text %s on line %d" % [
				action, result, drawn.selected_line(), plain, bare.selected_line()])
	return _done(stations, "")


## The title and the rows `hub`'s window shows.
static func _shown(hub: HubText) -> Array[String]:
	var lines: Array[String] = hub.lines()
	var out: Array[String] = [lines[0]]
	out.append_array(lines.slice(1 + hub.first_shown(), 1 + hub.first_shown() + hub.rows_shown()))
	return out


func test_a_refusal_takes_the_titles_line_off_the_picture() -> String:
	var opened: Array = _thin_bench()
	var hub: HubText = opened[0]
	var stations: HubStations = opened[1]
	var view: HubTreeView = stations.tree_view(HubCraftTree.STATION)
	for id: String in HubCraftTree.order(hub.model):  # The first locked node, by its page and the aim (#1771).
		if HubCraftTree.state(hub.model, id) == HubCraftTree.LOCKED:
			HubStationSelect.point_at(stations, id)
			break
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


## `hub_card_lay.gd` lays the card's rows since #2489, so it is scanned with the card (#2534).
const PICTURE_FILES: Array[String] = ["res://xr/hub_tree_picture.gd", "res://xr/hub_item_card_view.gd",
	"res://xr/hub_card_lay.gd", "res://xr/hub_tree_look.gd", "res://xr/hub_tree_paint.gd", "res://xr/hub_station_template.gd"]


func test_the_picture_writes_nothing_and_names_no_meta_class() -> String:
	return _picture_scan(_sources(PICTURE_FILES))


func test_the_picture_scan_catches_a_banned_word_in_the_lay_file() -> String:
	var sources: Dictionary = _sources(PICTURE_FILES)
	sources["res://xr/hub_card_lay.gd"] += "\nvar slipped: Variant = HubText\n"
	if not _picture_scan(sources).contains("hub_card_lay.gd names HubText"):
		return "a lay file naming HubText passed the scan: \"%s\"" % _picture_scan(sources)
	return ""


static func _sources(paths: Array[String]) -> Dictionary:
	var sources: Dictionary = {}
	for path: String in paths:
		sources[path] = FileAccess.get_file_as_string(path)
	return sources


static func _picture_scan(sources: Dictionary) -> String:
	for path: String in sources:
		var source: String = sources[path]
		for banned: String in ["Profile", "Fitting.", "ComfortSettings", "Input.", "HubModel", "HubCraftTree", "HubText"]:
			if source.find(banned) >= 0:
				return "%s names %s" % [path, banned]
		if source.split("\n").size() > 300:
			return "%s is over 300 lines" % path
	return ""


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


static func _done(stations: HubStations, problem: String) -> String:
	Stations._free(stations)
	return problem
