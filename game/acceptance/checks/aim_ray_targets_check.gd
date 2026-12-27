extends RefCounted

## The `aim_ray_targets` check (#1520, CRW-2, RUN-1, PLT-5, DEV-6, decision
## record 0005), lane-c's file under `acceptance/checks/`. In `suites/m6/hands.json`:
##
##     {"id": "aim_ray_targets", "run": 12345, "replay": "res://acceptance/replays/run_advances.replay",
##      "checks": ["outcome", "no_script_errors", "aim_ray_targets"], "expected_outcome": "ESCAPED"}
##
## The step's run has the shipped shafts (`AcceptanceRunStep.begin`). The
## replay escapes the run's first level, so A on the escape screen opens
## the shaft choice. There, and then at the home base, a scripted aim pose
## (`AimHand.script_pose`) points at each entry in turn while the other hand
## points elsewhere: every shaft, every station, every slot inside the Fitting
## Bay and every row of the open dev menu. Each time the entry the selection
## picked must be the one aimed at, and the aim ray's dot must sit across from
## it (`AcceptanceAimProbe`). Each place is done right-handed and then
## left-handed (#1496), where the left hand points, steps and confirms and the
## right hand's stick and A do nothing. The headset prompts name the pointing
## hand's confirm button (#1573): right-handed the escape screen's names A, and
## the shaft choice's names A right-handed and X left-handed. The step flies
## flat, so those headset words are drawn once for the check and the next frame
## draws the flat ones again. The pointing hand's trigger confirms as
## its lower button does (#1538): left-handed it enters the Fitting Bay, and in
## both modes it confirms the menu's Close row. Left-handed, X takes a shaft into the
## next level; the ship is then lost and restart pressed, so the hub opens in
## the room (`hub_room_check.gd`). The Fitting Bay is entered and left with the
## pointing hand. The profile and fitting are kept in scratch files, and the
## hand mode is put back as it was.
##
## No headset session reads a scripted pose, so there the step says it was
## skipped. Whether the ray feels like it lands where the hand points stays a
## headset check.

const CHECK: String = "aim_ray_targets"
const HubRoomCheck := preload("res://acceptance/checks/hub_room_check.gd")
const MenuAtBase := preload("res://acceptance/checks/menu_at_base_check.gd")
const PROFILE_FILE: String = "user://meltdown_acceptance_aim_ray_targets_profile.json"
const FITTING_FILE: String = "user://meltdown_acceptance_aim_ray_targets_fitting.json"
const HANDS: Array[String] = [AimHand.RIGHT, AimHand.LEFT]
## The escape screen's fade and hold are a few seconds; 30 s of frames is ample.
const WAIT_FRAMES: int = 1800
## Frames for the chosen shaft's level to start before its ship is lost.
const LEVEL_FRAMES: int = 120


static func judges() -> Dictionary[String, Callable]:
	return {CHECK: _judge}


static func _judge(_step: AcceptanceStep, runner: AcceptanceRunner, measurements: Dictionary) -> Array:
	if not runner.flown():
		return [AcceptanceReport.RESULT_FAIL, "no replay was flown"]
	if AimHand.headset_running():
		return [AcceptanceReport.RESULT_SKIPPED, "a headset session reads no scripted pose"]
	var main: Node = runner.main
	var rig: Node = main.get_node_or_null("XRRig")
	var mapping: ThumbstickMapping = main.get("mapping") as ThumbstickMapping
	var destroyed: DestroyedWiring = main.get("destroyed") as DestroyedWiring
	var hub: HubWiring = main.get("hub") as HubWiring
	var menu: DevMenuWiring = main.get("dev_menu") as DevMenuWiring
	var level_start: LevelStart = main.get("level_start") as LevelStart
	if rig == null or mapping == null or destroyed == null or hub == null or menu == null \
			or level_start == null or level_start.run == null or not level_start.run.active():
		return [AcceptanceReport.RESULT_FAIL, "the scene has no rig, mapping, end screens, hub, dev menu or run"]
	_remove_scratch()
	level_start.run.store = ProfileStore.new(PROFILE_FILE)
	level_start.run.ship.fittings = FittingStore.new(FITTING_FILE)
	var was_left_handed: bool = mapping.left_handed
	mapping.left_handed = false
	var verdict: Array = _at_the_shaft_choice(main, rig, mapping, destroyed, measurements)
	mapping.left_handed = false  # The end screen's restart below is A.
	if verdict[0] == AcceptanceReport.RESULT_PASS:
		for frame: int in LEVEL_FRAMES:
			AcceptanceAimProbe.frame(main)
		verdict = HubRoomCheck.judge_open_room(main, hub, measurements)
	if verdict[0] == AcceptanceReport.RESULT_PASS:
		var arrival: String = HubRoomCheck.wait_for_arrival(main, hub)
		verdict = [AcceptanceReport.RESULT_FAIL, arrival] if arrival != "" else _at_the_base(main, rig, mapping, hub, menu, measurements)
	AimHand.clear_scripted(rig)
	mapping.left_handed = was_left_handed
	if menu.is_open():
		menu.menu.close()
		MenuAtBase.frame(main, {})
	if hub.is_open():
		hub.close()
	_remove_scratch()
	if verdict[0] != AcceptanceReport.RESULT_PASS:
		return verdict
	return [AcceptanceReport.RESULT_PASS, "in both hand modes the ray's dot sat on the picked shaft, station, bay slot and menu row, the trigger confirmed, and the prompts named the pointing hand's button: %s; %s" %
		[measurements.get("pointed", ""), measurements.get("prompts", "")]]


## Every shaft in both hand modes; the left hand's X then takes the first one.
static func _at_the_shaft_choice(main: Node, rig: Node, mapping: ThumbstickMapping, destroyed: DestroyedWiring,
		measurements: Dictionary) -> Array:
	var waited: int = 0
	while not destroyed.escape.sequence.prompt_shown() and waited < WAIT_FRAMES:
		AcceptanceAimProbe.frame(main)
		waited += 1
	if not destroyed.escape.sequence.prompt_shown():
		return [AcceptanceReport.RESULT_FAIL, "the escape screen's prompt never showed"]
	AcceptanceAimProbe.frame(main)
	var screen: EscapeScreen = destroyed.escape.screen
	if screen == null:
		return [AcceptanceReport.RESULT_FAIL, "the escape screen has no node"]
	screen.show_state(true, true, 0.0, true, false, "", destroyed.escape.next_prompt(true))
	var problem: String = _prompt_problem(screen.prompt_text(), AimHand.RIGHT)
	if problem != "":
		return [AcceptanceReport.RESULT_FAIL, "on the escape screen, right hand: %s" % problem]
	_prompt_seen(measurements, "escape", screen.prompt_text())
	AcceptanceAimProbe.frame(main)
	AcceptanceAimProbe.frame(main, AimHand.RIGHT, Vector2.ZERO, true)
	var choice: ShaftChoiceWiring = destroyed.escape.choice
	if not choice.is_open() or choice.panel == null:
		return [AcceptanceReport.RESULT_FAIL, "A on the escape screen did not open the shaft choice"]
	if not AcceptanceShaftChoiceCheck.wait_for_panel(main, choice):
		return [AcceptanceReport.RESULT_FAIL, "the shaft panel never showed after the dig"]
	AcceptanceAimProbe.frame(main)
	for hand: String in HANDS:
		mapping.left_handed = hand == AimHand.LEFT
		problem = AcceptanceAimProbe.shaft_problem(main, rig, choice, hand)
		if problem == "":
			choice.panel.show_model(choice.model, true)
			problem = _prompt_problem(choice.panel.prompt_text(), hand)
			_prompt_seen(measurements, "shafts %s" % hand, choice.panel.prompt_text())
		if problem != "":
			return [AcceptanceReport.RESULT_FAIL, "at the shaft choice, %s hand: %s" % [hand, problem]]
	_count(measurements, "shafts", choice.model.shaft_count)
	var first: String = choice.model.kinds[0]
	var panel: ShaftPanel = choice.panel
	var at: Vector3 = panel.transform * panel.entry_points()[first]
	AimHand.script_pose(rig, AimHand.LEFT, AcceptanceAimProbe.aim(panel.transform * Vector3(-0.15, -0.35, 0.6), at))
	AcceptanceAimProbe.frame(main, AimHand.LEFT)
	AcceptanceAimProbe.frame(main, AimHand.LEFT, Vector2.ZERO, true)
	AimHand.clear_scripted(rig)
	if choice.is_open():
		return [AcceptanceReport.RESULT_FAIL, "the left hand's X on shaft %s took nothing, left-handed" % first]
	AcceptanceShaftChoiceCheck.after_confirm(main)  # Lets the chosen level build, so no build waits past the step (#1980).
	measurements["shaft_taken"] = first
	return [AcceptanceReport.RESULT_PASS, ""]


## Every station, the Fitting Bay's pins and the open menu's rows, in both hand modes.
static func _at_the_base(main: Node, rig: Node, mapping: ThumbstickMapping, hub: HubWiring, menu: DevMenuWiring,
		measurements: Dictionary) -> Array:
	if hub.stations == null or hub.room == null or not hub.stations.visible:
		return [AcceptanceReport.RESULT_FAIL, "the hub opened without its stations"]
	for hand: String in HANDS:
		mapping.left_handed = hand == AimHand.LEFT
		var problem: String = AcceptanceAimProbe.stations_problem(main, rig, hub, hand)
		if problem != "":
			return [AcceptanceReport.RESULT_FAIL, "at the base, %s hand: %s" % [hand, problem]]
		var bay: Array = AcceptanceAimProbe.bay_problem(main, rig, hub, hand, hand == AimHand.LEFT)
		if str(bay[0]) != "":
			return [AcceptanceReport.RESULT_FAIL, "in the Fitting Bay, %s hand: %s" % [hand, bay[0]]]
		MenuAtBase.tap(main)
		if not menu.is_open():
			return [AcceptanceReport.RESULT_FAIL, "a tap at the base did not open the menu, %s hand" % hand]
		problem = AcceptanceAimProbe.menu_problem(main, rig, menu.menu, hand)
		var rows: int = menu.menu.shown_rows().size()
		if problem == "":
			problem = AcceptanceAimProbe.menu_close_by_trigger(main, rig, menu, hand)
		if problem != "":
			return [AcceptanceReport.RESULT_FAIL, "in the open menu, %s hand: %s" % [hand, problem]]
		if hand == AimHand.RIGHT:
			_count(measurements, "stations", hub.stations.ids.size())
			_count(measurements, "bay slots", int(bay[1]))
			_count(measurements, "menu rows", rows)
	return [AcceptanceReport.RESULT_PASS, ""]


## What is wrong with a headset prompt for `hand`: it must name that hand's
## confirm button and not the other hand's (#1573).
static func _prompt_problem(text: String, hand: String) -> String:
	var words: PackedStringArray = text.replace(":", " ").split(" ", false)
	var wanted: String = ConfirmPrompt.button_name(hand)
	var wrong: String = ConfirmPrompt.button_name(AimHand.other(hand))
	if not words.has(wanted) or words.has(wrong) or text.contains(ConfirmPrompt.TAG):
		return "the headset prompt \"%s\" should name %s and not %s" % [text, wanted, wrong]
	return ""


static func _prompt_seen(measurements: Dictionary, where: String, text: String) -> void:
	var before: String = str(measurements.get("prompts", ""))
	measurements["prompts"] = "%s%s%s \"%s\"" % [before, ", " if before != "" else "", where, text]


static func _count(measurements: Dictionary, what: String, count: int) -> void:
	var before: String = str(measurements.get("pointed", ""))
	measurements["pointed"] = "%s%s%d %s" % [before, ", " if before != "" else "", count, what]


static func _remove_scratch() -> void:
	for path: String in [PROFILE_FILE, FITTING_FILE]:
		for each: String in [path, SafeFileWrite.temp_path(path)]:
			if FileAccess.file_exists(each):
				DirAccess.remove_absolute(each)
