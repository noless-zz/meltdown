extends RefCounted

## The `workbench_compare` check (#1744, playtest follow-up of #1709, CRW-2,
## CRF-3, CRF-4, DEV-1, decision record 0005): the Workbench's card says what
## an upgrade changes against what is fitted and against the default ship. In
## `suites/m6/base.json`:
##
##     {"id": "workbench_compare", "run": 12345, "replay": "res://...craft_and_fit_idle.replay",
##      "profile": "res://acceptance/fittings/craft_and_fit_profile.json",
##      "checks": ["no_script_errors", "workbench_compare"]}
##
## After the replay the hub opens on the run with the profile and fitting in
## scratch files, as `workbench_look_check.gd` does. Scripted stick and A
## presses take the Workbench into use, and the stick flips to the first
## shield upgrade's branch and the aim points at it, as a pilot would (#1771). Its card must draw the comparison
## row with the lines `HubCardCompare.lines` gives (worked out in `meta/`), in
## the template's card box, and the lines must name the shield's number. The
## screen and its card are photographed after a few drawn frames (#2717); the
## screen, its title and the card's words must not be one flat colour in the
## picture (`AcceptanceStationShot`), and a headless display takes and judges
## none. Whether the comparison reads at a glance stays a headset check.

const CHECK: String = "workbench_compare"
const PROFILE_FILE: String = "user://meltdown_acceptance_workbench_compare_profile.json"
const FITTING_FILE: String = "user://meltdown_acceptance_workbench_compare_fitting.json"
const STATION: String = "craft"
const KIND: String = "shield"
## The number a shield's comparison must name.
const STAT: String = "max_shield"


static func judges() -> Dictionary[String, Callable]:
	return {CHECK: _judge}


static func frame_work() -> Dictionary[String, Callable]:
	return {CHECK: _start}


static func _start(step: AcceptanceStep, runner: AcceptanceRunner, frames: AcceptanceFrameHook) -> void:
	var base: AcceptanceDrawnBase = AcceptanceDrawnBase.open(CHECK, runner, frames, PROFILE_FILE, FITTING_FILE)
	base.run(frames, [_compare.bind(base), _shoot.bind(base, step.id)] as Array[Callable])


static func _judge(_step: AcceptanceStep, runner: AcceptanceRunner, measurements: Dictionary) -> Array:
	return AcceptanceDrawnBase.judge(CHECK, runner, measurements)


## The Workbench on the shield's node, its card comparing it.
static func _compare(base: AcceptanceDrawnBase) -> String:
	var main: Node = base.runner.main
	var hub: HubWiring = base.hub
	var measurements: Dictionary = base.measured
	if hub.stations == null:
		return "the hub opened on the flat panel, not the stations"
	if not AcceptanceCraftAndFitCheck.choose_station(main, hub, STATION):
		return "the stick and A did not take the Workbench into use"
	hub.stations.advance(HubStations.SETTLE_SECONDS)
	var view: HubTreeView = hub.stations.tree_view(STATION)
	if view == null:
		return "the Workbench draws no tree"
	var model: HubModel = hub.text.model
	for id: String in HubCraftTree.order(model):
		if _kind_of(model, id) == KIND:
			AcceptanceBenchPick.point_at(main, hub, id)  # Flips to its branch and points (#1771).
			hub.stations.advance(HubStations.SETTLE_SECONDS)
			break
	var node: String = view.selected_node
	measurements["node"] = node
	if _kind_of(model, node) != KIND:
		return "the stick and aim never selected a %s upgrade on the Workbench" % KIND
	var card: HubItemCardView = view.picture.card
	measurements["compare"] = card.compared()
	measurements["card"] = card.words()
	var problem: String = card_problem(card, HubCardCompare.lines(model, node),
		model.config.words.effect(STAT, "").strip_edges())
	if problem != "":
		return problem
	base.summary = "%s's card compares: %s" % [node, card.compared()]
	return ""


## Photographs the screen and its card; the problem with the picture, or "".
static func _shoot(base: AcceptanceDrawnBase, step_id: String) -> String:
	return AcceptanceStationShot.shoot(base, CHECK, "%s_card.png" % step_id, STATION, "card")


## What is wrong with `card`'s comparison, or "": it must show the lines
## `wanted` gives (the first of them at least, should the card be short of
## room), in a row of its own inside the template's card box, and they must
## name `stat_word`.
static func card_problem(card: HubItemCardView, wanted: Array[String], stat_word: String) -> String:
	if wanted.is_empty():
		return "the upgrade has nothing to compare"
	var shown: Array[String] = card.compared()
	if shown.is_empty() or shown != wanted.slice(0, shown.size()):
		return "the card compares %s, the caption %s" % [card.compared(), wanted]
	if not shown.any(func(line: String) -> bool: return line.contains(stat_word)):
		return "no comparison line shown names \"%s\": %s" % [stat_word, shown]
	var box: Rect2 = HubStationTemplate.card_rect(HubStationTemplate.load_file()).grow(0.0001)
	for row: Dictionary in card.rows():
		if row["kind"] != "compare":
			continue
		if float(row["top"]) - float(row["bottom"]) <= 0.0:
			return "the card's compare row has no height"
		if float(row["top"]) > box.end.y or float(row["bottom"]) < box.position.y:
			return "the card's compare row leaves the template's card box"
		return ""
	return "the card has no compare row"


static func _kind_of(model: HubModel, id: String) -> String:
	return model.tree.get_upgrade(id).kind if model.tree.has_upgrade(id) else ""
