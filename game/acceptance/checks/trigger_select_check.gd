extends RefCounted

## The `trigger_selects` check (#1586, #1538, PLT-5, DEV-1, DEV-6, decision
## record 0005), lane-c's file under `acceptance/checks/`. In `suites/m6/hands.json`:
##
##     {"id": "trigger_selects", "run": 12345, "replay": "res://...craft_and_fit_idle.replay",
##      "checks": ["no_script_errors", "trigger_selects"]}
##
## After the replay the ship is lost and restart pressed, so the hub opens in
## the room (`hub_room_check.gd`), and the pilot launches with A
## (`launch_fade_check.gd`): the replay's own session takes no live controls,
## the launched one does. In flight, right-handed and then left-handed, the
## pointing hand's trigger is held for a second and released: the ship must
## fire primary shots, and the trigger must confirm nothing: no dev menu, no
## hub, no station in use and no new session.
##
## The ship is then lost again, so the hub reopens. Right-handed and again left-handed,
## a scripted aim pose points at the Fitting Bay: the other hand's trigger is
## pulled and released and must take nothing into use, then the pointing
## hand's trigger is pulled and released and must open the bay. The bay is left
## with the pointing hand's stick. A tap opens the dev menu; pointed at its
## Close row, the other hand's trigger must leave it open and the pointing
## hand's must close it (`AcceptanceAimProbe.menu_close_by_trigger`).
##
## The triggers are scripted through the frame's controller values
## (`right_trigger` / `left_trigger`) and the aim through `AimHand.script_pose`.
## No headset session reads a scripted pose, so there the step says it was
## skipped. The profile and fitting are kept in scratch files, and the hand
## mode is put back as it was.

const CHECK: String = "trigger_selects"
const HubRoomCheck := preload("res://acceptance/checks/hub_room_check.gd")
const LaunchFadeCheck := preload("res://acceptance/checks/launch_fade_check.gd")
const MenuAtBase := preload("res://acceptance/checks/menu_at_base_check.gd")
const PROFILE_FILE: String = "user://meltdown_acceptance_trigger_selects_profile.json"
const FITTING_FILE: String = "user://meltdown_acceptance_trigger_selects_fitting.json"
const HANDS: Array[String] = [AimHand.RIGHT, AimHand.LEFT]
## One frame per simulation tick; a hold of 60 ticks is one second.
const TICK: float = 1.0 / 60.0
const HOLD_TICKS: int = 60


static func judges() -> Dictionary[String, Callable]:
	return {CHECK: _judge}


static func _judge(_step: AcceptanceStep, runner: AcceptanceRunner, measurements: Dictionary) -> Array:
	if not runner.flown():
		return [AcceptanceReport.RESULT_FAIL, "no replay was flown"]
	if AimHand.headset_running():
		return [AcceptanceReport.RESULT_SKIPPED, "a headset session reads no scripted pose"]
	return judge(runner.main, measurements, AcceptanceAimProbe.pull)


## The whole step from the scene after its replay. `pull` is `func(main, hand)`:
## one frame with that hand's trigger pulled, then one released. Without
## `fly` only the base half runs. The unit test passes a `pull` that ignores
## the trigger, without `fly`, to see the check fail.
static func judge(main: Node, measurements: Dictionary, pull: Callable, fly: bool = true) -> Array:
	var rig: Node = main.get_node_or_null("XRRig")
	var mapping: ThumbstickMapping = main.get("mapping") as ThumbstickMapping
	var hub: HubWiring = main.get("hub") as HubWiring
	var menu: DevMenuWiring = main.get("dev_menu") as DevMenuWiring
	var level_start: LevelStart = main.get("level_start") as LevelStart
	if rig == null or mapping == null or hub == null or menu == null or level_start == null or level_start.run == null:
		return [AcceptanceReport.RESULT_FAIL, "the scene has no rig, mapping, hub, dev menu or run"]
	_remove_scratch()
	level_start.run.store = ProfileStore.new(PROFILE_FILE)
	level_start.run.ship.fittings = FittingStore.new(FITTING_FILE)
	var was_left_handed: bool = mapping.left_handed
	mapping.left_handed = false  # The launch and the restarts below are A.
	var verdict: Array = [AcceptanceReport.RESULT_PASS, ""]
	if fly:
		verdict = HubRoomCheck.judge_open_room(main, hub, measurements)
		if verdict[0] == AcceptanceReport.RESULT_PASS:
			verdict = LaunchFadeCheck.judge_launch(main, hub, measurements)
		if verdict[0] == AcceptanceReport.RESULT_PASS:
			verdict = _in_flight(main, mapping, hub, menu, measurements)
	mapping.left_handed = false
	if verdict[0] == AcceptanceReport.RESULT_PASS:
		verdict = HubRoomCheck.judge_open_room(main, hub, measurements)
	if verdict[0] == AcceptanceReport.RESULT_PASS:
		var arrival: String = HubRoomCheck.wait_for_arrival(main, hub)
		verdict = [AcceptanceReport.RESULT_FAIL, arrival] if arrival != "" else _at_the_base(main, rig, mapping, hub, menu, pull)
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
	return [AcceptanceReport.RESULT_PASS, "in both hand modes the held trigger fired %s in flight and confirmed nothing, and at the base the pointing trigger opened the Fitting Bay and closed the menu while the other trigger did neither" %
		measurements.get("primary_shots", {})]


## The Fitting Bay and the menu's Close row, by trigger, in both hand modes.
static func _at_the_base(main: Node, rig: Node, mapping: ThumbstickMapping, hub: HubWiring, menu: DevMenuWiring,
		pull: Callable) -> Array:
	if hub.stations == null or hub.room == null or not hub.stations.visible:
		return [AcceptanceReport.RESULT_FAIL, "the hub opened without its stations"]
	for hand: String in HANDS:
		mapping.left_handed = hand == AimHand.LEFT
		var problem: String = station_problem(main, rig, hub, hand, pull)
		if problem != "":
			return [AcceptanceReport.RESULT_FAIL, "at the base, %s hand: %s" % [hand, problem]]
		MenuAtBase.tap(main)
		if not menu.is_open():
			return [AcceptanceReport.RESULT_FAIL, "a tap at the base did not open the menu, %s hand" % hand]
		problem = AcceptanceAimProbe.menu_close_by_trigger(main, rig, menu, hand, pull)
		if problem != "":
			return [AcceptanceReport.RESULT_FAIL, "in the open menu, %s hand: %s" % [hand, problem]]
	return [AcceptanceReport.RESULT_PASS, ""]


## Points `hand` at the Fitting Bay; the other trigger must take nothing into
## use and `hand`'s must open the bay, which the pointing stick then leaves.
## "" when all of that held, else what went wrong.
static func station_problem(main: Node, rig: Node, hub: HubWiring, hand: String, pull: Callable) -> String:
	var stations: HubStations = hub.stations
	var room: HubRoom = hub.room
	var bay: Vector3 = room.transform * room.station_points()[HubFitBay.STATION]
	var from: Vector3 = room.transform * Vector3(AcceptanceAimProbe.side(hand, 0.2), -0.4, -0.3)
	AimHand.script_pose(rig, hand, AcceptanceAimProbe.aim(from, bay))
	AcceptanceAimProbe.frame(main)
	if stations.highlighted_id() != HubFitBay.STATION:
		return "pointing at the Fitting Bay highlighted '%s'" % stations.highlighted_id()
	pull.call(main, AcceptanceAimProbe.other(hand))
	if stations.in_use != "":
		return "the other hand's trigger took '%s' into use" % stations.in_use
	pull.call(main, hand)
	AimHand.clear_scripted(rig)
	AcceptanceAimProbe.frame(main)
	if stations.in_use != HubFitBay.STATION:
		return "the pointing hand's trigger on the Fitting Bay took '%s' into use" % stations.in_use
	stations.advance(HubStations.SETTLE_SECONDS)
	AcceptanceAimProbe.frame(main, hand, AcceptanceAimProbe.LEFT_PUSH)
	AcceptanceAimProbe.frame(main)
	stations.advance(HubStations.SETTLE_SECONDS)
	if stations.in_use != "":
		return "the pointing hand's stick left did not leave the Fitting Bay"
	return ""


## In flight, each hand mode: the pointing trigger held fires and confirms nothing.
static func _in_flight(main: Node, mapping: ThumbstickMapping, hub: HubWiring, menu: DevMenuWiring,
		measurements: Dictionary) -> Array:
	var shots: Dictionary = {}
	for hand: String in HANDS:
		mapping.left_handed = hand == AimHand.LEFT
		var held: Dictionary = hold(main, hand, HOLD_TICKS)
		shots[hand] = held["primary_shots"]
		if str(held["problem"]) != "":
			return [AcceptanceReport.RESULT_FAIL, "in flight, %s hand: %s" % [hand, held["problem"]]]
		if int(held["primary_shots"]) < 1:
			return [AcceptanceReport.RESULT_FAIL, "in flight, %s hand: the held trigger fired no primary shot in %d ticks" % [hand, HOLD_TICKS]]
		if menu.is_open() or hub.is_open():
			return [AcceptanceReport.RESULT_FAIL, "in flight, %s hand: the held trigger opened the %s" % [hand, "menu" if menu.is_open() else "hub"]]
	measurements["primary_shots"] = shots
	return [AcceptanceReport.RESULT_PASS, ""]


## Holds `hand`'s trigger for `ticks` frames of one tick each, then releases it
## for as many. Returns the primary shots ship 0 fired meanwhile and "problem":
## why the hold left flight (another session, the hub, a station in use), or "".
static func hold(main: Node, hand: String, ticks: int) -> Dictionary:
	var session: LocalSession = main.get("session") as LocalSession
	var hub: HubWiring = main.get("hub") as HubWiring
	var seen: Dictionary = {}
	for projectile: Projectile in session.sim.projectiles:
		seen[projectile] = true
	var result: Dictionary = {"primary_shots": 0, "problem": ""}
	for tick: int in ticks * 2:
		var values: Dictionary = ControllerSampler.idle_values()
		if tick < ticks:
			values[hand + "_trigger"] = 1.0
		main.call("apply_controls", values)
		main.call("advance_frame", TICK)
		if main.get("session") != session:
			result["problem"] = "the held trigger left the level at tick %d" % tick
			return result
		if hub.is_open() or (hub.stations != null and hub.stations.in_use != ""):
			result["problem"] = "the held trigger reached the base at tick %d" % tick
			return result
		for projectile: Projectile in session.sim.projectiles:
			if seen.has(projectile) or projectile.owner_index != 0 or projectile.secondary_slot >= 0:
				continue
			seen[projectile] = true
			result["primary_shots"] += 1
	return result


static func _remove_scratch() -> void:
	for path: String in [PROFILE_FILE, FITTING_FILE]:
		for each: String in [path, SafeFileWrite.temp_path(path)]:
			if FileAccess.file_exists(each):
				DirAccess.remove_absolute(each)
