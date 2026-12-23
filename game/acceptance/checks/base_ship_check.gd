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
## style's canopy (`HubRoomShip.follow`) and drawn (`AcceptanceDrawnBase`, #2834), the whole ship must lie inside the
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
const LAYOUT_CHECK: GDScript = preload("res://acceptance/checks/base_layout_check.gd")


static func judges() -> Dictionary[String, Callable]:
	return {CHECK: _judge}


static func frame_work() -> Dictionary[String, Callable]:
	return {CHECK: _start}


static func _start(step: AcceptanceStep, runner: AcceptanceRunner, frames: AcceptanceFrameHook) -> void:
	var base: AcceptanceDrawnBase = AcceptanceDrawnBase.begin_lost(CHECK, runner, frames, PROFILE_FILE, FITTING_FILE)
	var flown: String = _flown(runner.main)
	frames.on_end(func() -> void:
		if base.hub != null and base.hub.room != null:
			_wear(base, flown))
	var steps: Array[Callable] = [base.lose_run, base.arrive, _judge_flown.bind(base, flown)]
	for file: String in cockpit_files():
		steps.append(_wear.bind(base, file))
		steps.append(_shoot.bind(base, step.id, file))
	base.run(frames, steps)


static func _judge(_step: AcceptanceStep, runner: AcceptanceRunner, measurements: Dictionary) -> Array:
	return AcceptanceDrawnBase.judge(CHECK, runner, measurements)


## The preset the scene flies with, or null.
static func _preset(main: Node) -> ComfortPreset:
	var level_start: LevelStart = main.get("level_start") as LevelStart
	return level_start.comfort.preset if level_start != null and level_start.comfort != null else null


static func _flown(main: Node) -> String:
	var preset: ComfortPreset = _preset(main)
	return preset.cockpit_file if preset != null else ""


static func _judge_flown(base: AcceptanceDrawnBase, flown: String) -> String:
	base.measured["widest_deg"] = {}
	return flown_problem(base.hub.room, flown, base.measured)


## Why the cradle ship in `room` is not the one flown with the cockpit file `flown`, or "".
static func flown_problem(room: HubRoom, flown: String, measurements: Dictionary) -> String:
	var ship: ShipModel = room.ship()
	if ship == null:
		return "the room has no ship on its cradle"
	measurements["flown_style"] = ship.canopy_style()
	if cockpit_files().has(flown) and ship.canopy_style() != HubRoomShip.style_of(flown):
		return "the cradle ship wears the %s canopy, the pilot flies %s" % [ship.canopy_style(), HubRoomShip.style_of(flown)]
	return ""


## Gives the cradle ship the canopy of `file`. The scene's preset names the file
## too: the rig hands its cockpit to the ship on every frame, so the frames drawn
## before the picture would put the flown canopy back.
static func _wear(base: AcceptanceDrawnBase, file: String) -> String:
	var preset: ComfortPreset = _preset(base.runner.main)
	if preset != null:
		preset.cockpit_file = file
	HubRoomShip.follow(base.hub.room.ship(), file, HubRoom.LAYER_BIT)
	return ""


## Pictures the ship in the canopy of `file` from the seat and from beside the
## cradle, and says what is wrong with it: another canopy, or not wholly in view.
static func _shoot(base: AcceptanceDrawnBase, step_id: String, file: String) -> String:
	var room: HubRoom = base.hub.room
	var ship: ShipModel = room.ship()
	var style: String = HubRoomShip.style_of(file)
	var widest: Dictionary = base.measured["widest_deg"]
	widest[style] = snappedf(HubRoomShip.view_angle_deg(ship), 0.1)
	var at: Vector3 = ship.position
	var side: Vector3 = ship.transform.basis.x.normalized() * BESIDE_M
	var standing: Vector3 = Vector3(at.x + side.x, -room.spec.eye_height + STANDING_EYE_M, at.z + side.z)
	base.measured["screenshot_%s_seat" % style] = LAYOUT_CHECK._view(base.runner, room, "%s_%s_seat" % [step_id, style],
		Vector3.ZERO, at)
	base.measured["screenshot_%s_cradle" % style] = LAYOUT_CHECK._view(base.runner, room,
		"%s_%s_cradle" % [step_id, style], standing, at)
	if ship.canopy_style() != style:
		return "the %s cockpit gives the %s canopy" % [style, ship.canopy_style()]
	if float(widest[style]) > HubRoomShip.VIEW_HALF_ANGLE_DEG:
		return "with the %s canopy part of the ship is %.1f degrees from ahead, past %.0f" % [style,
			widest[style], HubRoomShip.VIEW_HALF_ANGLE_DEG]
	base.summary = "the cradle ship wears the %s canopy; %d styles, each wholly in view %s" % [
		base.measured["flown_style"], widest.size(), widest]
	return ""


static func cockpit_files() -> PackedStringArray:
	var files: PackedStringArray = []
	for name: String in DirAccess.get_files_at(COCKPITS):
		if name.get_extension() == "json":
			files.append(COCKPITS.path_join(name))
	files.sort()
	return files
