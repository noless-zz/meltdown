extends RefCounted

## The `secondary_fitted` check (#1650, CMB-1, CRF-3, CRF-4, MP-2, ARC-2,
## DEV-6, decision record 0005), lane-b's file under `acceptance/checks/`. In
## `suites/m4.json`:
##
##     {"id": "secondary_fitted", "run": 12345, "replay": "res://...craft_and_fit_idle.replay",
##      "profile": "res://acceptance/fittings/secondary_fitted_profile.json",
##      "checks": ["no_script_errors", "secondary_fitted"]}
##
## After the replay the hub opens on the run with the profile and fitting in
## scratch files, as `craft_and_fit` does. Scripted stick and A presses build
## `BUILD` at the Workbench, mount it in `SLOT` and launch. The launched level
## must hold it in that slot with full ammunition; the left trigger is then
## held until it fires once, and after `SETTLE_FRAMES` more frames the
## simulation's hash must be the one pinned in `secondary_fitted.json`, so a
## change to the launch path or the shot shows up here. It swaps the scene's
## session, so it is the step's last check.
##
## The shot is flown with the head out of the input (#2233): on the shipped
## start preset look-aim takes the aim from the headset's forward (#923), so on
## a device the hash followed wherever the unworn headset happened to point
## (a nightly run read 1148613483). Look-aim and the swivel see an untrusted
## head while the check flies, so the guns aim at the nose and the swivel adds
## nothing, exactly as in the flat scene the hash was pinned in; both are put
## back afterwards.

const CHECK: String = "secondary_fitted"
const PINNED_FILE: String = "res://acceptance/checks/secondary_fitted.json"
const PROFILE_FILE: String = "user://meltdown_acceptance_secondary_fitted_profile.json"
const FITTING_FILE: String = "user://meltdown_acceptance_secondary_fitted_fitting.json"
const BUILD: String = "breaker_charge"
const SLOT: String = "secondary[0]"
const SLOT_INDEX: int = 0
const FRAME: float = 1.0 / 72.0
## Frames waited for the mine to fade in (the ship is held until then) and
## for the shot to leave; each far above what the shipped files need.
const MAX_WAIT_FRAMES: int = 720
## Frames flown after the shot before the hash, so the shot has flown a while.
const SETTLE_FRAMES: int = 60


static func judges() -> Dictionary[String, Callable]:
	return {CHECK: _judge}


static func _judge(step: AcceptanceStep, runner: AcceptanceRunner, measurements: Dictionary) -> Array:
	if not runner.flown():
		return [AcceptanceReport.RESULT_FAIL, "no replay was flown"]
	if step.profile_path == "":
		return [AcceptanceReport.RESULT_FAIL, "the step names no scratch profile"]
	var expected: int = pinned_hash()
	if expected < 0:
		return [AcceptanceReport.RESULT_FAIL, "%s pins no expected_hash" % PINNED_FILE]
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
		verdict = _craft_fit_launch(main, hub, measurements)
		if verdict[0] == AcceptanceReport.RESULT_PASS:
			verdict = fire_once(main, hub, measurements, expected)
	if hub.is_open():
		hub.close()
	_remove_scratch()
	return verdict


static func _craft_fit_launch(main: Node, hub: HubWiring, measurements: Dictionary) -> Array:
	measurements["crafted"] = BUILD
	if not hub.text.model.craftable().has(BUILD) or not AcceptanceCraftAndFitCheck.press_row(main, hub,
			{"action": HubText.ACTION_CRAFT, "id": BUILD}):
		return [AcceptanceReport.RESULT_FAIL, "the Workbench cannot build %s from the profile's bank" % BUILD]
	AcceptanceCraftAndFitCheck._frame(main, {}, Vector2.ZERO)  # The frame after the build's writes the file (#2585).
	if not ProfileStore.new(PROFILE_FILE).load_profile().crafted.has(BUILD):
		return [AcceptanceReport.RESULT_FAIL, "building %s was not saved to the profile" % BUILD]
	if not AcceptanceCraftAndFitCheck.press_row(main, hub, {"action": HubText.ACTION_FIT, "slot": SLOT, "id": BUILD}):
		return [AcceptanceReport.RESULT_FAIL, "no Fitting Bay row mounts %s in %s" % [BUILD, SLOT]]
	if FittingStore.new(FITTING_FILE).load_fitting().secondary[SLOT_INDEX] != BUILD:
		return [AcceptanceReport.RESULT_FAIL, "mounting %s was not saved to the fitting" % BUILD]
	if not AcceptanceCraftAndFitCheck.press_row(main, hub, {"action": HubText.ACTION_LAUNCH}) or hub.is_open():
		return [AcceptanceReport.RESULT_FAIL, "the launch row did not leave the hub: %s" % hub.reason_text()]
	return [AcceptanceReport.RESULT_PASS, ""]


## Checks the launched ship holds `BUILD` with full ammunition, holds the left
## trigger until one round is spent, flies `SETTLE_FRAMES` and compares the
## simulation's hash with `expected`.
static func fire_once(main: Node, hub: HubWiring, measurements: Dictionary, expected: int) -> Array:
	var comfort: ComfortWiring = main.get("comfort") as ComfortWiring
	var aim_trusted: Callable = comfort.look_aim.head_trusted
	var swivel_trusted: Callable = comfort.swivel.head_trusted
	comfort.look_aim.head_trusted = head_untrusted
	comfort.swivel.head_trusted = head_untrusted
	var verdict: Array = _fire_once(main, hub, measurements, expected)
	comfort.look_aim.head_trusted = aim_trusted
	comfort.swivel.head_trusted = swivel_trusted
	return verdict


## The head pose the shot is flown with: never trusted, so it adds no aim or yaw.
static func head_untrusted() -> bool:
	return false


static func _fire_once(main: Node, hub: HubWiring, measurements: Dictionary, expected: int) -> Array:
	var session: LocalSession = main.get("session") as LocalSession
	var ship: ShipState = session.sim.ships[0]
	var weapon: WeaponDef = ship.secondary_slots[SLOT_INDEX]
	measurements["secondary"] = ",".join(ship.secondary.ids)
	measurements["ammo_at_launch"] = ship.secondary.ammo[SLOT_INDEX]
	if ship.secondary.ids[SLOT_INDEX] != BUILD or weapon == null:
		return [AcceptanceReport.RESULT_FAIL, "the run flies secondary %s, expected %s first" % [ship.secondary.ids, BUILD]]
	if ship.secondary.ammo[SLOT_INDEX] != weapon.ammo_max:
		return [AcceptanceReport.RESULT_FAIL, "%s starts with %d rounds of %d" % [BUILD, ship.secondary.ammo[SLOT_INDEX],
			weapon.ammo_max]]
	var waited: int = 0
	while hub.alpha() > 0.0 and waited < MAX_WAIT_FRAMES:
		_frame(main, 0.0)
		waited += 1
	var held: int = 0
	while ship.secondary.ammo[SLOT_INDEX] == weapon.ammo_max and held < MAX_WAIT_FRAMES:
		_frame(main, 1.0)
		held += 1
	measurements["fade_frames"] = waited
	measurements["trigger_frames"] = held
	for i: int in SETTLE_FRAMES:
		_frame(main, 0.0)
	measurements["ammo_after"] = ship.secondary.ammo[SLOT_INDEX]
	if ship.secondary.ammo[SLOT_INDEX] != weapon.ammo_max - 1:
		return [AcceptanceReport.RESULT_FAIL, "after the trigger %s holds %d rounds, expected %d" % [BUILD,
			ship.secondary.ammo[SLOT_INDEX], weapon.ammo_max - 1]]
	var actual: int = session.sim.state_hash()
	measurements["hash"] = actual
	if actual != expected:
		return [AcceptanceReport.RESULT_FAIL, "hash %d after the shot, expected %d" % [actual, expected]]
	return [AcceptanceReport.RESULT_PASS, "built %s, mounted it in %s and fired it once; hash %d" % [BUILD, SLOT, actual]]


## The hash pinned in `PINNED_FILE`, or -1 when the file cannot be read.
static func pinned_hash() -> int:
	var data: Variant = JSON.parse_string(FileAccess.get_file_as_string(PINNED_FILE))
	if typeof(data) != TYPE_DICTIONARY or not AcceptanceStepParser.is_whole(data.get("expected_hash")):
		return -1
	return int(data["expected_hash"])


## One frame with the left trigger at `trigger` and everything else idle.
static func _frame(main: Node, trigger: float) -> void:
	var values: Dictionary = ControllerSampler.idle_values()
	values["left_trigger"] = trigger
	main.call("apply_controls", values)
	main.call("advance_frame", FRAME)


static func _remove_scratch() -> void:
	for path: String in [PROFILE_FILE, FITTING_FILE]:
		for each: String in [path, SafeFileWrite.temp_path(path)]:
			if FileAccess.file_exists(each):
				DirAccess.remove_absolute(each)
