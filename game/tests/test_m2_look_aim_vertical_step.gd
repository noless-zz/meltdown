extends RefCounted

## The m2 step `look_aim_vertical` (#1768, part 3 of #1717; CMB-6, CMB-8,
## CMF-6, FLT-1, ARC-2, decision record 0005): in a vertical tunnel the ship
## pitches its nose up to preset 1's 60 degree limit, then aims straight up the
## shaft by head aim and fires at a robot hanging above it. With the cone's
## height the guns reach it and every hit travels straight up; with the nose
## alone the shots would pass 30 degrees off it. The step checks that the
## robot is cleared and pins the final hash.
##
## Re-recording after an intended change (from the repository root; then paste
## the printed hash into `expected_hash` of the step in `acceptance/suites/m2.json`):
##
##     MELTDOWN_RECORD_M2=look_aim_vertical godot --headless --path game -s res://tests/run_tests.gd

const SUITE_PATH: String = "res://acceptance/suites/m2.json"
const STEP_ID: String = "look_aim_vertical"
const REPLAY_PATH: String = "res://acceptance/replays/look_aim_vertical.replay"
const LOOK_AIM_PATH: String = "res://data/aim/look_aim.json"
const DRONE_PATH: String = "res://data/robots/drone.json"
const RECORD_SWITCH: String = "MELTDOWN_RECORD_M2"
const RecordSwitch := preload("res://tests/record_switch.gd")
const Main := preload("res://main.gd")
## A shaft 12 m square, like the one at the start of generated seed 57, from
## 6 m below the ship to 60 m above it.
const SHAFT_MIN: Vector3 = Vector3(-6.0, -6.0, -6.0)
const SHAFT_MAX: Vector3 = Vector3(6.0, 60.0, 6.0)
## The target hangs straight above the ship, unarmed so the step is about aim.
const TARGET_MM: Vector3i = Vector3i(0, 30000, 0)
## Pitching at a third of pi radians a second for one second: the nose ends at
## preset 1's 60 degree pitch limit.
const PITCH_TICKS: int = 60
const PITCH_RATE: float = PI / 3.0
const FIRE_TICKS: int = 180
const SETTLE_TICKS: int = 30
const PITCH_LIMIT: float = 60.0
const REPLAY_HEADER: String = """# In a vertical shaft, pitching the nose up to preset 1's 60 degree limit, then aiming
# straight up by head aim and firing at a robot above (#1768, part 3 of #1717).
# Re-record from the repository root, then copy the printed hash into m2.json:
#     MELTDOWN_RECORD_M2=look_aim_vertical godot --headless --path game -s res://tests/run_tests.gd
"""


## Pitches up, then holds the nose and aims at world up, firing. It follows the
## ship's turn itself, as the head's aim would, so the aim it hands over is
## straight up from wherever the nose ended.
class VerticalSource extends ShipInputSource:
	var orientation: Basis = Basis.IDENTITY
	var aim_up: bool = true

	func _init(p_aim_up: bool = true) -> void:
		aim_up = p_aim_up

	func next_input(tick: int) -> ShipInput:
		if tick < PITCH_TICKS:
			var input: ShipInput = ShipInput.from_floats(Vector3.ZERO, Vector3(PITCH_RATE, 0.0, 0.0))
			var turn: float = input.turn().x * ShipState.TICK_DT
			orientation = orientation.rotated(orientation.x.normalized(), turn)
			return input
		var aiming: ShipInput = ShipInput.new()
		if aim_up:
			aiming.aim_q = ShipInput.aim_q_from(orientation.inverse() * Vector3.UP)
		aiming.fire_primary = tick < PITCH_TICKS + FIRE_TICKS
		return aiming


static func look_aim() -> LookAim:
	return LookAim.parse_json(FileAccess.get_file_as_string(LOOK_AIM_PATH))


static func target() -> RobotSpawn:
	var drone: RobotDef = RobotDef.parse_json(FileAccess.get_file_as_string(DRONE_PATH))
	return RobotSpawn.new(drone, TARGET_MM, Vector3i(0, -1000, 0))


## The flight in the shaft with the shipped ship and look-aim values; with
## `aim_up` false the guns stay on the nose, for comparison.
static func record(aim_up: bool = true) -> LocalSession:
	var robots: Array[RobotSpawn] = [target()]
	var session: LocalSession = LocalSession.new(0, VerticalSource.new(aim_up),
		BoxBounds.new(SHAFT_MIN, SHAFT_MAX), LocalSession.load_tuning(Main.SHIP_TUNING_PATH), robots)
	var aim: LookAim = look_aim()
	if session.sim.set_look_aim(aim) == "":
		session.replay.look_aim = aim
	while session.sim.tick < PITCH_TICKS + FIRE_TICKS + SETTLE_TICKS:
		session.advance(ShipState.TICK_DT)
	return session


static func step() -> AcceptanceStep:
	for found: AcceptanceStep in AcceptanceSuite.load_file(SUITE_PATH).steps:
		if found.id == STEP_ID:
			return found
	return null


## Off unless RECORD_SWITCH is `1` or lists STEP_ID; see the top of this file.
func test_record_when_asked() -> String:
	if not RecordSwitch.asks_for(RECORD_SWITCH, STEP_ID):
		return ""
	var session: LocalSession = record()
	session.replay.expected_hash = session.sim.state_hash()
	var file: FileAccess = FileAccess.open(ProjectSettings.globalize_path(REPLAY_PATH), FileAccess.WRITE)
	if file == null:
		return "could not write %s: %s" % [REPLAY_PATH, error_string(FileAccess.get_open_error())]
	file.store_string(REPLAY_HEADER + session.replay.to_text())
	file.close()
	print("Meltdown: recorded %s: %d ticks, hash %d; put the hash in %s" % [REPLAY_PATH,
		session.sim.tick, session.replay.expected_hash, SUITE_PATH])
	return ""


func test_m2_suite_has_the_step() -> String:
	var found: AcceptanceStep = step()
	if found == null:
		return "m2 has no step %s" % STEP_ID
	var wanted: Array[String] = [AcceptanceStep.CHECK_FINAL_HASH, AcceptanceStep.CHECK_ROBOTS_CLEARED,
		AcceptanceStep.CHECK_SHIP_ALIVE]
	if found.checks != wanted or found.replay_path != REPLAY_PATH or found.level != "":
		return "%s checks %s flying %s on level '%s'" % [STEP_ID, found.checks, found.replay_path,
			found.level]
	return ""


## Run twice from the file, the replay ends on the suite's hash with the
## target destroyed and the ship alive, carrying the shipped look-aim values.
func test_replay_replays_to_its_hash_with_the_target_cleared() -> String:
	var found: AcceptanceStep = step()
	if found == null:
		return "m2 has no step %s" % STEP_ID
	for attempt: int in 2:
		var replay: Replay = Replay.load_file(REPLAY_PATH)
		if replay.error != "":
			return replay.error
		if replay.look_aim == null or replay.look_aim.values_hash() != look_aim().values_hash():
			return "the replay does not carry the shipped look-aim values"
		var sim: Sim = replay.run()
		if sim == null:
			return replay.run_error
		if sim.state_hash() != found.expected_hash or sim.state_hash() != replay.expected_hash:
			return "run %d flew to %d; suite expects %d, replay %d (re-record: see the top of this file)" \
				% [attempt + 1, sim.state_hash(), found.expected_hash, replay.expected_hash]
		if not sim.robots.is_empty():
			return "the robot above is still there with hull %.1f" % sim.robots[0].hull
		if sim.ships[0].is_destroyed():
			return "the ship was destroyed"
	return ""


## The live flight: the nose stops at the pitch limit, the guns point straight
## up, and every hit on the robot travelled straight up the shaft.
func test_the_nose_is_at_sixty_and_the_hits_go_straight_up() -> String:
	var session: LocalSession = LocalSession.new(0, VerticalSource.new(),
		BoxBounds.new(SHAFT_MIN, SHAFT_MAX), LocalSession.load_tuning(Main.SHIP_TUNING_PATH),
		[target()] as Array[RobotSpawn])
	session.sim.set_look_aim(look_aim())
	var hits: int = 0
	while session.sim.tick < PITCH_TICKS + FIRE_TICKS + SETTLE_TICKS:
		session.advance(ShipState.TICK_DT)
		for event: SimEvent in session.sim.last_events:
			if event.kind != SimEvent.Kind.ROBOT_HIT:
				continue
			hits += 1
			var off: float = rad_to_deg(event.vector.angle_to(Vector3.UP))
			if off > 1.0:
				return "a hit travelled %.2f degrees off straight up" % off
	var ship: ShipState = session.sim.ships[0]
	var nose: Vector3 = ship.orientation * LookAim.NOSE
	var pitch: float = rad_to_deg(asin(clampf(nose.y, -1.0, 1.0)))
	if absf(pitch - PITCH_LIMIT) > 0.5:
		return "the nose ended at %.2f degrees, expected %.0f" % [pitch, PITCH_LIMIT]
	if hits == 0:
		return "no shot hit the robot above"
	return ""


## Without the aim, the same pitch leaves the robot untouched: the step
## passes because of the cone's height, not because the nose already pointed
## at the target.
func test_on_the_nose_the_robot_is_not_hit() -> String:
	var session: LocalSession = record(false)
	if session.sim.robots.is_empty():
		return "the nose alone destroyed the robot above"
	for robot: RobotState in session.sim.robots:
		if robot.hull < robot.def.hull:
			return "the nose alone hit the robot above (hull %.1f)" % robot.hull
	return ""
