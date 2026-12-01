extends RefCounted

## The `locker_look` check (#1669, part 2 of playtest #1641, CRW-2, CRF-4,
## DEV-1, decision record 0005), lane-b's file under `acceptance/checks/`: the
## Parts Locker on the station template, as `fitting_look` covers the bay. In
## `suites/m6/base.json`:
##
##     {"id": "locker_look", "run": 12345, "replay": "res://...craft_and_fit_idle.replay",
##      "profile": "res://acceptance/fittings/hub_boards_profile.json",
##      "checks": ["no_script_errors", "locker_look"]}
##
## After the replay the hub opens on the run with the profile and fitting in
## scratch files, as `hub_boards_check.gd` does. Scripted stick and A presses
## take the Workbench into use, switch it to its Parts Locker and step onto
## the first component. With the station settled forward, the Locker's rows,
## row icons and tiles must keep to the template's picture side and the
## component's card stand in the card box with the template's rows: its name
## and count, where it comes from and what spends it (`HubLocker.card`).
## Every row and tile must subtend the template's `min_target_deg` from the
## seat. One screenshot is saved (skipped on a headless display). Whether it
## reads like the Workbench stays a headset check.
##
## Then the confirm and back cues (#1663): in right- and left-handed mode both
## stand in the template's one cue place, naming A and then X
## (`AcceptanceStationCuesLook`).

const CHECK: String = "locker_look"
const ROOM_CHECK: GDScript = preload("res://acceptance/checks/hub_room_check.gd")
const BOARDS_CHECK: GDScript = preload("res://acceptance/checks/hub_boards_check.gd")
const PROFILE_FILE: String = "user://meltdown_acceptance_locker_look_profile.json"
const FITTING_FILE: String = "user://meltdown_acceptance_locker_look_fitting.json"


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
		verdict = _look(runner, step.id, hub, measurements) if arrival == "" \
			else [AcceptanceReport.RESULT_FAIL, arrival]
	if hub.is_open():
		hub.close()
	_remove_scratch()
	return verdict


static func _look(runner: AcceptanceRunner, step_id: String, hub: HubWiring, measurements: Dictionary) -> Array:
	var main: Node = runner.main
	if hub.stations == null:
		return [AcceptanceReport.RESULT_FAIL, "the hub opened on the flat panel, not the stations"]
	if not AcceptanceCraftAndFitCheck.choose_station(main, hub, HubLocker.STATION):
		return [AcceptanceReport.RESULT_FAIL, "the stick and A did not take the Workbench into use"]
	var switch: Dictionary = {"action": HubText.ACTION_FACE, "face": HubLocker.LOCKER}
	if not AcceptanceCraftAndFitCheck.press_in_station(main, hub, switch):
		return [AcceptanceReport.RESULT_FAIL, "the Workbench has no row that opens the Parts Locker"]
	AcceptanceCraftAndFitCheck._tap(main, {}, AcceptanceCraftAndFitCheck.STICK_DOWN)  # Onto the first component.
	hub.stations.advance(HubStations.SETTLE_SECONDS)
	var view: HubTreeView = hub.stations.tree_view(HubLocker.STATION)
	var screen: HubStationScreen = hub.stations.screen(HubLocker.STATION)
	if view == null or not view.board.visible or not view.board.selected_item.begins_with(HubLocker.ITEM_PREFIX):
		return [AcceptanceReport.RESULT_FAIL, "the Workbench draws no Parts Locker with a component selected"]
	var template: Dictionary = HubStationTemplate.load_file()
	var problem: String = screen_problem(hub.text.model, screen, view, template)
	var card: HubItemCardView = HubStationList.card_of(view)
	measurements["card"] = card.words() if card != null else []
	measurements["tiles"] = view.board.items.size()
	measurements["row_span"] = [snappedf(screen.row_span().x, 0.001), snappedf(screen.row_span().y, 0.001)]
	if problem == "":
		var target: float = HubListMeasure.least_target_deg(screen, view, hub.room)
		measurements["target_deg"] = snappedf(target, 0.01)
		if target < float(template["min_target_deg"]):
			problem = "a row or tile is %.2f° from the seat, the template asks %.2f°" % [target, template["min_target_deg"]]
	if problem != "":
		return [AcceptanceReport.RESULT_FAIL, problem]
	var cues: String = AcceptanceStationCuesLook.problem(runner.main, hub.stations, HubLocker.STATION, measurements)  # #1663, both hands.
	if cues != "":
		return [AcceptanceReport.RESULT_FAIL, cues]
	measurements["screenshot"] = BOARDS_CHECK._screenshot(runner, step_id, "locker_look")
	return [AcceptanceReport.RESULT_PASS, "%d tiles on the picture side, card %s" % [view.board.items.size(), card.words()]]


## What is wrong with the Locker on the template, or "": the list's own
## measures (`HubListMeasure.problem`) and a card that does not say the
## selected component's name and count, where it comes from and what spends it.
static func screen_problem(model: HubModel, screen: HubStationScreen, view: HubTreeView, template: Dictionary) -> String:
	var problem: String = HubListMeasure.problem(screen, view, template)
	if problem != "":
		return problem
	var id: String = view.board.selected_item.trim_prefix(HubLocker.ITEM_PREFIX)
	var wanted: Dictionary = HubLocker.card(model, id)
	var shown: Array[String] = HubStationList.card_of(view).words()
	if wanted.is_empty() or shown != [wanted["name"], wanted["needs_text"], wanted["have_text"]]:
		return "the card reads %s for %s" % [shown, id]
	return ""


static func _remove_scratch() -> void:
	for path: String in [PROFILE_FILE, FITTING_FILE]:
		for each: String in [path, SafeFileWrite.temp_path(path)]:
			if FileAccess.file_exists(each):
				DirAccess.remove_absolute(each)
