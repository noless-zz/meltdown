extends RefCounted

## The `fitting_ship` check (#1366, CRF-4, CRW-2, DEV-6, decision record 0005),
## lane-c's file under `acceptance/checks/`. In `suites/m6/base.json`:
##
##     {"id": "fitting_ship", "run": 12345, "replay": "res://...craft_and_fit_idle.replay",
##      "profile": "res://acceptance/fittings/craft_and_fit_profile.json",
##      "checks": ["no_script_errors", "fitting_ship"]}
##
## After the replay the hub opens on the run (`HubWiring.open_for`) with the
## profile and fitting in scratch files, and its arrival fade is waited out
## (`hub_room_check.gd`, #1425). Scripted stick and A presses build
## the first weapon the Workbench offers and take the Fitting Bay into use: it
## must draw the ship with every slot on it. A on Primary 1 must swap the ship
## for the item list, with an icon beside each item row and no more than five
## rows. A on the weapon's mount row must save it to the fitting file and put
## the ship back with the weapon's icon in Primary 1, ringed as the selected
## slot. The ship and the item list are each photographed settled forward after
## a few drawn frames (#2717); the screen, its title and the card's words must
## not be one flat colour in a picture (`AcceptanceStationShot`). Whether the
## ship reads as a ship and fitting works without reading a list stays a
## headset check.

const CHECK: String = "fitting_ship"
const PROFILE_FILE: String = "user://meltdown_acceptance_fitting_ship_profile.json"
const FITTING_FILE: String = "user://meltdown_acceptance_fitting_ship_fitting.json"
const SLOT: String = "primary[0]"
const SHOT_FOLDER: String = "fitting_ship"


static func judges() -> Dictionary[String, Callable]:
	return {CHECK: _judge}


static func frame_work() -> Dictionary[String, Callable]:
	return {CHECK: _start}


static func _start(step: AcceptanceStep, runner: AcceptanceRunner, frames: AcceptanceFrameHook) -> void:
	var base: AcceptanceDrawnBase = AcceptanceDrawnBase.open(CHECK, runner, frames, PROFILE_FILE, FITTING_FILE)
	base.run(frames, [_ship.bind(base), _shoot.bind(base, step.id, "ship"),
		_items.bind(base), _shoot.bind(base, step.id, "items"), _mount.bind(base)] as Array[Callable])


static func _judge(_step: AcceptanceStep, runner: AcceptanceRunner, measurements: Dictionary) -> Array:
	return AcceptanceDrawnBase.judge(CHECK, runner, measurements)


## The first weapon built and the bay taken into use, its ship drawn.
static func _ship(base: AcceptanceDrawnBase) -> String:
	var main: Node = base.runner.main
	var hub: HubWiring = base.hub
	var measurements: Dictionary = base.measured
	if hub.stations == null:
		return "the hub opened on the flat panel, not the stations"
	var model: HubModel = hub.text.model
	var weapon: String = AcceptanceCraftAndFitCheck.first_weapon(model)
	measurements["crafted"] = weapon
	if weapon == "" or not AcceptanceCraftAndFitCheck.press_row(main, hub, {"action": HubText.ACTION_CRAFT, "id": weapon}):
		return AcceptanceCraftAndFitCheck.no_row(hub, weapon if weapon != "" else "a weapon from the profile's bank")
	if not AcceptanceCraftAndFitCheck.choose_station(main, hub, HubFitBay.STATION):
		return "the stick and A did not take the Fitting Bay into use"
	var view: HubFittingView = hub.stations.view(HubFitBay.STATION)
	if view == null or not view.visible or not view.ship.visible:
		return "the Fitting Bay draws no ship"
	measurements["slots_drawn"] = view.slot_nodes.size()
	if view.slot_nodes.size() != model.fit_slots().size():
		return "the ship draws %d slots, the ship has %d" % [
			view.slot_nodes.size(), model.fit_slots().size()]
	hub.stations.advance(HubStations.SETTLE_SECONDS)
	return ""


## A on Primary 1: the item list in place of the ship.
static func _items(base: AcceptanceDrawnBase) -> String:
	var hub: HubWiring = base.hub
	var view: HubFittingView = hub.stations.view(HubFitBay.STATION)
	if not AcceptanceCraftAndFitCheck.press_in_station(base.runner.main, hub, {"action": HubFitBay.ACTION_SLOT, "slot": SLOT}) \
			or hub.text.fit_slot != SLOT or view.ship.visible:
		return "A on %s did not open its list of items" % SLOT
	base.measured["item_icons"] = view.row_icons.size()
	if view.row_icons.is_empty() or hub.text.rows_shown() > 5:
		return "the item list draws %d icons in a window of %d rows" % [
			view.row_icons.size(), hub.text.rows_shown()]
	return ""


## A on the weapon's row: mounted, saved and drawn on the ship.
static func _mount(base: AcceptanceDrawnBase) -> String:
	var hub: HubWiring = base.hub
	var model: HubModel = hub.text.model
	var view: HubFittingView = hub.stations.view(HubFitBay.STATION)
	var weapon: String = base.measured["crafted"]
	if not AcceptanceCraftAndFitCheck.press_in_station(base.runner.main, hub, {"action": HubText.ACTION_FIT, "slot": SLOT, "id": weapon}):
		return "no item row mounts %s in %s" % [weapon, SLOT]
	if FittingStore.new(FITTING_FILE).load_fitting().primary[0] != weapon:
		return "mounting %s was not saved to the fitting" % weapon
	var drawn: HubIcon = view.slot_nodes[SLOT].get_child(0) as HubIcon if view.slot_nodes.has(SLOT) else null
	var icon: Dictionary = HubFitBay.upgrade_icon(model, weapon)
	var parts: int = (HubIcons.load_file().icon(icon["group"], icon["id"])["parts"] as Array).size()
	if not view.ship.visible or view.selected_slot != SLOT or drawn == null or drawn.part_count() != parts:
		return "after the mount the ship is not back with %s's icon ringed in %s" % [
			weapon, SLOT]
	base.summary = "ship drew %d slots, %s opened %d item icons, %s mounted and drawn" % [
		view.slot_nodes.size(), SLOT, base.measured["item_icons"], weapon]
	return ""


## Photographs the bay as `what`; the problem with the picture, or "".
static func _shoot(base: AcceptanceDrawnBase, step_id: String, what: String) -> String:
	return AcceptanceStationShot.shoot(base, SHOT_FOLDER, "%s_%s.png" % [step_id, what], HubFitBay.STATION, what)


## Draws the frame and saves it; returns the path, or why there is none. Kept
## for `crew_look` (#2718), `fit_on_ship` and the co-op checks, which do not wait
## for drawn frames yet.
static func _screenshot(runner: AcceptanceRunner, step_id: String, what: String) -> String:
	if DisplayServer.get_name() == "headless":
		return "skipped: headless display, nothing is drawn"
	RenderingServer.force_draw(true, 0.0)
	var got: Variant = runner.screenshots.grab.call() if runner.screenshots.grab.is_valid() else "nothing to take it with"
	if not got is Image:
		return "skipped: %s" % str(got)
	var folder: String = runner.screenshots.dir.path_join(SHOT_FOLDER)
	DirAccess.make_dir_recursive_absolute(folder)
	var path: String = folder.path_join("%s_%s.png" % [step_id, what])
	var error: Error = (got as Image).save_png(path)
	return path if error == OK else "skipped: cannot write %s: %s" % [path, error_string(error)]
