extends RefCounted

## The `base_launch` check (#1775, part 8 of #1757; RUN-8, CRW-2, RUN-7,
## decision record 0005), lane-b's file under `acceptance/checks/`. In
## `suites/m6/base.json`:
##
##     {"id": "base_launch", "run": 12345, "replay": "res://...craft_and_fit_idle.replay",
##      "checks": ["no_script_errors", "base_launch"]}
##
## After the replay the ship is lost and restart pressed, opening the base as
## `hub_room` does, and a suspended run is handed to the hub as a suspend's
## restart hands it. The hangar door must carry Resume (the main button, on
## top), Launch and the first mine's heading. Scripted controller values go
## through the scene's own `apply_controls` and `advance_frame`: the stick and
## A take the Launch station into use, which hops the pilot to the door; Resume
## must be the framed button there, and the aim and A on it must leave the base
## on the waiting run's level (#2752: the wall itself is pressed). The base then opens again with no run waiting: the
## door shows Launch as its main button and no Resume, and A on Launch at the
## door must start the launch fade. A frame of the door from its spot is saved
## as `<step id>_door.png` (skipped on a headless display, never failing the
## step). It moves the run on, so it is the step's last check.

const CHECK: String = "base_launch"
const SAVE_FILE: String = "user://meltdown_acceptance_base_launch_run.json"
const ROOM_CHECK: GDScript = preload("res://acceptance/checks/hub_room_check.gd")
const LAYOUT_CHECK: GDScript = preload("res://acceptance/checks/base_layout_check.gd")
const LEVEL: int = 2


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
	var saves: RunSaveStore = RunSaveStore.new(SAVE_FILE)
	saves.discard()
	var verdict: Array = ROOM_CHECK.judge_open_room(main, hub, measurements)
	if verdict[0] == AcceptanceReport.RESULT_PASS:
		verdict = _resume_at_door(runner, step.id, hub, level_start.run, saves, measurements)
	if verdict[0] == AcceptanceReport.RESULT_PASS:
		verdict = _launch_at_door(main, hub, level_start.run, measurements)
	if hub.is_open():
		hub.close()
	saves.discard()
	return verdict


static func _resume_at_door(runner: AcceptanceRunner, step_id: String, hub: HubWiring, run: RunWiring,
		saves: RunSaveStore, measurements: Dictionary) -> Array:
	var main: Node = runner.main
	if hub.stations == null or hub.stations.door == null:
		return [AcceptanceReport.RESULT_FAIL, "the base has no hangar door panel"]
	if not saves.save(_suspended()):
		return [AcceptanceReport.RESULT_FAIL, saves.message]
	run.saves = saves
	hub.text.model.set_waiting(HubOpening.waiting_save(saves))
	hub.text.move(0)
	AcceptanceCraftAndFitCheck.wait_opened(main, hub)
	hub.stations.redraw()
	var door: HubDoorPanel = hub.stations.door
	measurements["waiting_buttons"] = door.ids()
	if door.ids() != [HubDoor.RESUME, HubDoor.LAUNCH, HubDoor.FIRST_MINE]:
		return [AcceptanceReport.RESULT_FAIL, "with a run waiting the door shows %s" % [door.ids()]]
	# The Resume console told him from the seat; the door's sign does now (#2753).
	var sign: Label3D = hub.stations.signs.sign_of(HubDoor.STATION)
	measurements["door_sign"] = sign.text if sign != null and sign.visible else ""
	if measurements["door_sign"] != hub.text.model.config.words.row("resume_row", hub.text.model.waiting()):
		return [AcceptanceReport.RESULT_FAIL, "with a run waiting the sign over the door says \"%s\"" % measurements["door_sign"]]
	if not AcceptanceCraftAndFitCheck.choose_station(main, hub, "launch"):
		return [AcceptanceReport.RESULT_FAIL, "the stick and A did not take the launch station into use"]
	var standing: String = _standing_at(hub)
	measurements["standing_at"] = standing
	if standing != HubDoorPanel.PROP:
		return [AcceptanceReport.RESULT_FAIL, "the Launch station stands the pilot at %s, not the door" % standing]
	if not door.is_selected(HubDoor.RESUME) or door.is_selected(HubDoor.LAUNCH):
		return [AcceptanceReport.RESULT_FAIL, "at the door the framed button is not Resume: %s" % hub.text.selected()]
	var eye: Vector3 = _eye(hub)
	var problem: String = door.problem(hub.room, eye)
	if problem != "":
		return [AcceptanceReport.RESULT_FAIL, problem]
	measurements["screenshot_door"] = LAYOUT_CHECK._view(runner, hub.room, "%s_door" % step_id, eye,
		HubScreenMeasure.in_space_of(door, hub.room).origin)
	if not AcceptanceDoorPick.press(main, hub, HubDoor.RESUME) or hub.is_open():
		return [AcceptanceReport.RESULT_FAIL, "Resume at the door did not leave the base: %s" % hub.reason_text()]
	measurements["resumed_level"] = run.state.current_depth() if run.active() else 0
	if not run.active() or run.state.current_depth() != LEVEL or saves.has_save():
		return [AcceptanceReport.RESULT_FAIL, "Resume left the run on level %s, save left %s" %
			[measurements["resumed_level"], saves.has_save()]]
	return [AcceptanceReport.RESULT_PASS, ""]


static func _launch_at_door(main: Node, hub: HubWiring, run: RunWiring, measurements: Dictionary) -> Array:
	if not hub.open_for(run):
		return [AcceptanceReport.RESULT_FAIL, "the base did not open again"]
	var arrival: String = ROOM_CHECK.wait_for_arrival(main, hub)
	if arrival != "":
		return [AcceptanceReport.RESULT_FAIL, arrival]
	var door: HubDoorPanel = hub.stations.door
	measurements["fresh_buttons"] = door.ids()
	if door.ids() != [HubDoor.LAUNCH, HubDoor.FIRST_MINE]:
		return [AcceptanceReport.RESULT_FAIL, "with no run waiting the door shows %s" % [door.ids()]]
	if not AcceptanceCraftAndFitCheck.choose_station(main, hub, "launch") or _standing_at(hub) != HubDoorPanel.PROP:
		return [AcceptanceReport.RESULT_FAIL, "the Launch station did not take the pilot to the door"]
	if not door.is_selected(HubDoor.LAUNCH):
		return [AcceptanceReport.RESULT_FAIL, "at the door Launch is not framed: %s" % hub.text.selected()]
	if not AcceptanceDoorPick.press(main, hub, HubDoor.LAUNCH):
		return [AcceptanceReport.RESULT_FAIL, "no Launch at the door: %s" % [hub.stations.texts()]]
	if hub.is_open() and not hub.launching.is_launching():
		return [AcceptanceReport.RESULT_FAIL, "A on Launch at the door started no launch: %s" % hub.reason_text()]
	return [AcceptanceReport.RESULT_PASS, "the door showed Resume, Launch and the first mine; Resume at the door "
		+ "resumed level %d; with no run waiting Launch was the main button and launched" % LEVEL]


## The room prop the pilot stands by now, from the hop's place; "" without places.
static func _standing_at(hub: HubWiring) -> String:
	if hub.hop == null or hub.hop.places == null or hub.hop.at < 0 or hub.hop.at >= hub.hop.places.places.size():
		return ""
	return str(hub.hop.places.places[hub.hop.at]["at"])


static func _eye(hub: HubWiring) -> Vector3:
	var spot: Vector2 = hub.hop.places.places[hub.hop.at]["spot"]
	return Vector3(spot.x, 0.0, spot.y)


## A save as the shaft panel's suspend row leaves one.
static func _suspended() -> RunSave:
	var save: RunSave = RunSave.new()
	save.run_seed = 4242
	save.next_level = LEVEL
	save.ship = "default_ship"
	save.loadout = {"primary": ["pulse_cannon", ""], "secondary": ["", ""]}
	return save
