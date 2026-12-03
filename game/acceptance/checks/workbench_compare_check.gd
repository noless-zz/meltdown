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
## the template's card box, and the lines must name the shield's number. One
## screenshot of the card is saved (skipped on a headless display). Whether
## the comparison reads at a glance stays a headset check.

const CHECK: String = "workbench_compare"
const ROOM_CHECK: GDScript = preload("res://acceptance/checks/hub_room_check.gd")
const PROFILE_FILE: String = "user://meltdown_acceptance_workbench_compare_profile.json"
const FITTING_FILE: String = "user://meltdown_acceptance_workbench_compare_fitting.json"
const STATION: String = "craft"
const KIND: String = "shield"
## The number a shield's comparison must name.
const STAT: String = "max_shield"


static func judges() -> Dictionary[String, Callable]:
	return {CHECK: _judge}


static func _judge(step: AcceptanceStep, runner: AcceptanceRunner, measurements: Dictionary) -> Array:
	if not runner.flown():
		return [AcceptanceReport.RESULT_FAIL, "no replay was flown"]
	var main: Node = runner.main
	var level_start: LevelStart = main.get("level_start") as LevelStart
	var hub: HubWiring = main.get("hub") as HubWiring
	if level_start == null or hub == null or level_start.run == null or not level_start.run.active():
		return [AcceptanceReport.RESULT_FAIL, "the scene flies no run"]
	_remove_scratch()
	level_start.run.store = ProfileStore.new(PROFILE_FILE)
	level_start.run.ship.fittings = FittingStore.new(FITTING_FILE)
	var verdict: Array = [AcceptanceReport.RESULT_FAIL, "the hub did not open"]
	if hub.open_for(level_start.run):
		var arrival: String = ROOM_CHECK.wait_for_arrival(main, hub)
		verdict = _compare(runner, step.id, hub, measurements) if arrival == "" \
			else [AcceptanceReport.RESULT_FAIL, arrival]
	if hub.is_open():
		hub.close()
	_remove_scratch()
	return verdict


static func _compare(runner: AcceptanceRunner, step_id: String, hub: HubWiring, measurements: Dictionary) -> Array:
	if hub.stations == null:
		return [AcceptanceReport.RESULT_FAIL, "the hub opened on the flat panel, not the stations"]
	if not AcceptanceCraftAndFitCheck.choose_station(runner.main, hub, STATION):
		return [AcceptanceReport.RESULT_FAIL, "the stick and A did not take the Workbench into use"]
	hub.stations.advance(HubStations.SETTLE_SECONDS)
	var view: HubTreeView = hub.stations.tree_view(STATION)
	if view == null:
		return [AcceptanceReport.RESULT_FAIL, "the Workbench draws no tree"]
	var model: HubModel = hub.text.model
	for id: String in HubCraftTree.order(model):
		if _kind_of(model, id) == KIND:
			AcceptanceBenchPick.point_at(runner.main, hub, id)  # Flips to its branch and points (#1771).
			hub.stations.advance(HubStations.SETTLE_SECONDS)
			break
	var node: String = view.selected_node
	measurements["node"] = node
	if _kind_of(model, node) != KIND:
		return [AcceptanceReport.RESULT_FAIL, "the stick and aim never selected a %s upgrade on the Workbench" % KIND]
	var card: HubItemCardView = view.picture.card
	measurements["compare"] = card.compared()
	measurements["card"] = card.words()
	var problem: String = card_problem(card, HubCardCompare.lines(model, node),
		model.config.words.effect(STAT, "").strip_edges())
	if problem != "":
		return [AcceptanceReport.RESULT_FAIL, problem]
	measurements["screenshot"] = _screenshot(runner, step_id)
	return [AcceptanceReport.RESULT_PASS, "%s's card compares: %s" % [node, card.compared()]]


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


## Draws the frame and saves the card; returns the path, or why there is none.
static func _screenshot(runner: AcceptanceRunner, step_id: String) -> String:
	if DisplayServer.get_name() == "headless":
		return "skipped: headless display, nothing is drawn"
	RenderingServer.force_draw(true, 0.0)
	var got: Variant = runner.screenshots.grab.call() if runner.screenshots.grab.is_valid() else "nothing to take it with"
	if not got is Image:
		return "skipped: %s" % str(got)
	var folder: String = runner.screenshots.dir.path_join(CHECK)
	DirAccess.make_dir_recursive_absolute(folder)
	var path: String = folder.path_join("%s_card.png" % step_id)
	var error: Error = (got as Image).save_png(path)
	return path if error == OK else "skipped: cannot write %s: %s" % [path, error_string(error)]


static func _kind_of(model: HubModel, id: String) -> String:
	return model.tree.get_upgrade(id).kind if model.tree.has_upgrade(id) else ""


static func _remove_scratch() -> void:
	for path: String in [PROFILE_FILE, FITTING_FILE]:
		for each: String in [path, SafeFileWrite.temp_path(path)]:
			if FileAccess.file_exists(each):
				DirAccess.remove_absolute(each)
