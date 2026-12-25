extends RefCounted

## Leaving a home base station with B or the other hand's trigger, the mirror
## of entering it with A or the pointing trigger (#2528, part 3 of #2519;
## CRW-2, PLT-5, DEV-7). One press leaves, as stick left does; with a pin chosen
## at the Fitting Bay it goes back to the pins first (#3039); with no station in use
## it does nothing. Left-handed, Y and the right trigger leave instead. Leaving
## writes no profile, fitting or simulation state (MP-2, ARC-3).

const Stations := preload("res://tests/test_hub_stations.gd")
const RIG_SCENE: String = "res://xr/xr_rig.tscn"
const FRAME_S: float = 1.0 / 60.0
## Stations a leave is tried from: plain rows, the Workbench's pages, the bay's depth, the door.
const TRIED: Array[String] = ["crew", "craft", "fit", "launch"]


## Where the stations stand after leaving: the station in use, the highlighted one and the hub text's place.
static func _place(stations: HubStations) -> String:
	return "in use '%s', highlighted %s, hub on '%s', slot '%s'" % [stations.in_use, stations.highlighted_id(),
		stations.hub.get("station"), stations.hub.get("fit_slot")]


## Stick left until no station is in use, as the pilot leaves today.
static func _stick_out(stations: HubStations) -> void:
	for i: int in HubStationSelect.FLIPS_MOST:
		if stations.in_use == "":
			return
		Stations._tap(stations, DevMenuModel.LEFT)


## Selects the bay's first slot row and presses A on it, so the bay stands one level deep.
static func _into_slot(stations: HubStations) -> bool:
	for i: int in 20:
		if str(stations.hub.call("selected").get("action", "")) == HubFitBay.ACTION_SLOT:
			Stations._tap(stations, DevMenuModel.CONFIRM)
			return str(stations.hub.get("fit_slot")) != ""
		Stations._tap(stations, DevMenuModel.DOWN)
	return false


func test_one_leave_press_ends_where_stick_left_does() -> String:
	var stations: HubStations = Stations._open(Stations._hub(Stations._rich_profile()))
	var problem: String = ""
	for id: String in TRIED:
		if not stations.ids.has(id):
			problem = "the room has no %s station" % id
			break
		HubStationSelect.select(stations, id)
		_stick_out(stations)
		var by_stick: String = _place(stations)
		HubStationSelect.select(stations, id)
		if stations.in_use != id:
			problem = "could not take %s into use" % id
			break
		var result: Dictionary = Stations._tap(stations, HubStickRepeat.LEAVE)
		if not result.is_empty():
			problem = "leaving %s pressed something: %s" % [id, result]
		elif _place(stations) != by_stick:
			problem = "leaving %s: %s, stick left gave %s" % [id, _place(stations), by_stick]
		if problem != "":
			break
	Stations._free(stations)
	return problem


func test_the_bay_goes_back_to_the_pins_then_is_left() -> String:
	var hub: HubText = Stations._hub(Stations._rich_profile())
	var stations: HubStations = Stations._open(hub)
	var problem: String = ""
	var weapon: String = AcceptanceCraftAndFitCheck.first_weapon(hub.model)
	Stations._use(stations, "craft")  # A built weapon, so the bay's slot rows can be pressed.
	Stations._press(stations, hub, {"action": HubText.ACTION_CRAFT, "id": weapon})
	HubStationSelect.select(stations, "fit")
	var kept: String = hub.model.profile.to_json() + hub.model.fitting.to_json()
	if not _into_slot(stations):
		problem = "A on the bay's slot row did not choose a slot"
	else:
		Stations._tap(stations, HubStickRepeat.LEAVE)
		if stations.in_use != "fit" or str(stations.hub.get("fit_slot")) != "":
			problem = "one leave press at a pin went to '%s' on '%s'" % [stations.in_use, stations.hub.get("fit_slot")]
		Stations._tap(stations, HubStickRepeat.LEAVE)
		if problem == "" and stations.in_use != "":
			problem = "a second leave press stayed at '%s'" % stations.in_use
		elif problem != "":
			pass
		elif stations.highlighted_id() != "fit":
			problem = "leaving the bay highlighted %s" % stations.highlighted_id()
		else:
			HubStationSelect.select(stations, "fit")
			if str(stations.hub.get("fit_slot")) != "":
				problem = "the bay opened again inside slot %s" % stations.hub.get("fit_slot")
			elif hub.model.profile.to_json() + hub.model.fitting.to_json() != kept:
				problem = "leaving the bay changed the profile or fitting"
	Stations._free(stations)
	return problem


func test_leaving_does_nothing_while_choosing() -> String:
	var stations: HubStations = Stations._open(Stations._hub(Stations._rich_profile()))
	var before: String = _place(stations)
	var result: Dictionary = Stations._tap(stations, HubStickRepeat.LEAVE)
	var problem: String = ""
	if not result.is_empty() or _place(stations) != before:
		problem = "a leave press while choosing changed %s to %s (%s)" % [before, _place(stations), result]
	Stations._free(stations)
	return problem


func test_a_held_leave_counts_once_and_not_through_opening() -> String:
	var stepper: HubStickRepeat = HubStickRepeat.new()
	var held: Dictionary = {HubStickRepeat.LEAVE: true}
	if stepper.read({}) != "" or stepper.read(held) != HubStickRepeat.LEAVE:
		return "a leave press did not count on its frame"
	stepper.advance(2.0)
	if stepper.read(held) != "":
		return "a held leave press counted again"
	if stepper.read({}) != "" or stepper.read(held) != HubStickRepeat.LEAVE:
		return "a second leave press did not count"
	stepper.hold_all()
	if stepper.read(held) != "":
		return "a leave held as the base opened counted"
	if stepper.read({}) != "" or stepper.read(held) != HubStickRepeat.LEAVE:
		return "a leave pressed after the opening did not count"
	if stepper.read({DevMenuModel.CONFIRM: true, HubStickRepeat.LEAVE: false}) != DevMenuModel.CONFIRM:
		return "A no longer counts beside the leave action"
	return ""


func test_b_and_the_other_trigger_leave_and_swap_left_handed() -> String:
	for left_handed: bool in [false, true]:
		var hand: String = AimHand.LEFT if left_handed else AimHand.RIGHT
		var leaves: Array[String] = [AimHand.leave_button(hand), AimHand.trigger_button(AimHand.other(hand))]
		var not_leaves: Array[String] = [AimHand.leave_button(AimHand.other(hand))]
		for button: String in leaves + not_leaves:
			var problem: String = _press_inside(left_handed, button, leaves.has(button))
			if problem != "":
				return "%s hand, %s: %s" % [hand, button, problem]
	return ""


## Opens the base through `HubWiring` in the hand mode, takes the crew station
## into use with the hand's A or X, presses `button` and checks whether it left.
static func _press_inside(left_handed: bool, button: String, should_leave: bool) -> String:
	var rig: Node3D = (load(RIG_SCENE) as PackedScene).instantiate() as Node3D
	var mapping: ThumbstickMapping = ThumbstickMapping.new()
	mapping.left_handed = left_handed
	rig.set("mapping", mapping)
	var hub: HubWiring = HubWiring.new()
	hub.panel = HubPanel.new()
	hub.text = Stations._hub(Stations._rich_profile())
	hub.stations = Stations._open(hub.text)
	hub.room = hub.stations.get_parent() as HubRoom
	hub.aiming.rig = rig
	var hand: String = AimHand.hand_on(rig)
	var problem: String = ""
	_frame(hub, "")
	_frame(hub, AimHand.confirm_button(hand))
	var entered: String = hub.stations.in_use
	_frame(hub, "")
	_frame(hub, button)
	if entered == "":
		problem = "A did not take a station into use"
	elif should_leave and hub.stations.in_use != "":
		problem = "did not leave %s" % entered
	elif not should_leave and hub.stations.in_use != entered:
		problem = "left %s, though it is not this hand mode's leave button" % entered
	elif hub.launching.is_launching():
		problem = "started a launch"
	Stations._free(hub.stations)
	hub.panel.free()
	rig.free()
	return problem


## One frame as `main.gd` runs it, with `button` ("" for none) held.
static func _frame(hub: HubWiring, button: String) -> void:
	var values: Dictionary = ControllerSampler.idle_values()
	values["buttons"] = {button: true} if button != "" else {}
	hub.read(values)
	hub.stations.advance(FRAME_S)
	hub.update(false, Transform3D.IDENTITY, FRAME_S)


func test_the_other_trigger_pulled_on_a_screen_becomes_the_leave() -> String:
	var trigger: PointingTrigger = PointingTrigger.load_file()
	for hand: String in [AimHand.RIGHT, AimHand.LEFT]:
		trigger.read(ControllerSampler.idle_values(), "")
		var values: Dictionary = ControllerSampler.idle_values()
		values[AimHand.other(hand) + "_trigger"] = 1.0
		trigger.read(ControllerSampler.idle_values(), "hub")
		if not AimHand.leave_held(trigger.read(values, "hub"), hand):
			return "%s hand: the %s trigger pulled at the base does not leave" % [hand, AimHand.other(hand)]
		if AimHand.leave_held(trigger.read(values, ""), hand):
			return "%s hand: the %s trigger in flight would leave a station" % [hand, AimHand.other(hand)]
	return ""


func test_leaving_plays_the_back_sound() -> String:
	var table: HubSoundTable = HubSoundTable.load_file()
	var inside: Dictionary = {"in_use": "crew", "highlighted": 0, "line": 2}
	var out: Dictionary = {"in_use": "", "highlighted": 0, "line": 0}
	if table.event(inside, out, HubStickRepeat.LEAVE, {}) != HubSoundTable.BACK:
		return "leaving with B plays '%s', not the back sound" % table.event(inside, out, HubStickRepeat.LEAVE, {})
	if table.event(out, out, HubStickRepeat.LEAVE, {}) != "":
		return "B while choosing plays a sound"
	return ""
