extends RefCounted

## The `fit_on_ship` check (#1776, CRF-4, CMB-1, CRW-2, DEV-6, decision record
## 0005), lane-b's file under `acceptance/checks/`. In `suites/m6/base.json`:
##
##     {"id": "fit_on_ship", "run": 12345, "preset": 2, "replay": "res://...craft_and_fit_idle.replay",
##      "profile": "res://acceptance/fittings/craft_and_fit_profile.json",
##      "checks": ["no_script_errors", "fit_on_ship"]}
##
## After the replay the hub opens on the run with the profile and fitting in
## scratch files and its arrival fade waited out, as `fitting_ship` does.
## Scripted stick and A presses build the first secondary the Workbench offers
## and take the Fitting Bay into use: the cradle ship must carry a shown mark
## on every slot the bay lists, the part slots included (#2532). The aiming
## hand, scripted for the headset too, then points at every gun slot's mount
## and every part slot's in turn, the far side's lifted marks included
## (#2531): the aim must pick each, and a slot that selects a row must select
## its own. It then points at Secondary 1's mount: the bay
## must select that slot and ring its mount, and a screenshot is taken. A floats
## what fits round it (#3039); the hand points at the secondary there, the aim
## must pick it and a second screenshot is taken; A must save it to the fitting
## file and show its piece at the mount, and a third is taken. Whether fitting
## at the ship reads as work on the ship stays a headset check.

const CHECK: String = "fit_on_ship"
const ROOM_CHECK: GDScript = preload("res://acceptance/checks/hub_room_check.gd")
const SHIP_CHECK: GDScript = preload("res://acceptance/checks/fitting_ship_check.gd")
const PROFILE_FILE: String = "user://meltdown_acceptance_fit_on_ship_profile.json"
const FITTING_FILE: String = "user://meltdown_acceptance_fit_on_ship_fitting.json"
const SLOT: String = "secondary[0]"
## Every gun slot, both sides of the ship (#2531), and the part slots (#2532).
const GUN_SLOTS: Array[String] = ["primary[0]", "primary[1]", "secondary[0]", "secondary[1]", "shield", "hull", "engine"]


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
	_remove_scratch()
	level_start.run.store = ProfileStore.new(PROFILE_FILE)
	level_start.run.ship.fittings = FittingStore.new(FITTING_FILE)
	var verdict: Array = [AcceptanceReport.RESULT_FAIL, "the hub did not open"]
	if hub.open_for(level_start.run):
		var arrival: String = ROOM_CHECK.wait_for_arrival(main, hub)
		verdict = _fit_at_mount(runner, step.id, hub, measurements) if arrival == "" \
			else [AcceptanceReport.RESULT_FAIL, arrival]
	AimHand.clear_scripted(hub.aiming.rig)
	if hub.is_open():
		hub.close()
	_remove_scratch()
	return verdict


static func _fit_at_mount(runner: AcceptanceRunner, step_id: String, hub: HubWiring, measurements: Dictionary) -> Array:
	var main: Node = runner.main
	if hub.stations == null:
		return [AcceptanceReport.RESULT_FAIL, "the hub opened on the flat panel, not the stations"]
	var model: HubModel = hub.text.model
	var secondary: String = first_secondary(model)
	measurements["crafted"] = secondary
	if secondary == "" or not AcceptanceCraftAndFitCheck.press_row(main, hub, {"action": HubText.ACTION_CRAFT, "id": secondary}):
		return [AcceptanceReport.RESULT_FAIL, AcceptanceCraftAndFitCheck.no_row(hub,
			secondary if secondary != "" else "a secondary from the profile's bank")]
	if not AcceptanceCraftAndFitCheck.choose_station(main, hub, HubFitBay.STATION):
		return [AcceptanceReport.RESULT_FAIL, "the stick and A did not take the Fitting Bay into use"]
	var mounts: HubShipMounts = HubShipMounts.of(hub.room)
	var want: int = (hub.text.ship_mounts()["mounts"] as Array).size()
	measurements["marks"] = _shown(mounts)
	if mounts == null or _shown(mounts) != want:
		return [AcceptanceReport.RESULT_FAIL, "the cradle ship shows %d marks, the bay lists %d slots" %
			[_shown(mounts), want]]
	hub.stations.advance(HubStations.SETTLE_SECONDS)
	AcceptanceCraftAndFitCheck.aim_away(main, hub)
	var missed: String = _point_at_every_gun(main, hub, mounts, measurements)
	if missed != "":
		return [AcceptanceReport.RESULT_FAIL, missed]
	_aim_at_mount(hub, mounts)
	AcceptanceCraftAndFitCheck._frame(main, {}, Vector2.ZERO)
	measurements["pointed"] = mounts.selected
	if hub.text.selected() != {"action": HubFitBay.ACTION_SLOT, "slot": SLOT} or mounts.selected != SLOT:
		return [AcceptanceReport.RESULT_FAIL, "pointing at %s's mount selected %s and ringed \"%s\"" %
			[SLOT, hub.text.selected(), mounts.selected]]
	measurements["screenshot_mount"] = SHIP_CHECK._screenshot(runner, step_id, "mount")
	AcceptanceCraftAndFitCheck._tap(main, AcceptanceCraftAndFitCheck.A, Vector2.ZERO)
	if hub.text.fit_slot != SLOT:
		return [AcceptanceReport.RESULT_FAIL, "A with the aim on %s's mount chose \"%s\"" % [SLOT, hub.text.fit_slot]]
	var choices: HubFitFloat = HubFitFloat.of(hub.room)
	if choices == null or not choices.spots.has(secondary):
		return [AcceptanceReport.RESULT_FAIL, "%s does not float at %s's mount" % [secondary, SLOT]]
	_aim_at(hub, choices.at(secondary, hub.room))
	AcceptanceCraftAndFitCheck._frame(main, {}, Vector2.ZERO)
	measurements["choice_pointed"] = hub.stations.aim_point.pointed
	if hub.stations.aim_point.pointed != secondary or choices.selected != secondary \
			or hub.text.selected() != {"action": HubText.ACTION_FIT, "slot": SLOT, "id": secondary}:
		return [AcceptanceReport.RESULT_FAIL, "pointing at %s round the mount picked \"%s\" and selected %s" % [secondary,
			hub.stations.aim_point.pointed, hub.text.selected()]]
	measurements["screenshot_choices"] = SHIP_CHECK._screenshot(runner, step_id, "choices")
	AcceptanceCraftAndFitCheck._tap(main, AcceptanceCraftAndFitCheck.A, Vector2.ZERO)
	AimHand.clear_scripted(hub.aiming.rig)
	if FittingStore.new(FITTING_FILE).load_fitting().secondary[0] != secondary:
		return [AcceptanceReport.RESULT_FAIL, "fitting %s at the mount was not saved to the fitting" % secondary]
	if not mounts.pieces.has(SLOT) or not mounts.pieces[SLOT].visible:
		return [AcceptanceReport.RESULT_FAIL, "%s is fitted but shows no piece at %s's mount" % [secondary, SLOT]]
	measurements["screenshot_fitted"] = SHIP_CHECK._screenshot(runner, step_id, "fitted")
	return [AcceptanceReport.RESULT_PASS, "%d marks on the ship, %s pointed at and ringed, %s fitted and drawn there" %
		[measurements["marks"], SLOT, secondary]]


## The first secondary the profile can build now, or "".
static func first_secondary(model: HubModel) -> String:
	for id: String in model.craftable():
		if model.tree.get_upgrade(id).kind == HubText.FITS["secondary"]:
			return id
	return ""


## Points the aiming hand at each of `GUN_SLOTS`' mounts in turn; "" when
## the aim picked each and no other slot's row was selected, else what went
## wrong. A slot nothing in the profile fits selects no row (`HubFitMounts`).
static func _point_at_every_gun(main: Node, hub: HubWiring, mounts: HubShipMounts, measurements: Dictionary) -> String:
	var pointed: Array[String] = []
	for slot: String in GUN_SLOTS:
		if not mounts.marks.has(slot):
			return "%s has no mark on the ship" % slot
		_aim_at_mount(hub, mounts, slot)
		AcceptanceCraftAndFitCheck._frame(main, {}, Vector2.ZERO)
		var row_slot: String = str(hub.text.selected().get("slot", slot))
		if hub.stations.aim_point.pointed != slot or row_slot != slot:
			return "pointing at %s's mount picked \"%s\" and selected %s" % [slot, hub.stations.aim_point.pointed,
				hub.text.selected()]
		pointed.append(slot)
	measurements["slots_pointed"] = pointed.size()
	return ""


## Scripts the aiming hand, from below the pilot's eye, at `slot`'s mount.
static func _aim_at_mount(hub: HubWiring, mounts: HubShipMounts, slot: String = SLOT) -> void:
	_aim_at(hub, mounts.place(slot, hub.room))


## Scripts the aiming hand, from below the pilot's eye, at `target` in the room.
static func _aim_at(hub: HubWiring, target: Vector3) -> void:
	var hand_at: Vector3 = hub.room.transform * (hub.room.pilot_eye * Vector3(0.2, -0.4, -0.3))
	AimHand.script_pose(hub.aiming.rig, hub.aiming.hand(), AcceptanceAimProbe.aim(hand_at, hub.room.transform * target), true)


static func _shown(mounts: HubShipMounts) -> int:
	var count: int = 0
	if mounts != null:
		for slot: String in mounts.marks:
			count += 1 if mounts.marks[slot].visible else 0
	return count


static func _remove_scratch() -> void:
	for path: String in [PROFILE_FILE, FITTING_FILE]:
		for each: String in [path, SafeFileWrite.temp_path(path)]:
			if FileAccess.file_exists(each):
				DirAccess.remove_absolute(each)
