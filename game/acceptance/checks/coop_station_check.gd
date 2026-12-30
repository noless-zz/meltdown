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
## show the lobby with this player in it, the ready row and tiles saying that a
## new run will be launched and friendly fire is off. A on the row of a team run
## kept in a file of the step's own (#3211) and on the friendly fire row (#2744)
## must change those tiles, and a second screenshot is saved. Leaving the lobby
## brings the first screen back. No run is launched, the kept run stays, and the
## profile and fitting are not written (MP-2).
## Screenshots are skipped on a headless display; whether the station reads
## at a glance and the letter pad is easy to hit stays a headset check.

const CHECK: String = "coop_station"
const SHIP_CHECK: GDScript = preload("res://acceptance/checks/fitting_ship_check.gd")
const STATION: String = "coop"
const PROFILE_FILE: String = "user://meltdown_acceptance_coop_station_profile.json"
const FITTING_FILE: String = "user://meltdown_acceptance_coop_station_fitting.json"
const KEPT_FILE: String = "user://meltdown_acceptance_coop_station_run.json"
const KEPT_SEED: int = 3211


static func judges() -> Dictionary[String, Callable]:
	return {CHECK: _judge}


static func frame_work() -> Dictionary[String, Callable]:
	return {CHECK: _start}


## In steps with drawn frames between, so each picture has its words (#3232).
static func _start(step: AcceptanceStep, runner: AcceptanceRunner, frames: AcceptanceFrameHook) -> void:
	var base: AcceptanceDrawnBase = AcceptanceDrawnBase.open(CHECK, runner, frames, PROFILE_FILE, FITTING_FILE)
	var steps: Array[Callable] = AcceptancePicture.show_and_take(base, SHIP_CHECK.SHOT_FOLDER, "%s_coop_first.png" % step.id,
		"screenshot_first", _open_station.bind(base))
	steps.append_array(AcceptancePicture.show_and_take(base, SHIP_CHECK.SHOT_FOLDER, "%s_coop_lobby.png" % step.id,
		"screenshot_lobby", _host.bind(base)))
	steps.append(_leave_lobby.bind(base))
	base.run(frames, steps)


static func _judge(_step: AcceptanceStep, runner: AcceptanceRunner, measurements: Dictionary) -> Array:
	return AcceptanceDrawnBase.judge(CHECK, runner, measurements)


static func _open_station(base: AcceptanceDrawnBase) -> String:
	var hub: HubWiring = base.hub
	if hub.stations == null:
		return "the hub opened on the flat panel, not the stations"
	if not AcceptanceBaseWalk.choose_station(base.runner.main, hub, STATION):
		return "the stick and A did not take the Co-op station into use"
	hub.stations.advance(HubStations.SETTLE_SECONDS)
	base.measured["first_screen"] = hub.stations.texts()
	return ""


## Judges the first screen, opens the lobby, chooses the kept run and turns friendly fire on.
static func _host(base: AcceptanceDrawnBase) -> String:
	var hub: HubWiring = base.hub
	var first: Array[String] = base.measured["first_screen"]
	for wanted: String in [_label(hub, "host"), _label(hub, "type_code")]:
		if not _shows(first, wanted):
			return "the first screen shows %s, not %s" % [first, wanted]
	# The shipped settings name the owner's room server; a nightly check must not
	# register rooms there, so this lobby stays on the local network.
	hub.coop.server_address = ""
	var kept: String = _keep_run(hub.coop)
	if kept != "":
		return kept
	if not AcceptanceBaseWalk.press_in_station(base.runner.main, hub, _row(CoopStationRows.HOST)):
		return "A on Host did nothing"
	hub.stations.advance(HubStations.SETTLE_SECONDS)
	var lobby: Array[String] = hub.stations.texts()
	base.measured["lobby_screen"] = lobby
	if hub.coop.screen() != CoopStationRows.LOBBY or not _shows(lobby, _label(hub, "mark_ready")):
		return "after Host the screen shows %s" % [lobby]
	var opened: Array[String] = _tile(hub, "run") + _tile(hub, "friendly_fire")
	if opened != [_label(hub, "new_run"), _label(hub, "friendly_fire_off")]:
		return "the lobby opens with its tiles reading %s" % [opened]
	if not AcceptanceBaseWalk.press_in_station(base.runner.main, hub, _row(CoopStationRows.KEPT_RUN)):
		return "A on the kept run's row did nothing"
	if not AcceptanceBaseWalk.press_in_station(base.runner.main, hub, _row(CoopStationRows.FRIENDLY_FIRE)):
		return "A on the friendly fire row did nothing"
	hub.stations.advance(HubStations.SETTLE_SECONDS)
	base.measured["run_tile"] = _tile(hub, "run")
	base.measured["friendly_fire_tile"] = _tile(hub, "friendly_fire")
	base.measured["friendly_fire_screen"] = hub.stations.texts()
	return ""


## Judges the tiles and goes back to the first screen.
static func _leave_lobby(base: AcceptanceDrawnBase) -> String:
	var hub: HubWiring = base.hub
	var rule: Array[String] = base.measured["friendly_fire_tile"]
	if rule != [_label(hub, "friendly_fire_on")]:
		return "after A on friendly fire its tile reads %s" % [rule]
	var run: Array[String] = base.measured["run_tile"]
	if run != [_label(hub, "kept_run").format({"level": hub.coop.kept.next_level, "levels": hub.coop.kept.levels})]:
		return "after A on the kept run its tile reads %s" % [run]
	if not AcceptanceBaseWalk.press_in_station(base.runner.main, hub, _row(CoopStationRows.LEAVE)):
		return "A on Leave did nothing"
	if hub.coop.screen() != CoopStationRows.MENU or not hub.is_open():
		return "leaving the lobby showed %s" % hub.coop.screen()
	if not hub.coop.kept.store.has_save():
		return "the lobby deleted the kept run"
	hub.coop.kept.store.discard()
	hub.coop.kept.store = CoopRunSaveStore.new()
	base.summary = "the Co-op station shows its first screen and the host's lobby"
	return written()


## What is wrong when the base wrote its scratch profile or fitting, or "".
static func written() -> String:
	return "the Co-op station wrote the profile or the fitting" \
		if FileAccess.file_exists(PROFILE_FILE) or FileAccess.file_exists(FITTING_FILE) else ""


## Has the station find a team run suspended before its second level in the step's
## own file, never the pilot's; "" or why it could not be written.
static func _keep_run(coop: CoopStation) -> String:
	coop.kept.store = CoopRunSaveStore.new(KEPT_FILE)
	var run: CoopRun = CoopRun.new(KEPT_SEED, true)
	run.escape_for_choice({})
	return CoopRunKeep.save(run, coop.kept.store)


## What the lobby's tile `id` says, as drawn on the station's board.
static func _tile(hub: HubWiring, id: String) -> Array[String]:
	var board: HubBoardView = hub.stations.board_view(STATION)
	return board.item_texts(id) if board != null else [] as Array[String]


## Whether `texts` (a screen's lines) holds `wanted`, the selected row's "> " mark aside.
static func _shows(texts: Array[String], wanted: String) -> bool:
	return texts.has(wanted) or texts.has("> " + wanted)


static func _row(action: String) -> Dictionary:
	return {"action": HubText.ACTION_OUTSIDE, "station": STATION, "do": action}


static func _label(hub: HubWiring, key: String) -> String:
	return str(hub.coop.rows_maker.labels.get(key, key))
