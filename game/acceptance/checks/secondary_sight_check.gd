extends RefCounted

## The `secondary_sight` check (#3157, CMB-1, CMB-6, CMF-6, ARC-3, DEV-6,
## decision record 0005), lane-c's file. The replay of its step in
## `suites/m6/look.json` hovers with both secondaries loaded and ends with the
## guns turned to the side by look-aim.
##
## The scene's own frames (`CombatWiring.update`) must have shown the sight on
## the nose while the ring stood to the side; that is photographed first. Then on
## each of the four presets, with the guns back on the nose, both must stand
## there, the sight where `SecondarySightLine` says the shot strikes; and when
## the guns turn again the ring must move and the sight must not. The guns are
## turned on the session's copy of the ship, which is put back: the simulation
## never notices (`final_hash`).
## Pictures under `m6/`: `<step id>_preset<n>.png` and `<step id>_look_aim_side.png`.

const CHECK: String = "secondary_sight"
const BARS_CHECK: String = "res://acceptance/checks/canopy_bars_check.gd"
## How far the guns are turned to the right, degrees, as the replay leaves them.
const SIDE_DEG: float = 15.0
const TOLERANCE_DEG: float = 0.1


static func judges() -> Dictionary[String, Callable]:
	return {CHECK: _judge}


static func _judge(step: AcceptanceStep, runner: AcceptanceRunner, measurements: Dictionary) -> Array:
	if not runner.flown():
		return [AcceptanceReport.RESULT_FAIL, "no replay was flown"]
	var main: Node = runner.main
	var comfort: ComfortWiring = main.get("comfort") as ComfortWiring
	var session: LocalSession = main.get("session") as LocalSession
	var combat: CombatWiring = main.get("combat") as CombatWiring
	if comfort == null or session == null or combat == null or combat.sights.secondary_sight == null:
		return [AcceptanceReport.RESULT_FAIL, "the scene has no session or no sight for the secondaries"]
	var bars: GDScript = load(BARS_CHECK)
	return judge_presets(combat.sights, session, measurements,
		func(number: int) -> void: main.call("set_comfort_preset", number), comfort.number,
		func(file: String) -> String:
			settle(main)
			return str(bars.call("_shot", runner, "%s_%s.png" % [step.id, file])))


## Hands every place under `top` to the renderer now. Godot does it at the end
## of a frame, and these pictures are drawn within one: without this the sights
## and the cockpit just built are drawn where they last were.
static func settle(top: Node) -> void:
	for child: Node in top.find_children("*", "Node3D", true, false):
		(child as Node3D).force_update_transform()


## The verdict for `sights` after a flight of `session`; the callables as in
## `canopy_bars_check.gd`.
static func judge_presets(sights: CombatSights, session: LocalSession, measurements: Dictionary,
		set_preset: Callable, before: int, shoot: Callable) -> Array:
	if not sights.secondary_sight.visible:
		return [AcceptanceReport.RESULT_FAIL, "the scene's frames never showed the secondaries' sight"]
	var ship: ShipState = session.current_ship()
	var gun: Vector3 = ship.gun_direction
	var pose: Transform3D = ComfortWiring.interpolated_pose(session.previous_ship(), ship, session.interpolation_fraction)
	var shots: Array[String] = [str(shoot.call("look_aim_side"))]
	var problem: String = place_problem(sights, session, pose, SIDE_DEG)
	if problem != "":
		problem = "in flight: %s" % problem
	for number: int in range(1, ComfortPresetFiles.PATHS.size() + 1):
		set_preset.call(number)
		ship.gun_direction = LookAim.NOSE
		sights.feed(session, pose)
		var found: String = place_problem(sights, session, pose, 0.0)
		measurements["preset%d_distance_m" % number] = snappedf(sights.secondary_sight.shown_distance, 0.01)
		shots.append(str(shoot.call("preset%d" % number)))
		var ahead: Transform3D = sights.secondary_sight.transform
		ship.gun_direction = Basis(Vector3.UP, deg_to_rad(-SIDE_DEG)) * LookAim.NOSE
		sights.feed(session, pose)
		if found == "":
			found = place_problem(sights, session, pose, SIDE_DEG)
		if found == "" and not sights.secondary_sight.transform.is_equal_approx(ahead):
			found = "the sight moved with the guns"
		if problem == "" and found != "":
			problem = "preset %d: %s" % [number, found]
	ship.gun_direction = gun
	set_preset.call(before)
	sights.feed(session, pose)
	measurements["screenshots"] = ", ".join(PackedStringArray(shots))
	if problem != "":
		return [AcceptanceReport.RESULT_FAIL, problem]
	return [AcceptanceReport.RESULT_PASS,
		"the secondaries' sight stands on the nose where a shot strikes on all four presets, and stays there while the ring turns"]


## What is wrong with the two sights for a ship drawn at `pose` whose guns are
## `gun_deg` off the nose, or "".
static func place_problem(sights: CombatSights, session: LocalSession, pose: Transform3D, gun_deg: float) -> String:
	var sight: SecondarySight = sights.secondary_sight
	if not sight.visible or not sights.aim_reticle.visible:
		return "sight shown %s, ring shown %s" % [sight.visible, sights.aim_reticle.visible]
	var nose: Vector3 = -pose.basis.orthonormalized().z
	var off: float = rad_to_deg(nose.angle_to(sight.position - pose.origin))
	if off > TOLERANCE_DEG:
		return "the sight is %.1f degrees off the nose" % off
	var ring: float = rad_to_deg(nose.angle_to(sights.aim_reticle.position - pose.origin))
	if absf(ring - gun_deg) > TOLERANCE_DEG:
		return "the ring is %.1f degrees off the nose, the guns %.1f" % [ring, gun_deg]
	var strike: float = SecondarySightLine.strike_distance(session.sim, session.current_robots(), pose.origin, nose,
		SecondarySightLine.reach_of(session.current_ship()))
	if strike < 0.0 or absf(sight.shown_distance - strike) > 0.01:
		return "the sight stands at %.2f m, a shot strikes at %.2f m" % [sight.shown_distance, strike]
	return ""
