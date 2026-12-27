extends RefCounted

## The `hub_stations` check (#1299, CRW-2, CRF-3, CRF-4, PLT-5, decision
## record 0012), lane-c's file under `acceptance/checks/`. In
## `suites/m6/base.json`:
##
##     {"id": "hub_stations", "run": 12345, "replay": "res://...craft_and_fit_idle.replay",
##      "profile": "res://acceptance/fittings/craft_and_fit_profile.json",
##      "checks": ["no_script_errors", "hub_stations"]}
##
## After the replay the ship is lost and restart pressed, as a lost run opens
## the hub, with the profile and fitting kept in scratch files. Scripted
## controller values then go through the scene's own `apply_controls` and
## `advance_frame`: the stick steps to the craft station and A takes it into
## use, which must show its rows while the others show only their titles; its
## screen must show the selected upgrade's cost with what is held, and every
## buildable and locked upgrade, selected by flipping the Workbench's pages
## with the stick and pointing the aim at it (#1771), must show its cost
## while selected (#1317, #1394), and the stick's up and down must not move
## the selection; its first ready weapon is built by pointing at it and
## pressing A; the fit station mounts it in Primary 1; the
## launch station's launch row leaves the hub. Before that, one station is
## left with B and another with the left trigger (#2528), each in one press.
## The new run must fly the weapon
## first. The flat panel must stay hidden throughout. It moves the run on, so
## it is the step's last check. Pointing at a station is covered by unit tests;
## how it feels stays human-checked in the headset.

const CHECK: String = "hub_stations"
const PROFILE_FILE: String = "user://meltdown_acceptance_hub_stations_profile.json"
const FITTING_FILE: String = "user://meltdown_acceptance_hub_stations_fitting.json"
const SLOT: String = "primary[0]"
const ROOM_CHECK: GDScript = preload("res://acceptance/checks/hub_room_check.gd")
## Each station left in one press, and the right-handed control that leaves it (#2528).
const LEAVES: Dictionary[String, String] = {"crew": "right_button_upper", "fit": "left_trigger"}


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
	_remove_scratch()
	level_start.run.store = ProfileStore.new(PROFILE_FILE)
	level_start.run.ship.fittings = FittingStore.new(FITTING_FILE)
	var verdict: Array = ROOM_CHECK.judge_open_room(main, hub, measurements)
	if verdict[0] == AcceptanceReport.RESULT_PASS:
		verdict = _craft_fit_launch(main, hub, measurements)
	if hub.is_open():
		hub.close()
	_remove_scratch()
	return verdict


static func _craft_fit_launch(main: Node, hub: HubWiring, measurements: Dictionary) -> Array:
	if hub.stations == null or (hub.panel != null and hub.panel.visible):
		return [AcceptanceReport.RESULT_FAIL, "the hub opened on the flat panel, not the stations"]
	var left: String = _leave_with_b_and_trigger(main, hub)
	if left != "":
		return [AcceptanceReport.RESULT_FAIL, left]
	var weapon: String = AcceptanceCraftAndFitCheck.first_weapon(hub.text.model)
	measurements["crafted"] = weapon
	if weapon == "":
		return [AcceptanceReport.RESULT_FAIL, "the profile's bank builds no weapon"]
	if not AcceptanceCraftAndFitCheck.choose_station(main, hub, "craft"):
		return [AcceptanceReport.RESULT_FAIL, "the stick and A did not take the craft station into use"]
	var shown: String = _only_in_use_shows_rows(hub)
	if shown == "":
		shown = _workbench_shows_costs(main, hub, measurements)
	if shown != "":
		return [AcceptanceReport.RESULT_FAIL, shown]
	if not AcceptanceCraftAndFitCheck.press_in_station(main, hub, {"action": HubText.ACTION_CRAFT, "id": weapon}):
		return [AcceptanceReport.RESULT_FAIL, "no row of the craft station builds %s" % weapon]
	AcceptanceCraftAndFitCheck._frame(main, {}, Vector2.ZERO)  # The frame after the build's writes the file (#2585).
	if not ProfileStore.new(PROFILE_FILE).load_profile().crafted.has(weapon):
		return [AcceptanceReport.RESULT_FAIL, "building %s was not saved to the profile" % weapon]
	if not AcceptanceCraftAndFitCheck.choose_station(main, hub, "fit") or not \
			AcceptanceCraftAndFitCheck.press_in_station(main, hub, {"action": HubText.ACTION_FIT, "slot": SLOT, "id": weapon}):
		return [AcceptanceReport.RESULT_FAIL, "no row of the fit station mounts %s in %s" % [weapon, SLOT]]
	if FittingStore.new(FITTING_FILE).load_fitting().primary[0] != weapon:
		return [AcceptanceReport.RESULT_FAIL, "mounting %s was not saved to the fitting" % weapon]
	var granted: String = hub.text.model.tree.get_upgrade(weapon).grants
	if not AcceptanceCraftAndFitCheck.choose_station(main, hub, "launch") or not \
			AcceptanceCraftAndFitCheck.press_in_station(main, hub, {"action": HubText.ACTION_LAUNCH}) or hub.is_open():
		return [AcceptanceReport.RESULT_FAIL, "the launch station did not leave the hub: %s" % hub.reason_text()]
	var flown: Array[String] = LevelStart.local_loadout(main.get("session") as LocalSession).ids_of("primary")
	measurements["primary"] = ",".join(flown)
	if flown.is_empty() or flown[0] != granted:
		return [AcceptanceReport.RESULT_FAIL, "the run flies primary %s, expected %s first" % [flown, granted]]
	return [AcceptanceReport.RESULT_PASS, "built %s at the craft station, mounted it at the fit station, launched" %
		weapon]


## "" when the station in use shows rows, no more than the hub file allows
## (#1300: the title, `max_rows_visible` rows, a note and a reason), and every
## other one only its title, with an open board's first line.
static func _only_in_use_shows_rows(hub: HubWiring) -> String:
	if hub.stations.texts().size() < 2 and _caption(hub).is_empty():
		return "the station in use shows no rows: %s" % [hub.stations.texts()]
	if hub.stations.in_use != HubFitBay.STATION and hub.stations.texts().size() > hub.text.rows_shown() + 3:
		return "the station in use shows %d lines: %s" % [hub.stations.texts().size(), hub.stations.texts()]
	for id: String in hub.stations.ids:
		if hub.stations.screen(id) == null:
			continue  # The hangar door's wall always shows its buttons (#2753).
		var words: Node = hub.room.get_node_or_null("Station_%s/Screen/%s" % [id, HubStationScreen.NODE_NAME])
		var count: int = 0
		for label: Node in words.get_children() if words != null else []:
			count += 1 if label is Label3D and (label as Label3D).visible else 0
		# The crew's board stays open: its title and how many were rescued, then figures (#3065).
		var most: int = 2 if hub.stations.screen(id).stays_open else 1
		if id != hub.stations.in_use and (count < 1 or count > most):
			return "the %s station shows %d lines, expected its title only" % [id, count]
	return ""


## "" when the craft station's screen shows its selected upgrade's cost, and
## selecting each upgrade in turn shows its cost (#1394): since #1351 a cost
## shows only under the selected upgrade. Since #1771 the stick flips the
## Workbench's pages and the aim selects; its up and down must move nothing.
static func _workbench_shows_costs(main: Node, hub: HubWiring, measurements: Dictionary) -> String:
	var model: HubModel = hub.text.model
	var id: String = str(hub.text.selected().get("id", ""))
	if id == "":
		return "the craft station selects no upgrade"
	var cost: String = AcceptanceWorkbenchCosts.cost_line(model, id)
	measurements["cost"] = cost
	var screen: Callable = func() -> Array: return hub.stations.texts() + _caption(hub)
	if not screen.call().has(cost):
		return "the craft station's screen does not show \"%s\": %s" % [cost, screen.call()]
	var seen: Dictionary[String, Array] = {}
	for node: String in HubCraftTree.order(model):
		if not AcceptanceBenchPick.point_at(main, hub, node):
			return "the stick's pages and the aim could not select %s at the craft station" % node
		seen[node] = (screen.call() as Array).duplicate()
		if seen.size() == 1:
			var held: String = _stick_holds(main, hub)
			if held != "":
				return held
	measurements["costs_seen"] = seen.size()
	return AcceptanceWorkbenchCosts.judge(model, seen)


## "" when the stick's up and down leave the item the aim selected as it is
## (#1771: a push between pointing and pressing moves nothing under the ray).
static func _stick_holds(main: Node, hub: HubWiring) -> String:
	var chosen: String = AcceptanceBenchPick.selected(hub)
	for delta: int in [1, -1]:
		_stick(main, delta)
		if AcceptanceBenchPick.selected(hub) != chosen:
			return "stick %s moved the Workbench's selection from %s to %s" % [
				"down" if delta > 0 else "up", chosen, AcceptanceBenchPick.selected(hub)]
	return ""


## What the Workbench's filled tree says in place of rows (#1556): its
## caption's words and its cost icons read back as cost lines; [] elsewhere.
static func _caption(hub: HubWiring) -> Array[String]:
	var view: HubTreeView = hub.stations.tree_view(hub.stations.in_use)
	var out: Array[String] = []
	if view != null and view.visible and view.picture.visible and view.picture.card.visible:
		out.append_array(view.picture.card.words())
		out.append_array(AcceptanceWorkbenchCosts.caption_lines(hub.text.model, view.picture.card))
	return out


## "" when B leaves one station and the left trigger another, each in one
## press through the scene's own controls, as the pilot leaves (#2528).
static func _leave_with_b_and_trigger(main: Node, hub: HubWiring) -> String:
	for id: String in LEAVES:
		if not AcceptanceCraftAndFitCheck.choose_station(main, hub, id):
			return "the stick and A did not take the %s station into use" % id
		for held: bool in [false, true, false]:
			var values: Dictionary = ControllerSampler.idle_values()
			if held and LEAVES[id].ends_with("_trigger"):
				values[LEAVES[id]] = 1.0
			elif held:
				values["buttons"] = {LEAVES[id]: true}
			main.call("apply_controls", values)
			main.call("advance_frame", AcceptanceCraftAndFitCheck.FRAME)
		if not hub.is_open() or hub.stations.in_use != "":
			return "one press of %s did not leave the %s station (in use: '%s')" % [LEAVES[id], id, hub.stations.in_use]
	return ""


## One stick move through the scene's own controls: a frame with nothing held,
## then one with the stick held up (-1) or down (1), as `AcceptanceCraftAndFitCheck` taps.
static func _stick(main: Node, delta: int) -> void:
	for stick: Vector2 in [Vector2.ZERO, Vector2(0.0, -float(delta))]:
		var values: Dictionary = ControllerSampler.idle_values()
		values["right_stick"] = stick
		main.call("apply_controls", values)
		main.call("advance_frame", AcceptanceCraftAndFitCheck.FRAME)


static func _remove_scratch() -> void:
	for path: String in [PROFILE_FILE, FITTING_FILE]:
		for each: String in [path, SafeFileWrite.temp_path(path)]:
			if FileAccess.file_exists(each):
				DirAccess.remove_absolute(each)
