extends RefCounted

## What the Workbench's filled tree says and where its branches lie (#1556,
## CRW-2, CRF-6, ARC-4): the selected node's caption carries its name, its
## cost as component icons with have / need and a short mark, and its numbers
## as the hub file words them; a built node has no cost left; a row that is no
## node gives its words; one band per branch on the face, in branch order,
## round its own nodes and apart from the next.

const Stations: GDScript = preload("res://tests/test_hub_stations.gd")


static func _model(bank: Dictionary) -> HubModel:
	var profile: Profile = Profile.new()
	profile.bank(bank)
	var model: HubModel = Stations._hub(profile).model
	model.parts = HubPartInfo.load_shipped()
	return model


func test_a_caption_gives_the_name_the_cost_and_the_numbers() -> String:
	var model: HubModel = _model({"scrap_alloy": 1, "cell_salts": 9})
	var upgrade: UpgradeDef = model.tree.get_upgrade("ember_coil")
	var caption: Dictionary = HubTreeCaption.of(model, "ember_coil")
	if caption["name"] != upgrade.display_name or caption["state"] != HubCraftTree.state(model, "ember_coil"):
		return "the caption names %s (%s)" % [caption["name"], caption["state"]]
	var costs: Array = caption["costs"]
	if costs.size() != upgrade.cost.size():
		return "%d costs for %d components" % [costs.size(), upgrade.cost.size()]
	var i: int = 0
	for component: String in upgrade.cost:
		var have: int = int(model.profile.banked.get(component, 0))
		var want: Dictionary = {"icon": {"group": "component", "id": component}, "have": have,
			"need": upgrade.cost[component], "short": have < int(upgrade.cost[component])}
		var got: Dictionary = (costs[i] as Dictionary).duplicate()
		# Where a short one comes from is `test_hub_source_list`'s (#1559); enough held, there is none.
		var sources: Array = got.get("sources", [])
		got.erase("sources")
		if want["short"] == sources.is_empty():
			return "cost %d (short %s) has %d sources" % [i, want["short"], sources.size()]
		if got != want:
			return "cost %d is %s, expected %s" % [i, got, want]
		i += 1
	if not costs.any(func(cost: Dictionary) -> bool: return cost["short"]) or costs.all(func(cost: Dictionary) -> bool: return cost["short"]):
		return "with one Scrap Alloy and nine Cell Salts the shorts are %s" % [costs]
	var numbers: Array[String] = []
	for line: String in HubCraftRows.texts(HubCraftRows.effect_lines(model, "ember_coil")):
		numbers.append(line.substr(line.find(": ") + 2) if line.contains(": ") else line)
	if (caption["numbers"] as Array) != numbers or numbers.is_empty():
		return "the numbers are %s, the effect rows say %s" % [caption["numbers"], numbers]
	return ""


func test_a_built_node_has_no_cost_and_a_missing_one_no_caption() -> String:
	var model: HubModel = _model({"scrap_alloy": 20, "cell_salts": 20})
	model.craft("ember_coil")
	var built: Dictionary = HubTreeCaption.of(model, "ember_coil")
	if built["state"] != HubCraftTree.BUILT or not (built["costs"] as Array).is_empty():
		return "built Ember Coil's caption is %s" % [built]
	if not HubTreeCaption.of(model, "no_such_upgrade").is_empty():
		return "an upgrade the tree lacks has a caption"
	return ""


func test_a_row_that_is_no_node_gives_its_words() -> String:
	var rows: Array[Dictionary] = [{"text": "Open Parts Locker", "action": {}, "selectable": true}]
	var caption: Dictionary = HubTreeCaption.of_row(rows, 0)
	if caption["name"] != "Open Parts Locker" or not (caption["costs"] as Array).is_empty() or not HubTreeCaption.of_row(rows, 3).is_empty():
		return "the row's caption is %s" % [caption]
	var model: HubModel = _model({})
	var hub: HubText = HubText.new(model)
	hub.choose_station(HubCraftTree.STATION)
	var drawn: Dictionary = hub.drawing()["caption"]
	var chosen: String = HubCraftTree.selected_node(hub._rows(), hub.selected_line() - 1)
	if chosen != "" and drawn != HubTreeCaption.of(model, chosen):
		return "the drawing's caption is %s for selected %s" % [drawn, chosen]
	return ""


func test_one_band_per_branch_round_its_nodes() -> String:
	var model: HubModel = _model({})
	var layout: HubTreeLayout = model.config.craft_tree
	var half: float = layout.window_m * 0.5
	for selected: String in ["ember_coil", "glass_core_shield", "torsion_drive", "mine_scanner"]:
		var placed: Dictionary[String, Vector2] = HubCraftTree.on_face(model, selected)
		var bands: Array[Dictionary] = HubTreeCaption.bands(model, placed, half)
		var order: Array[String] = []
		for band: Dictionary in bands:
			order.append(band["branch"])
			if float(band["left"]) < -half - 0.0001 or float(band["right"]) > half + 0.0001:
				return "band %s runs past the window" % [band]
		var expected: Array[String] = []
		for branch: String in UpgradeDef.BRANCHES:
			if order.has(branch):
				expected.append(branch)
		if order != expected or order.is_empty():
			return "with %s selected the bands are %s" % [selected, order]
		for id: String in placed:
			var x: float = placed[id].x
			var branch: String = model.tree.get_upgrade(id).branch
			for band: Dictionary in bands:
				var inside: bool = x >= float(band["left"]) and x <= float(band["right"])
				if absf(x) <= half and inside != (band["branch"] == branch):
					return "node %s (%s) at %.3f and band %s" % [id, branch, x, band]
	return ""
