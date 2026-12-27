extends RefCounted

## A solo flight's replay carries the ship's utility modules (#3103, CRF-5,
## CMB-7, ARC-2, RUN-8): it ends on the session's own hash with aim assist
## bending shots, a ship without modules is written as before, an unknown module
## is refused by name, and a resumed run records them on the level that follows.

const SHIP_FILE: String = "res://data/ships/default_ship.json"
const DRONE: String = "res://data/robots/drone.json"
const PROFILE_PATH: String = "user://t3103_profile.json"
const FITTING_PATH: String = "user://t3103_fitting.json"
const SAVE_PATH: String = "user://t3103_run.json"
const REPLAY_PATH: String = "user://t3103.replay"
const RUN_SEED: int = 12345
const Check := preload("res://acceptance/checks/replay_modules_check.gd")

## Ticks of the last `_flown` with one of the ship's shots off the nose in the air.
var _bent_ticks: int = 0


## Holds the primary trigger without steering.
class FiringInput:
	extends ShipInputSource

	func next_input(_tick: int) -> ShipInput:
		return ShipInput.new(Vector3i.ZERO, Vector3i.ZERO, false, false, true)


static func _tuning(modules: Array, armed: bool = true) -> ShipTuning:
	var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(SHIP_FILE))
	data["loadout"]["utility"] = modules
	if not armed:
		data["loadout"]["primary"] = ["", ""]
		data["loadout"]["secondary"] = ["", ""]
	var tuning: ShipTuning = ShipTuning.parse_json(JSON.stringify(data))
	var texts: Dictionary = {}
	for id: String in tuning.loadout.weapon_ids():
		texts[id] = FileAccess.get_file_as_string(LocalSession.WEAPON_DIR.path_join(id + ".json"))
	tuning.loadout.resolve(texts)
	return tuning


## A session flown for two seconds, firing past an unarmed drone 3 degrees off the nose.
func _flown(modules: Array) -> LocalSession:
	var at: Vector3 = Vector3(0.0, 0.0, -30.0).rotated(Vector3.UP, -deg_to_rad(3.0))
	var drone: RobotSpawn = RobotSpawn.new()
	drone.id = "drone"
	drone.def = RobotDef.parse_json(FileAccess.get_file_as_string(DRONE))
	drone.position_mm = SessionSnapshots.to_mm(at)
	var robots: Array[RobotSpawn] = [drone]
	var session: LocalSession = LocalSession.new(7, FiringInput.new(), null, _tuning(modules), robots)
	_bent_ticks = 0
	for tick: int in 120:
		session.advance(ShipState.TICK_DT)
		if session.sim.projectiles.any(_is_bent):
			_bent_ticks += 1
	return session


static func _is_bent(shot: Projectile) -> bool:
	return not shot.is_robot_owned() and not is_zero_approx(shot.velocity.x)


func test_a_solo_flight_with_aim_assist_replays_to_its_own_hash() -> String:
	_flown(["wide_radar"])
	if _bent_ticks > 0:
		return "a shot was bent without aim assist"
	var session: LocalSession = _flown(["wide_radar", "aim_assist"])
	if _bent_ticks == 0:
		return "no shot was bent, so the flight proves nothing"
	var text: String = session.replay.to_text()
	if not text.begins_with("%s %d\n" % [Replay.FORMAT_NAME, ReplayUtilityLine.SHARED_VERSION]) \
			or not text.contains("\nutility 2 [\"wide_radar\",\"aim_assist\"]\n"):
		return "the replay does not carry the modules"
	var copy: Replay = Replay.from_text(text)
	if copy.error != "" or copy.to_text() != text:
		return "the replay did not read back the same: %s" % copy.error
	var sim: Sim = copy.run()
	if sim == null or sim.state_hash() != session.sim.state_hash():
		return "the replay ends on %s, the session on %d" % [
			sim.state_hash() if sim != null else copy.run_error, session.sim.state_hash()]
	# Flown again by a session, as the acceptance runner flies a file.
	var again: LocalSession = ReplayInputSource.new(copy).new_session()
	for tick: int in copy.frames.size():
		again.advance(ShipState.TICK_DT)
	return "" if again.sim.state_hash() == session.sim.state_hash() else "a session flying the replay ends elsewhere"


func test_modules_work_and_are_recorded_without_a_weapon() -> String:
	var session: LocalSession = LocalSession.new(7, FiringInput.new(), null, _tuning(["wide_radar"], false))
	if not session.sim.ships[0].utility_slots.has("wide_radar"):
		return "the unarmed ship flies with %s" % [session.sim.ships[0].utility_slots]
	session.advance(ShipState.TICK_DT)
	var sim: Sim = Replay.from_text(session.replay.to_text()).run()
	return "" if sim.state_hash() == session.sim.state_hash() else "the unarmed ship's replay ends elsewhere"


## The exact header a ship without modules had before #3103: its version and its
## lines, each by name.
func test_a_ship_without_modules_is_written_as_before() -> String:
	var text: String = _flown([]).replay.to_text()
	var names: PackedStringArray = PackedStringArray()
	for line: String in text.get_slice("\ninputs\n", 0).split("\n"):
		names.append(line.get_slice(" ", 0))
	if names != PackedStringArray([Replay.FORMAT_NAME, "seed", "ships", "tuning", "weapon", "robot"]):
		return "the header's lines are %s" % [names]
	if not text.begins_with("%s 17\n" % Replay.FORMAT_NAME):
		return "it was written as %s" % text.get_slice("\n", 0)
	return ""


func test_a_utility_line_needs_version_35_and_comes_once() -> String:
	var line: String = "utility 2 [\"wide_radar\"]\n"
	var cases: Dictionary[String, String] = {
		"%s 34\nseed 1\nships 1\n%sinputs\n" % [Replay.FORMAT_NAME, line]: "needs format version 35",
		"%s 35\nseed 1\nships 1\n%s%sinputs\n" % [Replay.FORMAT_NAME, line, line]: "appears twice",
		line: "the first line must be",
	}
	for text: String in cases:
		var error: String = Replay.from_text(text).error
		if not error.contains(cases[text]):
			return "'%s' gave \"%s\"" % [text.c_escape(), error]
	return ""


func test_a_replay_with_an_unknown_module_is_refused_by_name() -> String:
	var problem: String = ""
	for line: String in ["utility 2 [\"death_ray\"]", "ship 0 utility 2 [\"death_ray\"]", "utility 2 [\"wide_radar\"]"]:
		var file: FileAccess = FileAccess.open(REPLAY_PATH, FileAccess.WRITE)
		file.store_string("%s 35\nseed 1\nships 1\n%s\ninputs\n0 0 0 0 0 0 0 0 0 0 0 0\n" % [Replay.FORMAT_NAME, line])
		file.close()
		var step: AcceptanceStep = AcceptanceStep.new()
		step.replay_path = REPLAY_PATH
		var error: String = SpawnLoader.load_replay(REPLAY_PATH).error
		var reported: String = AcceptanceStepLevel.replay_problem(step, null)
		if line.contains("death_ray"):
			if not error.contains("\"death_ray\", which is not a known utility module") or not reported.contains("death_ray"):
				problem = "'%s' gave \"%s\", reported as \"%s\"" % [line, error, reported]
		elif error != "":
			problem = "a known module was refused: %s" % error
	DirAccess.remove_absolute(REPLAY_PATH)
	return problem


func test_a_resumed_run_records_the_modules_on_its_next_level() -> String:
	_clean()
	var profile: Profile = Profile.new()
	profile.crafted.assign(["aim_assist"])
	var fitting: Fitting = Fitting.new()
	fitting.utility.assign(["aim_assist"])
	if not ProfileStore.new(PROFILE_PATH).save(profile) or not FittingStore.new(FITTING_PATH).save(fitting):
		return "the scratch stores were not written"
	var run: RunWiring = _run()
	run.escape_for_choice({}, 0)
	RunLevelEnd.suspend(run)
	var start: LevelStart = LevelStart.new()
	start.run = _run()
	var saved: RunSave = start.run.saves.take()
	if saved == null or not start.run.resume(saved):
		_clean()
		return "the run did not resume: %s" % start.run.error
	var depth: int = start.run.state.current_depth()
	var world: Node3D = Node3D.new()
	var session: LocalSession = start.session_for(world, start.run.level_source(), FiringInput.new())
	world.free()
	_clean()
	for tick: int in 120:
		session.advance(ShipState.TICK_DT)
	var read: Replay = Replay.from_text(session.replay.to_text())
	if depth != 2 or read.loadout == null or read.loadout.utility_ids != (["aim_assist"] as Array[String]):
		return "level %d's replay carries %s" % [depth, read.loadout.utility_ids if read.loadout != null else read.error]
	var sim: Sim = read.run()
	return "" if sim != null and sim.state_hash() == session.sim.state_hash() else "level 2's replay ends elsewhere"


func test_the_suite_check_sees_a_recording_without_the_modules() -> String:
	var session: LocalSession = _flown(["aim_assist"])
	var measured: Dictionary = {}
	var kept: Array = Check.judge(session, measured)
	if kept[0] != AcceptanceReport.RESULT_PASS or measured["modules"] != "aim_assist":
		return "with the modules: %s, measured %s" % [kept, measured]
	session.replay.loadout = null
	var lost: Array = Check.judge(session, {})
	if lost[0] != AcceptanceReport.RESULT_FAIL:
		return "a recording without them passed: %s" % [lost]
	return "" if Check.judge(_flown([]), {})[0] == AcceptanceReport.RESULT_FAIL else "a ship with no module passed"


func _run() -> RunWiring:
	var run: RunWiring = RunWiring.new(RUN_SEED, ProfileStore.new(PROFILE_PATH))
	run.ship.fittings = FittingStore.new(FITTING_PATH)
	run.saves = RunSaveStore.new(SAVE_PATH)
	return run


func _clean() -> void:
	for path: String in [PROFILE_PATH, FITTING_PATH, SAVE_PATH]:
		for each: String in [path, SafeFileWrite.temp_path(path)]:
			if FileAccess.file_exists(each):
				DirAccess.remove_absolute(each)
