extends RefCounted

## The `launch_ask` check (#1547, RUN-7, RUN-8, CRW-2, decision record 0005),
## lane-b's file under `acceptance/checks/`. In `suites/m6/effects.json`:
##
##     {"id": "launch_ask", "run": 12345, "replay": "res://...craft_and_fit_idle.replay",
##      "checks": ["no_script_errors", "launch_ask"]}
##
## After the replay the ship is lost and restart pressed, opening the base as
## `hub_room` does. A suspended run is then saved to a scratch store and handed
## to the hub, as a suspend's restart hands it. Scripted controller values go
## through the scene's own `apply_controls` and `advance_frame`: at the Launch
## station Resume must be the selected, first action; one A on the hangar
## door's Launch (the aim on the wall, #2752) must leave the hub open with the
## save on disk and show the question on it; A on it again must then leave the
## hub and scrap the save. It
## moves the run on, so it is the step's last check.

const CHECK: String = "launch_ask"
const SAVE_FILE: String = "user://meltdown_acceptance_launch_ask_run.json"
const ROOM_CHECK: GDScript = preload("res://acceptance/checks/hub_room_check.gd")
const RESUME: Dictionary = {"action": HubText.ACTION_RESUME}
const LEVEL: int = 2


static func judges() -> Dictionary[String, Callable]:
	return {CHECK: _judge}


static func _judge(_step: AcceptanceStep, runner: AcceptanceRunner, measurements: Dictionary) -> Array:
	if not runner.flown():
		return [AcceptanceReport.RESULT_FAIL, "no replay was flown"]
	var main: Node = runner.main
	var level_start: LevelStart = main.get("level_start") as LevelStart
	var hub: HubWiring = main.get("hub") as HubWiring
	if level_start == null or hub == null or level_start.run == null or not level_start.run.active():
		return [AcceptanceReport.RESULT_FAIL, "the scene flies no run"]
	var saves: RunSaveStore = RunSaveStore.new(SAVE_FILE)
	saves.discard()
	var verdict: Array = ROOM_CHECK.judge_open_room(main, hub, measurements)
	if verdict[0] == AcceptanceReport.RESULT_PASS:
		verdict = _ask_then_launch(main, hub, level_start.run, saves, measurements)
	if hub.is_open():
		hub.close()
	saves.discard()
	return verdict


static func _ask_then_launch(main: Node, hub: HubWiring, run: RunWiring, saves: RunSaveStore,
		measurements: Dictionary) -> Array:
	if hub.stations == null:
		return [AcceptanceReport.RESULT_FAIL, "the hub opened on the flat panel, not the stations"]
	if not saves.save(_suspended()):
		return [AcceptanceReport.RESULT_FAIL, saves.message]
	run.saves = saves
	hub.text.model.set_waiting(HubOpening.waiting_save(saves))
	hub.text.move(0)
	if not AcceptanceCraftAndFitCheck.choose_station(main, hub, "launch"):
		return [AcceptanceReport.RESULT_FAIL, "the stick and A did not take the launch station into use"]
	if hub.text.selected() != RESUME:
		return [AcceptanceReport.RESULT_FAIL, "the launch station opens on %s, not Resume" % hub.text.selected()]
	if not AcceptanceDoorPick.press(main, hub, HubDoor.LAUNCH):
		return [AcceptanceReport.RESULT_FAIL, "the aim found no Launch on the door: %s" % hub.text.selected()]
	var question: String = hub.text.model.config.words.row("launch_ask_row")
	measurements["asked"] = hub.stations.texts()
	if not hub.is_open() or hub.launching.is_launching() or not saves.has_save():
		return [AcceptanceReport.RESULT_FAIL, "one A on Launch: hub open %s, launching %s, save left %s" %
			[hub.is_open(), hub.launching.is_launching(), saves.has_save()]]
	if not hub.stations.texts().has(question) or hub.text.selected() != RESUME:
		return [AcceptanceReport.RESULT_FAIL, "after one A the screen shows %s, selected %s" %
			[hub.stations.texts(), hub.text.selected()]]
	var on_door: String = (hub.stations.door.button(HubDoor.LAUNCH).get_node(HubDoorPanel.NOTE) as Label3D).text
	measurements["asked_on_door"] = on_door
	if not on_door.contains(question):
		return [AcceptanceReport.RESULT_FAIL, "after one A the door's Launch says \"%s\"" % on_door]
	if not AcceptanceDoorPick.press(main, hub, HubDoor.LAUNCH) or hub.is_open():
		return [AcceptanceReport.RESULT_FAIL, "the confirm on the door did not leave the hub: %s" % hub.reason_text()]
	if saves.has_save():
		return [AcceptanceReport.RESULT_FAIL, "the confirmed launch left the waiting run's save"]
	return [AcceptanceReport.RESULT_PASS, "Resume first; one A on Launch asked and kept the save; the confirm launched"]


## A save as the shaft panel's suspend row leaves one.
static func _suspended() -> RunSave:
	var save: RunSave = RunSave.new()
	save.run_seed = 4242
	save.next_level = LEVEL
	save.ship = "default_ship"
	save.loadout = {"primary": ["pulse_cannon", ""], "secondary": ["", ""]}
	return save
