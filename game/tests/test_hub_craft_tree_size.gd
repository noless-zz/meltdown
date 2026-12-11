extends RefCounted

## Keeps `meta/hub_craft_tree.gd` under 260 lines (#2119), since every
## Workbench craft goes through the tree, and checks that the order and
## places moved to `HubCraftTreeOrder` are still reached through
## `HubCraftTree`. The saved maxed profile, written before the split, must
## still lay out every upgrade once and show its crafted ones as built. A file
## of its own so `test_hub_craft_tree.gd` keeps its tests as they were.

const Stations: GDScript = preload("res://tests/test_hub_stations.gd")
const MAX_LINES: int = 260
const FILE: String = "res://meta/hub_craft_tree.gd"
const PROFILE: String = "res://tests/fixtures/maxed_profile.json"


func test_hub_craft_tree_stays_under_260_lines() -> String:
	var text: String = FileAccess.get_file_as_string(FILE)
	if text == "":
		return "could not read %s" % FILE
	var lines: int = text.split("\n").size()
	if text.ends_with("\n"):
		lines -= 1
	if lines > MAX_LINES:
		return "%s is %d lines, over %d" % [FILE, lines, MAX_LINES]
	return ""


func test_hub_craft_tree_still_answers_for_order_and_places() -> String:
	var model: HubModel = Stations._hub(Profile.new()).model
	var order: Array[String] = HubCraftTree.order(model)
	if order != HubCraftTreeOrder.order(model):
		return "HubCraftTree.order differs from HubCraftTreeOrder.order"
	if order.size() != model.tree.upgrades.size():
		return "order lists %d of %d upgrades" % [order.size(), model.tree.upgrades.size()]
	var placed: Dictionary[String, Vector2] = HubCraftTree.positions(model)
	if placed.size() != order.size():
		return "positions places %d of %d nodes" % [placed.size(), order.size()]
	var kids: int = 0
	for id: String in order:
		kids += HubCraftTree.children(model, id).size()
	if kids == 0:
		return "no node has children through HubCraftTree.children"
	return ""


func test_a_profile_saved_before_the_split_lays_out_the_same() -> String:
	var profile: Profile = ProfileStore.new(PROFILE).load_profile()
	if profile.crafted.is_empty():
		return "the maxed fixture no longer has crafted upgrades"
	var model: HubModel = Stations._hub(profile).model
	var laid: Dictionary = HubCraftTree.layout_of(model)
	var order: Array[String] = laid["order"]
	var seen: Dictionary[String, bool] = {}
	for id: String in order:
		if seen.has(id):
			return "%s is laid out twice" % id
		seen[id] = true
		var want: String = HubCraftTree.BUILT if profile.crafted.has(id) else HubCraftTree.state(model, id)
		if laid["states"][id] != want:
			return "%s shows %s, the profile wants %s" % [id, laid["states"][id], want]
	for id: String in profile.crafted:
		if not seen.has(id):
			return "crafted %s is not on the tree" % id
	return ""
