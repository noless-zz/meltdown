class_name AcceptanceCraftAndFitCheck
extends RefCounted

## The `craft_and_fit` check of a run step (#1093, CRW-2, CRF-3, CRF-4,
## DEV-6, decision record 0005). In a suite:
##
##     {"id": "craft_and_fit", "run": 12345, "replay": "res://...craft_and_fit_idle.replay",
##      "profile": "res://acceptance/fittings/craft_and_fit_profile.json",
##      "checks": ["no_script_errors", "craft_and_fit"]}
##
## The step's scratch profile holds banked components and nothing crafted.
## After the replay the check opens the hub on the run as the end of a run
## opens it (`HubWiring.open_for`), with the profile and fitting saved to
## scratch files under `user://`, never the pilot's own. Scripted controller
## values then go through the scene's own `apply_controls` and `advance_frame`,
## as a pilot's would, to build the first weapon the Workbench offers, mount it
## in Primary 1 and press "Drop into the mine". The run's level must then fly
## that weapon in its first primary slot, and both scratch files must hold the
## craft and the fit. Like run_advances it swaps the scene's session, so it is
## the step's last check. How the panel reads in the headset stays
## human-checked (#950).

const PROFILE_FILE: String = "user://meltdown_acceptance_hub_profile.json"
const FITTING_FILE: String = "user://meltdown_acceptance_hub_fitting.json"
const SLOT: String = "primary[0]"
const FRAME: float = 1.0 / 72.0
## Stick moves and page turns tried before a row counts as missing.
const MAX_MOVES: int = 200
## More frames than the stations' opening walk takes at one drawing a frame (#1567).
const OPENING_FRAMES_MAX: int = 2000
## Frames a hop between two stations' places may take: both fades and a margin (#1772).
const HOP_FRAMES_MAX: int = 400
## Longer than any launch fade file's glow and fade out (`LaunchFade.RANGES`).
const LAUNCH_SECONDS: float = 7.0
const STICK_DOWN: Vector2 = Vector2(0.0, -1.0)
const STICK_RIGHT: Vector2 = Vector2(1.0, 0.0)
const STICK_LEFT: Vector2 = Vector2(-1.0, 0.0)
const STICK_UP: Vector2 = Vector2(0.0, 1.0)
const A: Dictionary = {DestroyedWiring.RESTART_BUTTON: true}


## "" or the problem with the step's fields: the check needs a scratch profile.
static func parse_step(field: String, step: AcceptanceStep) -> String:
	if step.has_check(AcceptanceStep.CHECK_CRAFT_AND_FIT) and step.profile_path == "":
		return "%s.%s: needed by the %s check" % [field, AcceptanceFittedStart.KEY_PROFILE,
			AcceptanceStep.CHECK_CRAFT_AND_FIT]
	return ""


## [result, message]; `measurements` gets the crafted weapon and the loadout flown.
static func run(main: Node, flown: bool, measurements: Dictionary) -> Array:
	if not flown:
		return [AcceptanceReport.RESULT_FAIL, "no replay was flown"]
	var level_start: LevelStart = main.get("level_start") as LevelStart
	var hub: HubWiring = main.get("hub") as HubWiring
	if level_start == null or hub == null or level_start.run == null or not level_start.run.active():
		return [AcceptanceReport.RESULT_FAIL, "the scene flies no run"]
	_remove_scratch()
	var run: RunWiring = level_start.run
	run.store = ProfileStore.new(PROFILE_FILE)
	run.ship.fittings = FittingStore.new(FITTING_FILE)
	var verdict: Array = _craft_fit_launch(main, hub, run, measurements)
	_remove_scratch()
	return verdict


static func _craft_fit_launch(main: Node, hub: HubWiring, run: RunWiring,
		measurements: Dictionary) -> Array:
	if not hub.open_for(run):
		return [AcceptanceReport.RESULT_FAIL, "the hub did not open"]
	var weapon: String = first_weapon(hub.text.model)
	measurements["crafted"] = weapon
	if weapon == "":
		return [AcceptanceReport.RESULT_FAIL, "the Workbench offers no weapon for the profile's bank"]
	if not press_row(main, hub, {"action": HubText.ACTION_CRAFT, "id": weapon}):
		return [AcceptanceReport.RESULT_FAIL, no_row(hub, weapon)]
	if not ProfileStore.new(PROFILE_FILE).load_profile().crafted.has(weapon):
		return [AcceptanceReport.RESULT_FAIL, "building %s was not saved to the profile" % weapon]
	if not press_row(main, hub, {"action": HubText.ACTION_FIT, "slot": SLOT, "id": weapon}):
		return [AcceptanceReport.RESULT_FAIL, "no Fitting Bay row mounts %s in %s" % [weapon, SLOT]]
	if FittingStore.new(FITTING_FILE).load_fitting().primary[0] != weapon:
		return [AcceptanceReport.RESULT_FAIL, "mounting %s was not saved to the fitting" % weapon]
	var granted: String = hub.text.model.tree.get_upgrade(weapon).grants  # The weapon file the upgrade fits.
	if not press_row(main, hub, {"action": HubText.ACTION_LAUNCH}) or hub.is_open():
		return [AcceptanceReport.RESULT_FAIL, "the launch row did not leave the hub: %s" % hub.reason_text()]
	var flown: Array[String] = LevelStart.local_loadout(main.get("session") as LocalSession).ids_of("primary")
	measurements["primary"] = ",".join(flown)
	if flown.is_empty() or flown[0] != granted:
		return [AcceptanceReport.RESULT_FAIL, "the run flies primary %s, expected %s first" % [flown, granted]]
	return [AcceptanceReport.RESULT_PASS, "built %s, mounted it and the run flies it" % weapon]


## The first upgrade of kind weapon `model` can build now, or "".
static func first_weapon(model: HubModel) -> String:
	for id: String in model.craftable():
		if model.tree.get_upgrade(id).kind == HubText.FITS["primary"]:
			return id
	return ""


## Moves through the open hub with the right stick until the selected row
## does `want`, and presses A on it: in the room a station at a time (#1299),
## on the flat panel a page at a time. False when no row does.
static func press_row(main: Node, hub: HubWiring, want: Dictionary) -> bool:
	if hub.stations != null:
		for i: int in hub.stations.ids.size():
			if choose_station(main, hub, hub.stations.highlighted_id()) and press_in_station(main, hub, want):
				return true
			leave_station(main, hub)  # Back to choosing, then on to the next station.
			step_station(main, hub)
		return false
	var last: int = -2
	for i: int in MAX_MOVES:
		if not hub.is_open():
			return false
		if hub.text.selected() == want:
			_tap(main, A, Vector2.ZERO)
			_finish_launch(main, hub)
			return true
		var line: int = hub.text.selected_line()
		_tap(main, {}, STICK_RIGHT if line == last else STICK_DOWN)  # At a page's foot, turn it.
		last = -2 if line == last else line
	return false


## In the room, goes back to choosing if a station is in use, steps the stick
## right until station `id` is highlighted and presses A. False when it is not
## reached or not taken into use.
static func choose_station(main: Node, hub: HubWiring, id: String) -> bool:
	if not hub.is_open() or hub.stations == null:
		return false
	wait_opened(main, hub)
	leave_station(main, hub)
	for i: int in hub.stations.ids.size():
		if hub.stations.highlighted_id() == id:
			break
		step_station(main, hub)
	if hub.stations.highlighted_id() != id:
		return false
	var pointing: bool = hub.walking.free_for(hub.hop)
	if pointing:  # The hand stays on the station while A is pressed: pointing no longer hops there (#1862).
		aim_at(hub, id)
	_tap(main, A, Vector2.ZERO)
	if pointing:
		AimHand.clear_scripted(hub.aiming.rig)
	wait_hopped(main, hub)
	return hub.stations.in_use == id


## Chooses the next station in the stick's order as the pilot would: stick
## right, or on presets 2 to 4, where that stick turns the walking pilot
## (#1774), by pointing the aiming hand at it for a frame.
static func step_station(main: Node, hub: HubWiring) -> void:
	if not hub.walking.free_for(hub.hop):
		_tap(main, {}, STICK_RIGHT)
		return
	var stations: HubStations = hub.stations
	var next: String = stations.ids[(stations.highlighted + 1) % stations.ids.size()]
	aim_away(main, hub)
	aim_at(hub, next)
	_frame(main, {}, Vector2.ZERO)
	AimHand.clear_scripted(hub.aiming.rig)


## Scripts the aiming hand at station `id` until `AimHand.clear_scripted`, headset too.
static func aim_at(hub: HubWiring, id: String) -> void:
	var hand_at: Vector3 = hub.room.transform * (hub.room.pilot_eye * Vector3(0.2, -0.4, -0.3))
	AimHand.script_pose(hub.aiming.rig, hub.aiming.hand(), AcceptanceAimProbe.aim(hand_at,
		hub.room.transform * hub.room.station_points()[id]), true)


## Points the aiming hand straight up from the pilot's eye for a frame, at no
## station and no node, as a hand coming up to a screen does. A station or node
## is chosen by the aim only when the aim newly reaches it, and the hub keeps
## what the aim was last on across visits, so a step after one that ended on
## the same node would otherwise point at it in vain (#1854). Scripted for the
## headset too (`AimHand.script_pose`), like every aim of these steps.
static func aim_away(main: Node, hub: HubWiring) -> void:
	var eye: Transform3D = hub.room.transform * hub.room.pilot_eye
	AimHand.script_pose(hub.aiming.rig, hub.aiming.hand(), Transform3D(Basis.looking_at(Vector3.UP, Vector3.BACK),
		eye.origin), true)
	_frame(main, {}, Vector2.ZERO)
	AimHand.clear_scripted(hub.aiming.rig)


## The failure when no Workbench row or node builds `what`: names the scratch
## profile's banked components and what it has built, what the Workbench
## offers to build now and what it had selected (#1854), so a device run says
## why rather than only that.
static func no_row(hub: HubWiring, what: String) -> String:
	var model: HubModel = hub.text.model if hub.text != null else null
	if model == null:
		return "no Workbench row builds %s: the hub has no model" % what
	var banked: PackedStringArray = PackedStringArray()
	for id: String in model.profile.banked:
		banked.append("%s x%d" % [id, model.profile.banked[id]])
	return "no Workbench row builds %s: the profile banks [%s] and has built [%s]; the Workbench offers [%s]; selected %s" % [
		what, ", ".join(banked), ", ".join(model.profile.crafted), ", ".join(model.craftable()), hub.text.selected()]


## Stick left until no station is in use: the Workbench flips back through
## its pages first (#1771), the Fitting Bay steps back to its ship.
static func leave_station(main: Node, hub: HubWiring) -> void:
	for i: int in HubStationSelect.FLIPS_MOST:
		if not hub.is_open() or hub.stations == null or hub.stations.in_use == "":
			return
		_tap(main, {}, STICK_LEFT)


## Inside the station in use, moves the stick from the top row down until the
## selected row does `want` and presses A on it. False when no row does. A fit
## or move in the Fitting Bay's ship (#1366) first takes its slot, as a pilot
## would, and steps back to the ship if the slot does not offer it.
static func press_in_station(main: Node, hub: HubWiring, want: Dictionary) -> bool:
	if AcceptanceBenchPick.applies(hub):  # The Workbench: flip its pages, point at the node (#1771).
		return AcceptanceBenchPick.press(main, hub, want)
	if _press_from_top(main, hub, want):
		return true
	var slot: Dictionary = {"action": HubFitBay.ACTION_SLOT, "slot": want.get("slot", "")}
	if not want.has("slot") or not _press_from_top(main, hub, slot):
		return false
	if _press_from_top(main, hub, want):
		return true
	_tap(main, {}, STICK_LEFT)  # Back to the ship, still in the station.
	return false


static func _press_from_top(main: Node, hub: HubWiring, want: Dictionary) -> bool:
	for i: int in MAX_MOVES:
		var before: int = hub.text.selected_line()
		_tap(main, {}, STICK_UP)
		if hub.text.selected_line() == before:
			break
	for i: int in MAX_MOVES:
		if not hub.is_open():
			return false
		if hub.text.selected() == want:
			_tap(main, A, Vector2.ZERO)
			_finish_launch(main, hub)
			return true
		var line: int = hub.text.selected_line()
		_tap(main, {}, STICK_DOWN)
		if hub.text.selected_line() == line:
			return false
	return false


## A pressed launch leaves once its glow and fade out are over (#1396): flies
## frames until it has, so a press on the launch row returns with the hub left.
static func _finish_launch(main: Node, hub: HubWiring) -> void:
	for i: int in ceili(LAUNCH_SECONDS / FRAME):
		if not hub.launching.is_launching():
			return
		_frame(main, {}, Vector2.ZERO)


## A frame with nothing held, then one with `buttons` and `stick` held.
static func _tap(main: Node, buttons: Dictionary, stick: Vector2) -> void:
	_frame(main, {}, Vector2.ZERO)
	_frame(main, buttons, stick)


## Flies idle frames until the pilot stands at the chosen station's place and
## the hop's cover is clear (#1772), as the pilot waits. True once it is. The
## first frame is always flown: on presets 2 to 4 the hop starts after A (#1862).
static func wait_hopped(main: Node, hub: HubWiring) -> bool:
	_frame(main, {}, Vector2.ZERO)
	for i: int in HOP_FRAMES_MAX:
		if hub.hop == null or (not hub.hop.hopping() and hub.launching.cover <= 0.0):
			return true
		_frame(main, {}, Vector2.ZERO)
	return false


## Flies idle frames while the stations' pictures are still being built as
## the base opens (#1567), and while the room is still covered by the docking
## scene and its fade in (#1826): the stick and A do nothing until then, as
## for the pilot. True once they would.
static func wait_opened(main: Node, hub: HubWiring) -> bool:
	for i: int in OPENING_FRAMES_MAX:
		if not _opening(hub):
			return true
		_frame(main, {}, Vector2.ZERO)
	return not _opening(hub)


static func _opening(hub: HubWiring) -> bool:
	return (hub.stations != null and hub.stations.opening()) or hub.launching.holding()


static func _frame(main: Node, buttons: Dictionary, stick: Vector2) -> void:
	var values: Dictionary = ControllerSampler.idle_values()
	values["buttons"] = buttons
	values["right_stick"] = stick
	main.call("apply_controls", values)
	main.call("advance_frame", FRAME)


static func _remove_scratch() -> void:
	for path: String in [PROFILE_FILE, FITTING_FILE]:
		for each: String in [path, SafeFileWrite.temp_path(path)]:
			if FileAccess.file_exists(each):
				DirAccess.remove_absolute(each)
