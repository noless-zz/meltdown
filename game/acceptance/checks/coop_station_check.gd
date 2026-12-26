extends RefCounted

## The `coop_station` check (#2297, MP-4, MP-5, CRW-2, decision record 0005):
## the base's Co-op station opens and shows its screens. In `suites/m5.json`:
##
##     {"id": "coop_station", "run": 12345, "replay": "res://...craft_and_fit_idle.replay",
##      "checks": ["no_script_errors", "coop_station"]}
##
## After the replay the hub opens on the run, as `crew_look_check.gd` does.
## Scripted stick and A presses take the Co-op station into use; its screen
## must show the first screen's rows (host, join with a code, the games on
## this network), and one screenshot is saved. Then A on Host: the screen must
## show the lobby with this player in it, the ready row and a tile saying that
## friendly fire is off. A on the friendly fire row must turn that tile to on
## (#2744), and a second screenshot is saved. Leaving the lobby brings the first screen back. No
## run is launched and the profile and fitting are not written (MP-2).
## Screenshots are skipped on a headless display; whether the station reads
## at a glance and the letter pad is easy to hit stays a headset check.

const CHECK: String = "coop_station"
const ROOM_CHECK: GDScript = preload("res://acceptance/checks/hub_room_check.gd")
const SHIP_CHECK: GDScript = preload("res://acceptance/checks/fitting_ship_check.gd")
const STATION: String = "coop"
const PROFILE_FILE: String = "user://meltdown_acceptance_coop_station_profile.json"
const FITTING_FILE: String = "user://meltdown_acceptance_coop_station_fitting.json"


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
	var written: bool = FileAccess.file_exists(PROFILE_FILE) or FileAccess.file_exists(FITTING_FILE)
	if hub.is_open():
		hub.close()
	_remove_scratch()
	if verdict[0] == AcceptanceReport.RESULT_PASS and written:
		return [AcceptanceReport.RESULT_FAIL, "the Co-op station wrote the profile or the fitting"]
	return verdict


static func _look(runner: AcceptanceRunner, step_id: String, hub: HubWiring, measurements: Dictionary) -> Array:
	if hub.stations == null:
		return [AcceptanceReport.RESULT_FAIL, "the hub opened on the flat panel, not the stations"]
	if not AcceptanceBaseWalk.choose_station(runner.main, hub, STATION):
		return [AcceptanceReport.RESULT_FAIL, "the stick and A did not take the Co-op station into use"]
	hub.stations.advance(HubStations.SETTLE_SECONDS)
	var first: Array[String] = hub.stations.texts()
	measurements["first_screen"] = first
	measurements["screenshot_first"] = SHIP_CHECK._screenshot(runner, step_id, "coop_first")
	for wanted: String in [_label(hub, "host"), _label(hub, "type_code")]:
		if not _shows(first, wanted):
			return [AcceptanceReport.RESULT_FAIL, "the first screen shows %s, not %s" % [first, wanted]]
	# The shipped settings name the owner's room server; a nightly check must not
	# register rooms there, so this lobby stays on the local network.
	hub.coop.server_address = ""
	if not AcceptanceBaseWalk.press_in_station(runner.main, hub, _row(CoopStationRows.HOST)):
		return [AcceptanceReport.RESULT_FAIL, "A on Host did nothing"]
	hub.stations.advance(HubStations.SETTLE_SECONDS)
	var lobby: Array[String] = hub.stations.texts()
	measurements["lobby_screen"] = lobby
	if hub.coop.screen() != CoopStationRows.LOBBY or not _shows(lobby, _label(hub, "mark_ready")):
		return [AcceptanceReport.RESULT_FAIL, "after Host the screen shows %s" % [lobby]]
	var rule: Array[String] = _rule_tile(hub)
	if rule != [_label(hub, "friendly_fire_off")]:
		return [AcceptanceReport.RESULT_FAIL, "the lobby opens with the friendly fire tile reading %s" % [rule]]
	if not AcceptanceBaseWalk.press_in_station(runner.main, hub, _row(CoopStationRows.FRIENDLY_FIRE)):
		return [AcceptanceReport.RESULT_FAIL, "A on the friendly fire row did nothing"]
	hub.stations.advance(HubStations.SETTLE_SECONDS)
	rule = _rule_tile(hub)
	measurements["friendly_fire_tile"] = rule
	measurements["friendly_fire_screen"] = hub.stations.texts()
	measurements["screenshot_lobby"] = SHIP_CHECK._screenshot(runner, step_id, "coop_lobby")
	if rule != [_label(hub, "friendly_fire_on")]:
		return [AcceptanceReport.RESULT_FAIL, "after A on friendly fire its tile reads %s" % [rule]]
	if not AcceptanceBaseWalk.press_in_station(runner.main, hub, _row(CoopStationRows.LEAVE)):
		return [AcceptanceReport.RESULT_FAIL, "A on Leave did nothing"]
	if hub.coop.screen() != CoopStationRows.MENU or not hub.is_open():
		return [AcceptanceReport.RESULT_FAIL, "leaving the lobby showed %s" % hub.coop.screen()]
	return [AcceptanceReport.RESULT_PASS, "the Co-op station shows its first screen and the host's lobby"]


## What the lobby's friendly fire tile says, as drawn on the station's board.
static func _rule_tile(hub: HubWiring) -> Array[String]:
	var board: HubBoardView = hub.stations.board_view(STATION)
	return board.item_texts("friendly_fire") if board != null else [] as Array[String]


## Whether `texts` (a screen's lines) holds `wanted`, the selected row's "> " mark aside.
static func _shows(texts: Array[String], wanted: String) -> bool:
	return texts.has(wanted) or texts.has("> " + wanted)


static func _row(action: String) -> Dictionary:
	return {"action": HubText.ACTION_OUTSIDE, "station": STATION, "do": action}


static func _label(hub: HubWiring, key: String) -> String:
	return str(hub.coop.rows_maker.labels.get(key, key))


static func _remove_scratch() -> void:
	for path: String in [PROFILE_FILE, FITTING_FILE]:
		for each: String in [path, SafeFileWrite.temp_path(path)]:
			if FileAccess.file_exists(each):
				DirAccess.remove_absolute(each)
