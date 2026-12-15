extends RefCounted

## The `canopy_weapons` check (#2450, CMB-1, CMF-8, CMF-3, ARC-3, DEV-6,
## decision record 0005), lane-c's file under `acceptance/checks/`. It joins
## two steps of `suites/m6/look.json`: `console_readouts`, whose replay slots
## a weapon over a full slot (a weapon switch), and `console_rounds`, whose
## replay fires every secondary empty.
##
## The scene's own frames (`CombatWiring.update`) must have fed the weapon
## panels on the canopy frame, which hang from the cockpit frame and from no
## camera, and those panels must show each trigger's lead weapon as the core
## holds it (the first slot that can fire, else the first filled) with the
## core's rounds; they are photographed as `<step id>_weapons.png` under `m6/`.
## Then a frame of each of the four presets is built apart from the scene and
## fed the same values: its panels must read the same and keep outside the
## clear middle of the view. The scene's preset is never changed, so the
## step's other checks see the frame the flight drew; the simulation never
## notices (`final_hash`). In `console_readouts` this check is listed before
## that step's own, which changes the preset and so builds the frame anew.

const CHECK: String = "canopy_weapons"
const BARS_CHECK: String = "res://acceptance/checks/canopy_bars_check.gd"


static func judges() -> Dictionary[String, Callable]:
	return {CHECK: _judge}


static func _judge(step: AcceptanceStep, runner: AcceptanceRunner, measurements: Dictionary) -> Array:
	if not runner.flown():
		return [AcceptanceReport.RESULT_FAIL, "no replay was flown"]
	var comfort: ComfortWiring = runner.main.get("comfort") as ComfortWiring
	var session: LocalSession = runner.main.get("session") as LocalSession
	if comfort == null or comfort.cockpit_frame == null or session == null:
		return [AcceptanceReport.RESULT_FAIL, "the scene has no cockpit frame or no session"]
	var bars: GDScript = load(BARS_CHECK)
	return judge(comfort.cockpit_frame, session.current_ship(), measurements,
		func(file: String) -> String: return str(bars.call("_shot", runner, "%s_%s.png" % [step.id, file])))


## The verdict for the panels of the scene's `frame` after a flight that left
## `ship` as it is; `shoot` photographs the scene under a file name.
static func judge(frame: CockpitFrame, ship: ShipState, measurements: Dictionary, shoot: Callable) -> Array:
	var flown: CanopyWeapons = CanopyWeapons.of_frame(frame)
	if flown == null:
		return [AcceptanceReport.RESULT_FAIL, "the cockpit in force has no canopy weapon panels"]
	measurements["weapon_frames_shown_in_flight"] = flown.updates
	if flown.updates == 0:
		return [AcceptanceReport.RESULT_FAIL, "the scene's frames never fed the canopy weapon panels"]
	if (load(BARS_CHECK) as GDScript).call("under_camera", flown):
		return [AcceptanceReport.RESULT_FAIL, "the canopy weapon panels hang from a camera"]
	var problem: String = preset_problem(frame, ship, measurements, 0)
	measurements["weapon_screenshot"] = str(shoot.call("weapons"))
	if problem != "":
		return [AcceptanceReport.RESULT_FAIL, "in flight: %s" % problem]
	var values: ConsoleReadoutValues = ConsoleReadoutValues.take(ship, null, null)
	for number: int in range(1, ComfortPresetFiles.PATHS.size() + 1):
		var apart: CockpitFrame = CockpitFrame.new(CockpitSpec.for_preset(ComfortPresetFiles.load_number(number)))
		CanopyWeapons.feed(apart, values)
		problem = preset_problem(apart, ship, measurements, number)
		apart.free()
		if problem != "":
			return [AcceptanceReport.RESULT_FAIL, "preset %d: %s" % [number, problem]]
	return [AcceptanceReport.RESULT_PASS, "the canopy shows each trigger's lead weapon and rounds outside the clear middle on all four presets"]


## What is wrong with the panels of `frame` for `ship`, or ""; `number` names
## the preset in `measurements`, 0 for the scene's own frame.
static func preset_problem(frame: CockpitFrame, ship: ShipState, measurements: Dictionary, number: int) -> String:
	var canopy: CanopyWeapons = CanopyWeapons.of_frame(frame)
	if canopy == null:
		return "the cockpit has no canopy weapon panels"
	for trigger: String in CockpitCanopyWeapon.TRIGGERS:
		var panel: CockpitCanopyWeapon = canopy.panel_for(trigger)
		if panel == null:
			return "no canopy panel shows the %s weapon" % trigger
		var want: Array = expected(ship, trigger)
		var face: CanopyWeaponFace = canopy.faces.get(panel.id)
		var nearest: float = panel.nearest_angle_deg()
		measurements["preset%d_%s" % [number, trigger]] = [face.weapon if face != null else "",
			face.rounds if face != null else -2, snappedf(nearest, 0.1)]
		if face == null or face.weapon != want[0] or face.rounds != want[1]:
			return "%s shows %s with %s rounds; the core holds %s with %s" % [trigger,
				face.weapon if face != null else "nothing", face.rounds if face != null else -2, want[0], want[1]]
		if nearest < CockpitViewBlock.CLEAR_AHEAD_DEG:
			return "%s comes %.1f degrees from straight ahead" % [trigger, nearest]
	return ""


## [weapon id, rounds] the core's `ship` leads `trigger` with, read from the
## slots themselves rather than through `CanopyWeaponFace`: ["", -1] for none.
static func expected(ship: ShipState, trigger: String) -> Array:
	var secondary: bool = trigger == CockpitCanopyWeapon.SECONDARY
	var slots: Array[WeaponDef] = ship.secondary_slots if secondary else ship.primary_slots
	var ids: Array[String] = ship.secondary.ids if secondary else ship.primary_ids
	var first: Array = ["", -1]
	for slot: int in slots.size():
		var weapon: WeaponDef = slots[slot]
		if weapon == null:
			continue
		var id: String = ids[slot] if slot < ids.size() and ids[slot] != "" else \
			(weapon.name if not weapon.name.is_empty() else "Weapon").to_snake_case()
		var rounds: int = ship.secondary.ammo[slot] if secondary and weapon.uses_ammo() else -1
		if first[0] == "":
			first = [id, rounds]
		if rounds != 0:
			return [id, rounds]
	return first
