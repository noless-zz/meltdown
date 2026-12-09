extends RefCounted

## Left-handed mode where pointing selects at the home base and on the end
## screens (#1496, PLT-5, CRW-2, ARC-3, MP-2): the base's stations are stepped,
## pointed at and taken into use by the pointing hand only, and the end screen's
## press is the pointing hand's lower button. Split from
## `test_left_handed_pointing.gd`, which keeps the shared helpers (#2033).

const Pointing := preload("res://tests/test_left_handed_pointing.gd")
const Stations := preload("res://tests/test_hub_stations.gd")
const HubMain := preload("res://tests/test_hub_wiring.gd")
const HANDS: Array[String] = Pointing.HANDS

func test_the_base_is_stepped_pointed_and_confirmed_by_the_pointing_hand() -> String:
	var problem: String = ""
	for hand: String in HANDS:
		var rig: Node3D = Pointing._rig(hand)
		var hub: HubWiring = HubWiring.new()
		hub.panel = HubPanel.new()
		hub.text = Stations._hub(Stations._rich_profile())
		hub.stations = Stations._open(hub.text)
		hub.room = hub.stations.get_parent() as HubRoom
		hub.aiming.rig = rig
		problem = _check_base(hub, rig, hand)
		Stations._free(hub.stations)
		hub.panel.free()
		rig.free()
		if problem != "":
			return "%s hand: %s" % [hand, problem]
	return ""


static func _check_base(hub: HubWiring, rig: Node3D, hand: String) -> String:
	var stations: HubStations = hub.stations
	var passed: Dictionary = hub.read(Pointing._values(hand, Vector2(1.0, 0.0), true))
	if passed[hand + "_stick"] != Vector2.ZERO or not (passed["buttons"] as Dictionary).is_empty():
		return "the open base passed %s on to the ship" % passed
	Pointing._hub_frame(hub, Pointing._values(hand))
	var first: String = stations.highlighted_id()
	Pointing._hub_frame(hub, Pointing._values(Pointing._other(hand), Vector2(1.0, 0.0)))
	Pointing._hub_frame(hub, Pointing._values(hand))
	if stations.highlighted_id() != first:
		return "the other hand's stick stepped the stations"
	Pointing._hub_frame(hub, Pointing._values(hand, Vector2(1.0, 0.0)))
	Pointing._hub_frame(hub, Pointing._values(hand))
	if stations.highlighted_id() == first:
		return "the pointing hand's stick did not step the stations"
	# Each hand points at a different station: only the pointing hand's is picked.
	var points: Dictionary[String, Vector3] = hub.room.station_points()
	var side: float = -0.2 if hand == AimHand.LEFT else 0.2
	AimHand.script_pose(rig, hand, Pointing._aim(Vector3(side, -0.4, -0.3), points["logbook"]))
	AimHand.script_pose(rig, Pointing._other(hand),
			Pointing._aim(Vector3(-side, -0.4, -0.3), points["crew"]))
	Pointing._hub_frame(hub, Pointing._values(hand))
	if stations.highlighted_id() != "logbook":
		return "pointing picked %s, not the pointing hand's logbook" % stations.highlighted_id()
	Pointing._hub_frame(hub, Pointing._values(Pointing._other(hand), Vector2.ZERO, true))
	Pointing._hub_frame(hub, Pointing._values(hand))
	if stations.in_use != "":
		return "the other hand's lower button took %s into use" % stations.in_use
	Pointing._hub_frame(hub, Pointing._values(hand, Vector2.ZERO, true))
	if stations.in_use != "logbook":
		return "the pointing hand's lower button took '%s' into use, not the logbook" % stations.in_use
	return ""


func test_the_end_screens_press_is_the_pointing_hands_lower_button() -> String:
	var wiring: DestroyedWiring = DestroyedWiring.new()
	if wiring.restart_button() != DestroyedWiring.RESTART_BUTTON:
		return "without a rig the restart button is %s" % wiring.restart_button()
	var problem: String = ""
	for hand: String in HANDS:
		var runs: RefCounted = HubMain.new()
		var main: Node = runs.call("_run_main")
		(main.get("mapping") as ThumbstickMapping).left_handed = hand == AimHand.LEFT
		problem = _check_end_screen(runs, main, hand)
		runs.call("_done", main)
		if problem != "":
			return "%s hand: %s" % [hand, problem]
	return ""


## Loses the run's ship in the real main scene, then presses each hand's lower
## button once the prompt shows: only the pointing hand's opens the base.
static func _check_end_screen(runs: RefCounted, main: Node, hand: String) -> String:
	var hub: HubWiring = main.get("hub")
	var destroyed: DestroyedWiring = main.get("destroyed")
	if destroyed.restart_button() != AimHand.confirm_button(hand):
		return "the restart button is %s" % destroyed.restart_button()
	runs.call("_fly", main, 0.1)
	var lost: LocalSession = main.get("session")
	lost.sim.ships[0].hull = 0.0
	runs.call("_fly", main, 5.0)
	runs.call("_fly", main, HubMain.FRAME, {AimHand.confirm_button(Pointing._other(hand)): true})
	runs.call("_fly", main, HubMain.FRAME)
	if hub.is_open() or not destroyed.end_screen_up():
		return "the other hand's lower button answered the end screen"
	runs.call("_fly", main, HubMain.FRAME, {AimHand.confirm_button(hand): true})
	runs.call("_fly", main, HubMain.FRAME)
	if not hub.is_open() or main.get("session") != lost:
		return "the pointing hand's lower button did not open the base (open %s)" % hub.is_open()
	return ""
