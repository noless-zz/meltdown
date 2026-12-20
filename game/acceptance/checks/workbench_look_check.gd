extends RefCounted

## The `workbench_look` check (#1556, CRW-2, GFX-2, DEV-1, decision record
## 0005): the Workbench's tech tree fills its screen. In `suites/m6/base.json`:
##
##     {"id": "workbench_look", "run": 12345, "replay": "res://...craft_and_fit_idle.replay",
##      "profile": "res://acceptance/fittings/craft_and_fit_profile.json",
##      "checks": ["no_script_errors", "workbench_look"]}
##
## After the replay the hub opens on the run with the profile and fitting in
## scratch files, as `workbench_tree_check.gd` does. Scripted stick and A
## presses take the Workbench into use. With it settled forward the picture
## must paint at least the look file's `min_picture_share` of the station
## template's picture side (bands count only where they stand out by
## `min_band_contrast`), its nodes at least `min_node_share`, no card line may
## be taller than the node or the card icon it describes, the card (#1647)
## must stand in the template's box with its rows in order (`HubItemCardView.ROWS`), name the
## selected node and carry its need icons, no row of words may show beside the
## title, every node's icon must subtend at least `min_icon_deg` from the seat
## and every node's pick target the template's `min_target_deg`. Whether the
## tree and card read at a glance stays a headset check.
##
## Each branch band wide enough for its name carries it at its foot (#1709's
## legend); the names read go into the measurements.
##
## Then the confirm and back cues (#1663): in right- and left-handed mode both
## stand in the template's one cue place, naming A and then X
## (`AcceptanceStationCuesLook`).
##
## Last, the stick steps down to a node short of a component, whose card must
## show at least one source for it (#1559, `AcceptanceWorkbenchSources`). It is
## photographed there after a few drawn frames (#2717): the screen, its title
## and the card's words must not be one flat colour in the picture
## (`AcceptanceStationShot`); a headless display takes and judges none.

const CHECK: String = "workbench_look"
const PROFILE_FILE: String = "user://meltdown_acceptance_workbench_look_profile.json"
const FITTING_FILE: String = "user://meltdown_acceptance_workbench_look_fitting.json"
const STATION: String = "craft"


static func judges() -> Dictionary[String, Callable]:
	return {CHECK: _judge}


static func frame_work() -> Dictionary[String, Callable]:
	return {CHECK: _start}


static func _start(step: AcceptanceStep, runner: AcceptanceRunner, frames: AcceptanceFrameHook) -> void:
	var base: AcceptanceDrawnBase = AcceptanceDrawnBase.open(CHECK, runner, frames, PROFILE_FILE, FITTING_FILE)
	base.run(frames, [_look.bind(base), _shoot.bind(base, step.id)] as Array[Callable])


static func _judge(_step: AcceptanceStep, runner: AcceptanceRunner, measurements: Dictionary) -> Array:
	return AcceptanceDrawnBase.judge(CHECK, runner, measurements)


## Everything asked of the filled screen, left on the node short of a component.
static func _look(base: AcceptanceDrawnBase) -> String:
	var main: Node = base.runner.main
	var hub: HubWiring = base.hub
	var measurements: Dictionary = base.measured
	if hub.stations == null:
		return "the hub opened on the flat panel, not the stations"
	if not AcceptanceCraftAndFitCheck.choose_station(main, hub, STATION):
		return "the stick and A did not take the Workbench into use"
	hub.stations.advance(HubStations.SETTLE_SECONDS)
	var view: HubTreeView = hub.stations.tree_view(STATION)
	var model: HubModel = hub.text.model
	var size: float = model.config.craft_tree.node_size_m
	var named: String = model.tree.get_upgrade(view.selected_node).display_name \
		if view != null and model.tree.has_upgrade(view.selected_node) else ""
	var problem: String = screen_problem(hub.stations, view, named, size)
	if problem != "":
		return problem
	var picture: HubTreePicture = view.picture
	measurements["picture_share"] = snappedf(picture.picture_share, 0.001)
	measurements["min_picture_share"] = picture.min_picture_share()
	measurements["node_share"] = snappedf(picture.node_share, 0.001)
	measurements["min_node_share"] = picture.min_node_share()
	var contrasts: Dictionary = {}
	for branch: String in picture.band_contrasts():
		contrasts[branch] = snappedf(picture.band_contrasts()[branch], 0.01)
	measurements["band_contrast"] = contrasts
	measurements["node_m"] = size
	measurements["card"] = picture.card.words()
	measurements["card_rows"] = picture.card.rows().map(func(row: Dictionary) -> String: return row["kind"])
	measurements["card_line_m"] = snappedf(picture.card.line_m(), 0.0001)
	measurements["cost_icons"] = picture.card.cost_icons.size()
	var legend: Dictionary[String, Dictionary] = picture.legend()
	measurements["legend"] = legend.keys().map(func(branch: String) -> String: return legend[branch]["text"])
	if legend.is_empty():
		return "no branch band on the Workbench carries its name"
	var least: float = icon_deg(view, hub.room)
	measurements["icon_deg"] = snappedf(least, 0.01)
	if least < picture.min_icon_deg():
		return "a node's icon is %.2f° from the seat, the look file asks %.2f°" % [
			least, picture.min_icon_deg()]
	var target: float = target_deg(view, hub.room, model.config.craft_tree.pick_radius_m * 2.0)
	var wanted: float = HubStationTemplate.load_file()["min_target_deg"]
	measurements["target_deg"] = snappedf(target, 0.01)
	if target < wanted:
		return "a node's pick target is %.2f° from the seat, the template asks %.2f°" % [
			target, wanted]
	var cues: String = AcceptanceStationCuesLook.problem(main, hub.stations, STATION, measurements)  # #1663, both hands.
	if cues != "":
		return cues
	var sources: String = AcceptanceWorkbenchSources.problem(main, hub, view, measurements)  # #1559.
	if sources != "":
		return sources
	base.summary = "the tree paints %.2f of the picture side (at least %.2f asked), card %s" % [
		picture.picture_share, picture.min_picture_share(), picture.card.words()]
	return ""


## Photographs the tree; the problem with the picture, or "".
static func _shoot(base: AcceptanceDrawnBase, step_id: String) -> String:
	return AcceptanceStationShot.shoot(base, CHECK, "%s_tree.png" % step_id, STATION, "tree")


## What is wrong with the Workbench's filled screen, or "": the picture's own
## measures (`HubTreePicture.problem`), the card's rows in order inside
## the template's box, `named` first on the card with its need icons, no row
## of words beside the title and no word on the tree outside the card.
static func screen_problem(stations: HubStations, view: HubTreeView, named: String, size: float) -> String:
	if view == null or not view.visible or view.nodes.is_empty():
		return "the Workbench draws no tree"
	var problem: String = view.picture.problem(size)
	if problem != "":
		return problem
	var card: HubItemCardView = view.picture.card
	var kinds: Array[String] = []
	for row: Dictionary in card.rows():
		kinds.append(row["kind"])
	if kinds != HubItemCardView.ROWS:
		return "the card's rows are %s, not %s" % [kinds, HubItemCardView.ROWS]
	var box: Rect2 = HubStationTemplate.card_rect(HubStationTemplate.load_file()).grow(0.0001)
	for row: Dictionary in card.rows():
		if float(row["top"]) > box.end.y or float(row["bottom"]) < box.position.y:
			return "the card's %s row leaves the template's card box" % row["kind"]
	if named == "" or card.words().is_empty() or card.words()[0] != named:
		return "the card reads %s, the selected node is %s" % [card.words(), named]
	if view.states.get(view.selected_node, "") != HubTreeView.BUILT and card.cost_icons.is_empty():
		return "the selected node's cost is drawn with no component icons"
	if stations.texts().size() != 1:
		return "the screen still shows rows of words: %s" % [stations.texts()]
	for found: Node in view.find_children("*", "Label3D", true, false):
		var label: Label3D = found as Label3D
		if HubScreenMeasure.shown_under(label, view) and label.text.strip_edges() != "" and not card.is_ancestor_of(label) \
				and not view.picture.legends.values().has(label):  # The branches' names (#1709).
			return "\"%s\" is written on the tree outside the card" % label.text
	return ""


## The angle the smallest node icon subtends from `seat`'s origin.
static func icon_deg(view: HubTreeView, seat: Node) -> float:
	var least: float = INF
	for id: String in view.nodes:
		var icon: HubIcon = view.nodes[id].get_node("Icon") as HubIcon
		var at: Transform3D = HubScreenMeasure.from_seat(icon, seat)
		least = minf(least, HubScreenMeasure.angle_deg(icon.size_m * at.basis.get_scale().y, at.origin.length()))
	return least


## The angle the smallest node's pick target, `across` metres on the face,
## subtends from `seat`'s origin.
static func target_deg(view: HubTreeView, seat: Node, across: float) -> float:
	var least: float = INF
	for id: String in view.nodes:
		var at: Transform3D = HubScreenMeasure.from_seat(view.nodes[id], seat)
		least = minf(least, HubScreenMeasure.angle_deg(across * at.basis.get_scale().y, at.origin.length()))
	return least
