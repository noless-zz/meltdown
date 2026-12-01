extends RefCounted

## The `logbook_look` check (#1558, part of playtest #1539, CRW-2, DEV-1,
## decision record 0005): the Logbook's gauges fill the station template's
## picture side. In `suites/m6/base.json`:
##
##     {"id": "logbook_look", "run": 12345, "replay": "res://...craft_and_fit_idle.replay",
##      "profile": "res://acceptance/fittings/hub_boards_profile.json",
##      "checks": ["no_script_errors", "logbook_look"]}
##
## After the replay the hub opens on the run with the profile (six runs, two
## won) and fitting in scratch files, as `crew_look_check.gd` does. Scripted
## stick and A presses take the Logbook into use. With the station settled
## forward: a gauge per counter; the gauges' share of the picture side at least
## the look file's `min_picture_share`; no number or caption taller than the
## icon it describes; each gauge's words its number and one caption; the
## card's rows in order inside the template's card box, naming the selected
## counter; no row of words on the screen beside its title; each counter's
## icon at least the look file's `min_icon_deg` from the seat. One screenshot
## is saved (skipped on a headless display). Whether the gauges read at a
## glance stays a headset check.
##
## Then the confirm and back cues (#1663) in both hand modes
## (`AcceptanceStationCuesLook`).

const CHECK: String = "logbook_look"
const ROOM_CHECK: GDScript = preload("res://acceptance/checks/hub_room_check.gd")
const SHIP_CHECK: GDScript = preload("res://acceptance/checks/fitting_ship_check.gd")
const PROFILE_FILE: String = "user://meltdown_acceptance_logbook_look_profile.json"
const FITTING_FILE: String = "user://meltdown_acceptance_logbook_look_fitting.json"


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
	if hub.stations == null:
		return [AcceptanceReport.RESULT_FAIL, "the hub opened on the flat panel, not the stations"]
	if not AcceptanceCraftAndFitCheck.choose_station(runner.main, hub, HubBoard.LOG_STATION):
		return [AcceptanceReport.RESULT_FAIL, "the stick and A did not take the Logbook into use"]
	hub.stations.advance(HubStations.SETTLE_SECONDS)
	var view: HubBoardView = hub.stations.board_view(HubBoard.LOG_STATION)
	var picture: HubLogPicture = HubLogPicture.of(view)
	if picture == null:
		return [AcceptanceReport.RESULT_FAIL, "the Logbook has no picture"]
	measurements["gauges"] = view.items.keys()
	measurements["picture_share"] = snappedf(picture.picture_share, 0.001)
	measurements["min_picture_share"] = picture.min_picture_share()
	measurements["icon_m"] = snappedf(picture.icon_m, 0.0001)
	measurements["card"] = picture.card.words()
	var problem: String = screen_problem(hub.stations, view, hub.text.model)
	if problem == "":
		var deg: float = icon_deg(view, hub.room)
		measurements["icon_deg"] = snappedf(deg, 0.01)
		if deg < picture.min_icon_deg():
			problem = "a counter's icon is %.2f° from the seat, the look file asks %.2f°" % [deg, picture.min_icon_deg()]
	if problem != "":
		return [AcceptanceReport.RESULT_FAIL, problem]
	var cues: String = AcceptanceStationCuesLook.problem(runner.main, hub.stations, HubBoard.LOG_STATION, measurements)
	if cues != "":
		return [AcceptanceReport.RESULT_FAIL, cues]
	measurements["screenshot"] = SHIP_CHECK._screenshot(runner, step_id, "logbook")
	return [AcceptanceReport.RESULT_PASS, "%d gauges cover %.2f of the picture side (at least %.2f asked), card %s" %
		[view.items.size(), picture.picture_share, picture.min_picture_share(), picture.card.words()]]


## What is wrong with the Logbook's filled screen for `model`, or "".
static func screen_problem(stations: HubStations, view: HubBoardView, model: HubModel) -> String:
	var picture: HubLogPicture = HubLogPicture.of(view)
	if view == null or picture == null or not view.visible:
		return "the Logbook draws no gauges"
	var problem: String = picture.problem(view)
	if problem != "":
		return problem
	if view.items.size() != ProfileStats.KEYS.size():
		return "drew %s for %d counters" % [view.items.keys(), ProfileStats.KEYS.size()]
	var kinds: Array[String] = []
	var box: Rect2 = HubStationTemplate.card_rect(HubStationTemplate.load_file()).grow(0.0001)
	for row: Dictionary in picture.card.rows():
		kinds.append(row["kind"])
		if float(row["top"]) > box.end.y or float(row["bottom"]) < box.position.y:
			return "the card's %s row leaves the template's card box" % row["kind"]
	if kinds != HubItemCardView.ROWS:
		return "the card's rows are %s, not %s" % [kinds, HubItemCardView.ROWS]
	var key: String = view.selected_item.trim_prefix(HubBoard.STATS_PREFIX)
	var said: String = model.config.words.row(HubWords.STATS_ROW_PREFIX + key, {"count": int(model.stats().get(key, 0))})
	if picture.card.words().is_empty() or picture.card.words()[0] != said:
		return "the card reads %s, the selected gauge is %s" % [picture.card.words(), view.selected_item]
	if stations.texts().size() != 1:
		return "the screen still shows rows of words: %s" % [stations.texts()]
	for id: String in view.items:
		var counter: String = id.trim_prefix(HubBoard.STATS_PREFIX)
		var words: Array[String] = view.item_texts(id)
		if words != [str(int(model.stats().get(counter, 0))), model.config.boards.log_captions.get(counter, "")]:
			return "gauge %s reads %s, not its number and one caption" % [id, words]
	return ""


## How large the smallest counter icon is from `seat`'s origin, in degrees.
static func icon_deg(view: HubBoardView, seat: Node) -> float:
	var least: float = INF
	for id: String in view.items:
		var icon: HubIcon = view.items[id].get_node_or_null(HubLogFigure.ICON) as HubIcon
		if icon == null:
			continue
		var at: Transform3D = HubScreenMeasure.in_space_of(icon, seat)
		least = minf(least, HubScreenMeasure.angle_deg(icon.size_m * at.basis.get_scale().y, at.origin.length()))
	return least


static func _remove_scratch() -> void:
	for path: String in [PROFILE_FILE, FITTING_FILE]:
		for each: String in [path, SafeFileWrite.temp_path(path)]:
			if FileAccess.file_exists(each):
				DirAccess.remove_absolute(each)
