extends RefCounted

## The `workbench_tree` check (#1367, CRF-3, CRF-6, CRW-2, DEV-6, decision
## record 0005), lane-c's file under `acceptance/checks/`. In `suites/m6/base.json`:
##
##     {"id": "workbench_tree", "run": 12345, "replay": "res://...craft_and_fit_idle.replay",
##      "profile": "res://acceptance/fittings/craft_and_fit_profile.json",
##      "checks": ["no_script_errors", "workbench_tree"]}
##
## After the replay the hub opens on the run (`HubWiring.open_for`) with the
## profile and fitting in scratch files. Scripted stick and A presses take the
## Workbench into use: it must draw the tech tree with edges, nodes that can
## be built and locked ones, the selected node ringed and icons beside its
## detail rows. A on the first weapon the profile can build must build it
## through the Workbench and redraw its node as built. The tree is photographed
## settled forward, before that A and after a few drawn frames (#2717); the
## screen, its title and the card's words must not be one flat colour in it
## (`AcceptanceStationShot`). Seeing at a glance what can be built and what it
## costs stays a headset check.

const CHECK: String = "workbench_tree"
const PROFILE_FILE: String = "user://meltdown_acceptance_workbench_tree_profile.json"
const FITTING_FILE: String = "user://meltdown_acceptance_workbench_tree_fitting.json"
const STATION: String = "craft"


static func judges() -> Dictionary[String, Callable]:
	return {CHECK: _judge}


static func frame_work() -> Dictionary[String, Callable]:
	return {CHECK: _start}


static func _start(step: AcceptanceStep, runner: AcceptanceRunner, frames: AcceptanceFrameHook) -> void:
	var base: AcceptanceDrawnBase = AcceptanceDrawnBase.open(CHECK, runner, frames, PROFILE_FILE, FITTING_FILE)
	base.run(frames, [_tree.bind(base), _shoot.bind(base, step.id), _build.bind(base)] as Array[Callable])


static func _judge(_step: AcceptanceStep, runner: AcceptanceRunner, measurements: Dictionary) -> Array:
	return AcceptanceDrawnBase.judge(CHECK, runner, measurements)


## The Workbench taken into use, settled forward on its tree.
static func _tree(base: AcceptanceDrawnBase) -> String:
	var hub: HubWiring = base.hub
	if hub.stations == null:
		return "the hub opened on the flat panel, not the stations"
	if not AcceptanceCraftAndFitCheck.choose_station(base.runner.main, hub, STATION):
		return "the stick and A did not take the Workbench into use"
	var view: HubTreeView = hub.stations.tree_view(STATION)
	if view == null or not view.visible:
		return "the Workbench draws no tree"
	base.measured["nodes_drawn"] = view.nodes.size()
	base.measured["edges_drawn"] = view.edge_count
	base.measured["row_icons"] = view.row_icons.size()
	var states: Array = view.states.values()
	if view.edge_count == 0 or not states.has(HubTreeView.READY) or not states.has(HubTreeView.LOCKED):
		return "the tree draws %d edges and states %s" % [view.edge_count, view.states]
	if view.selected_node == "" or view.row_icons.is_empty():
		return "no node is ringed, or its detail rows have no icons"
	hub.stations.advance(HubStations.SETTLE_SECONDS)
	return ""


## A on the first weapon the profile can build.
static func _build(base: AcceptanceDrawnBase) -> String:
	var main: Node = base.runner.main
	var hub: HubWiring = base.hub
	var view: HubTreeView = hub.stations.tree_view(STATION)
	var weapon: String = AcceptanceCraftAndFitCheck.first_weapon(hub.text.model)
	base.measured["built"] = weapon
	if weapon == "" or not AcceptanceCraftAndFitCheck.press_in_station(main, hub, {"action": HubText.ACTION_CRAFT, "id": weapon}):
		return AcceptanceCraftAndFitCheck.no_row(hub, weapon if weapon != "" else "a weapon from the profile's bank")
	if not hub.text.model.profile.crafted.has(weapon) or view.states.get(weapon, "") != HubTreeView.BUILT:
		return "after A %s is not built and drawn built (%s)" % [weapon, view.states.get(weapon, "")]
	base.summary = "tree drew %d nodes and %d edges, %s built and drawn built" % [
		view.nodes.size(), view.edge_count, weapon]
	return ""


## Photographs the tree; the problem with the picture, or "".
static func _shoot(base: AcceptanceDrawnBase, step_id: String) -> String:
	return AcceptanceStationShot.shoot(base, CHECK, "%s_tree.png" % step_id, STATION, "tree")
