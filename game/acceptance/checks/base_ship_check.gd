extends RefCounted

## The `base_ship` check (#1770, part 3 of #1757; GFX-2, CRW-2, ARC-4,
## decision record 0005), lane-a's file under `acceptance/checks/`. In
## `suites/m6/look.json`:
##
##     {"id": "base_ship", "run": 12345, "replay": "res://...craft_and_fit_idle.replay",
##      "checks": ["no_script_errors", "base_ship"]}
##
## After the replay the ship is lost and restart pressed, so the hub opens in
## the home base room (`hub_room_check.gd`), and the arrival fade is waited out.
## The cradle ship must wear the canopy of the cockpit the scene flies with.
## Then, for every cockpit file in `xr/cockpits/`, the ship is given that
## style's canopy (`HubRoomShip.follow`), the whole ship must lie inside the
## seat's default view (`HubRoomShip.VIEW_HALF_ANGLE_DEG`), and two frames are
## saved beside the replay screenshots: `<step id>_<style>_seat.png` from the
## seat and `<step id>_<style>_cradle.png` from a standing eye beside the
## cradle. The flown style is put back after. A screenshot that cannot be taken
## is noted and never fails the step. Whether the ship on the cradle reads as
## the one flown stays human-checked in the headset.

const CHECK: String = "base_ship"
const PROFILE_FILE: String = "user://meltdown_acceptance_base_ship_profile.json"
const FITTING_FILE: String = "user://meltdown_acceptance_base_ship_fitting.json"
const COCKPITS: String = "res://xr/cockpits"
## The standing eye beside the cradle: this far out from the ship's side, at
## this height above the floor.
const BESIDE_M: float = 2.4
const STANDING_EYE_M: float = 1.6
const ROOM_CHECK: GDScript = preload("res://acceptance/checks/hub_room_check.gd")
const LAYOUT_CHECK: GDScript = preload("res://acceptance/checks/base_layout_check.gd")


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
	var verdict: Array = ROOM_CHECK.judge_open_room(main, hub, measurements)
	if verdict[0] == AcceptanceReport.RESULT_PASS:
		var arrival: String = ROOM_CHECK.wait_for_arrival(main, hub)
		if arrival != "":
			verdict = [AcceptanceReport.RESULT_FAIL, arrival]
	if verdict[0] == AcceptanceReport.RESULT_PASS:
		var flown: String = ""
		if level_start.comfort != null and level_start.comfort.preset != null:
			flown = level_start.comfort.preset.cockpit_file
		verdict = judge_styles(runner, step.id, hub.room, flown, measurements)
	if hub.is_open():
		hub.close()
	_remove_scratch()
	return verdict


## Whether the cradle ship in `room` wears the canopy of `flown` (a cockpit
## file) and is wholly in view from the seat in every style, saving the frames
## of each; [result, message]. The ship is left in the flown style.
static func judge_styles(runner: AcceptanceRunner, step_id: String, room: HubRoom, flown: String,
		measurements: Dictionary) -> Array:
	var ship: ShipModel = room.ship()
	if ship == null:
		return [AcceptanceReport.RESULT_FAIL, "the room has no ship on its cradle"]
	var files: PackedStringArray = cockpit_files()
	measurements["flown_style"] = ship.canopy_style()
	if files.has(flown) and ship.canopy_style() != HubRoomShip.style_of(flown):
		return [AcceptanceReport.RESULT_FAIL, "the cradle ship wears the %s canopy, the pilot flies %s" %
			[ship.canopy_style(), HubRoomShip.style_of(flown)]]
	var widest: Dictionary = {}
	var problem: String = ""
	for file: String in files:
		var style: String = HubRoomShip.style_of(file)
		HubRoomShip.follow(ship, file, HubRoom.LAYER_BIT)
		widest[style] = snappedf(HubRoomShip.view_angle_deg(ship), 0.1)
		if problem == "" and ship.canopy_style() != style:
			problem = "the %s cockpit gives the %s canopy" % [style, ship.canopy_style()]
		if problem == "" and float(widest[style]) > HubRoomShip.VIEW_HALF_ANGLE_DEG:
			problem = "with the %s canopy part of the ship is %.1f degrees from ahead, past %.0f" % [style,
				widest[style], HubRoomShip.VIEW_HALF_ANGLE_DEG]
		var at: Vector3 = ship.position
		var side: Vector3 = ship.transform.basis.x.normalized() * BESIDE_M
		var standing: Vector3 = Vector3(at.x + side.x, -room.spec.eye_height + STANDING_EYE_M, at.z + side.z)
		measurements["screenshot_%s_seat" % style] = LAYOUT_CHECK._view(runner, room, "%s_%s_seat" % [step_id, style],
			Vector3.ZERO, at)
		measurements["screenshot_%s_cradle" % style] = LAYOUT_CHECK._view(runner, room, "%s_%s_cradle" % [step_id, style],
			standing, at)
	HubRoomShip.follow(ship, flown, HubRoom.LAYER_BIT)
	measurements["widest_deg"] = widest
	if problem != "":
		return [AcceptanceReport.RESULT_FAIL, problem]
	return [AcceptanceReport.RESULT_PASS, "the cradle ship wears the %s canopy; %d styles, each wholly in view %s" %
		[measurements["flown_style"], files.size(), widest]]


static func cockpit_files() -> PackedStringArray:
	var files: PackedStringArray = []
	for name: String in DirAccess.get_files_at(COCKPITS):
		if name.get_extension() == "json":
			files.append(COCKPITS.path_join(name))
	files.sort()
	return files


static func _remove_scratch() -> void:
	for path: String in [PROFILE_FILE, FITTING_FILE]:
		for each: String in [path, SafeFileWrite.temp_path(path)]:
			if FileAccess.file_exists(each):
				DirAccess.remove_absolute(each)
