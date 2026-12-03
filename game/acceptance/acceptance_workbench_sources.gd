class_name AcceptanceWorkbenchSources
extends RefCounted

## The from row's part of the `workbench_look` check (#1559, CRF-1, CRF-7,
## CRW-2, DEV-1): with the Workbench in use, the aim points at the tree's
## nodes in order, flipping its pages with the stick (#1771), as a pilot
## would, to the first node whose card marks a component short, and that
## card must show at least one source for it, an icon and a caption, read
## from the shipped data, not the "No source" warning. What it read goes into
## `measurements["sources"]`.

## Far more nodes than the shipped tree has, so every node is passed.
const MOST_STEPS: int = 60


## What is wrong with the from row, or "".
static func problem(main: Node, hub: HubWiring, view: HubTreeView, measurements: Dictionary) -> String:
	var card: HubItemCardView = view.picture.card
	for node: String in HubCraftTree.order(hub.text.model).slice(0, MOST_STEPS):
		if not AcceptanceBenchPick.point_at(main, hub, node):
			return "the aim could not select %s on the Workbench" % node
		hub.stations.advance(HubStations.SETTLE_SECONDS)
		if card.visible and card.have_marks().any(func(mark: Dictionary) -> bool: return mark["short"]):
			return _short_problem(card, view.selected_node, measurements)
	return "no node on the Workbench showed a component short, so no source could be seen"


static func _short_problem(card: HubItemCardView, node: String, measurements: Dictionary) -> String:
	var lines: Array[Dictionary] = card.sources.shown()
	measurements["sources_node"] = node
	measurements["sources"] = lines.map(func(line: Dictionary) -> String:
		return "%s: %s" % [line["component"], line["caption"]])
	for line: Dictionary in lines:
		if not line["missing"] and not (line["icon"] as Dictionary).is_empty() and str(line["caption"]) != "":
			return ""
	return "%s's card marks a component short but shows no source for it: %s" % [node, measurements["sources"]]
