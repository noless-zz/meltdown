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
## the first weapon the Workbench offers and take the Fitting Bay into use: the
## ship on the cradle must show a pin for every slot (#3039). A on Primary 1 must
## float a choice round that pin for each item that fits and hide the other pins.
## A on the weapon must save it to the fitting file and put the pins back with the
## weapon on the ship at Primary 1, its pin the selected one. The card beside the
## ship is photographed at both, settled forward after
## a few drawn frames (#2717); the screen, its title and the card's words must
## not be one flat colour in a picture (`AcceptanceStationShot`). Whether fitting
## reads as work on the ship stays a headset check.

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


## The first weapon built and the bay taken into use, every pin on the ship.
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
	measurements["slots_drawn"] = _pins(hub)
	if _pins(hub) != model.fit_slots().size():
		return "the ship shows %d pins, it has %d slots" % [_pins(hub), model.fit_slots().size()]
	hub.stations.advance(HubStations.SETTLE_SECONDS)
	return ""


## A on Primary 1: what fits it floats round its pin, the other pins gone.
static func _items(base: AcceptanceDrawnBase) -> String:
	var hub: HubWiring = base.hub
	if not AcceptanceCraftAndFitCheck.press_in_station(base.runner.main, hub, {"action": HubFitBay.ACTION_SLOT, "slot": SLOT}) \
			or hub.text.fit_slot != SLOT:
		return "A on %s did not choose it" % SLOT
	var choices: HubFitFloat = HubFitFloat.of(hub.room)
	var want: int = (hub.text.fit_options()["options"] as Array).size()
	base.measured["choices"] = choices.spots.size() if choices != null else 0
	if choices == null or not choices.visible or want == 0 or choices.spots.size() != want or _pins(hub) != 1:
		return "%d of %d choices float at %s, %d pins show" % [base.measured["choices"], want, SLOT, _pins(hub)]
	return ""


## How many pins the cradle ship shows.
static func _pins(hub: HubWiring) -> int:
	var mounts: HubShipMounts = HubShipMounts.of(hub.room)
	return mounts.marks.values().filter(func(mark: MeshInstance3D) -> bool: return mark.visible).size() if mounts != null else 0


## A on the weapon's row: mounted, saved and drawn on the ship.
static func _mount(base: AcceptanceDrawnBase) -> String:
	var hub: HubWiring = base.hub
	var mounts: HubShipMounts = HubShipMounts.of(hub.room)
	var weapon: String = base.measured["crafted"]
	if not AcceptanceCraftAndFitCheck.press_in_station(base.runner.main, hub, {"action": HubText.ACTION_FIT, "slot": SLOT, "id": weapon}):
		return "no item row mounts %s in %s" % [weapon, SLOT]
	if FittingStore.new(FITTING_FILE).load_fitting().primary[0] != weapon:
		return "mounting %s was not saved to the fitting" % weapon
	if HubFitFloat.of(hub.room).visible or mounts.selected != SLOT or mounts.piece_items.get(SLOT, "") != weapon \
			or not mounts.pieces[SLOT].visible:
		return "after the mount the pins are not back with %s on the ship at %s" % [weapon, SLOT]
	base.summary = "ship showed %d pins, %s floated %d choices, %s mounted and drawn" % [
		_pins(hub), SLOT, base.measured["choices"], weapon]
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
