extends RefCounted

## The m6 `hazards_look` step (#2605, RUN-4, GFX-2, DEV-6, decision record 0005):
## `hazards_look.replay` (`hazards_look_flight.gd`) ends with a cave-in, a blast
## door, a fire and a cave-in slab down (#2714), and the check finds each in its built shape (#2564)
## and a place in the mine to see it from.
##
## Re-recording this step only, from the repository root (see `record_switch.gd`),
## after the m3 fire step whose seed and inputs it flies:
##
##     MELTDOWN_RECORD_M6=hazards_look godot --headless --path game -s res://tests/run_tests.gd
##
## It writes the replay, and the seed and both hashes into `m6/hazards.json`.

const STEP_ID: String = "hazards_look"
const SUITE_PATH: String = "res://acceptance/suites/m6/hazards.json"
const REPLAY_PATH: String = "res://acceptance/replays/hazards_look.replay"
const RECORD_SWITCH: String = "MELTDOWN_RECORD_M6"
const RecordSwitch := preload("res://tests/record_switch.gd")
const SeedPick := preload("res://tests/m3_seed_pick.gd")
const Flight := preload("res://tests/hazards_look_flight.gd")
const CheckFile := preload("res://acceptance/checks/hazards_look_check.gd")
const REPLAY_HEADER: String = """# The m3 fire step's flight up to the reactor's death, then a hover until a cave-in, a blast
# door, a fire and a cave-in slab are down (#2605, #2714). Inputs only: the level is the seed's, from m6/hazards.json.
# Re-record from the repository root; the seed and hashes are written into that file:
#     MELTDOWN_RECORD_M6=hazards_look godot --headless --path game -s res://tests/run_tests.gd
"""

## The step's flight, flown once for the tests that read its end.
static var _flown: LocalSession = null


static func _step() -> AcceptanceStep:
	for suite: AcceptanceSuite in AcceptanceSuite.load_named("m6"):
		for found: AcceptanceStep in suite.steps:
			if found.id == STEP_ID:
				return found
	return null


static func _session() -> LocalSession:
	if _flown == null:
		_flown = Flight.fly(_step().level_seed, Replay.load_file(REPLAY_PATH), false)
	return _flown


## The debris as the scene draws it at the end of the flight; free it.
static func _drawn() -> DebrisView:
	var world: Node3D = Node3D.new()
	var wiring: MeltdownWiring = MeltdownWiring.new()
	wiring.attach(world, _session())
	var view: DebrisView = wiring.debris_view
	world.remove_child(view)
	world.free()
	return view


## Off unless RECORD_SWITCH is `1` or lists STEP_ID; see the top of this file.
func test_record_when_asked() -> String:
	if not RecordSwitch.asks_for(RECORD_SWITCH, STEP_ID):
		return ""
	var made: Dictionary = Flight.record()
	if made.has("error"):
		return "%s; nothing recorded" % made["error"]
	var replay: Replay = made["replay"]
	var suite: String = SeedPick.rewrite_step(FileAccess.get_file_as_string(SUITE_PATH), STEP_ID, made["seed"],
		replay.expected_hash, made["level_hash"])
	if suite == "":
		return "%s has no step %s with a seed and both hashes; nothing recorded" % [SUITE_PATH, STEP_ID]
	for written: Array in [[REPLAY_PATH, REPLAY_HEADER + replay.to_text()], [SUITE_PATH, suite]]:
		var file: FileAccess = FileAccess.open(ProjectSettings.globalize_path(written[0]), FileAccess.WRITE)
		if file == null:
			return "could not write %s: %s" % [written[0], error_string(FileAccess.get_open_error())]
		file.store_string(written[1])
		file.close()
	print("Meltdown: recorded %s: seed %d, %d ticks, hash %d, level hash %d" % [REPLAY_PATH, made["seed"],
		replay.frames.size(), replay.expected_hash, made["level_hash"]])
	return ""


func test_the_step_is_in_the_hazards_part() -> String:
	var found: AcceptanceStep = _step()
	if found == null:
		return "the m6 suite has no %s step" % STEP_ID
	var want: Array[String] = ["final_hash", "level_hash", "no_script_errors", "hazards_look"]
	if found.checks != want or found.replay_path != REPLAY_PATH or found.level_seed == AcceptanceStep.NO_SEED:
		return "the step checks %s flying %s on seed %d" % [found.checks, found.replay_path, found.level_seed]
	if not AcceptanceEyeMirror.wanted(found):
		return "the step gets no eye mirror, so it would save no picture on the headset"
	return ""


func test_the_flight_ends_on_its_hashes_still_in_the_mine() -> String:
	var found: AcceptanceStep = _step()
	var session: LocalSession = _session()
	if session.sim.state_hash() != found.expected_hash or Replay.load_file(REPLAY_PATH).expected_hash != found.expected_hash:
		return "flew to %d; the suite expects %d (re-record: see the top of this file)" % [session.sim.state_hash(),
			found.expected_hash]
	if AcceptanceStepLevel.level_hash(session.replay) != found.expected_level_hash:
		return "level hash %d, the suite expects %d" % [AcceptanceStepLevel.level_hash(session.replay), found.expected_level_hash]
	# An escape or a wreck fades the view out, and the pictures with it.
	if session.sim.outcome() != ExitRule.Outcome.RUNNING or session.sim.ships[0].hull <= 0.0:
		return "outcome %s, hull %.1f at the end" % [AcceptanceStateChecks.outcome_name(session.sim.outcome()),
			session.sim.ships[0].hull]
	return ""


func test_the_check_passes_on_the_flight_and_can_see_each_hazard() -> String:
	var view: DebrisView = _drawn()
	var measured: Dictionary = {}
	var verdict: Array = CheckFile.judge_view(view, measured)
	var posed: Dictionary[String, int] = CheckFile.first_of_each(view)
	var problem: String = "" if verdict[0] == AcceptanceReport.RESULT_PASS else "the check gave %s" % [verdict]
	for kind: String in posed:
		var pose: Variant = CheckFile.pose_for(view, posed[kind], _session().sim.walls)
		if pose == null:
			problem = "no place shows the %s" % kind
		elif (-(pose as Transform3D).basis.z).dot((view.entry(posed[kind]).position - pose.origin).normalized()) < 0.999:
			problem = "the eye does not look at the %s" % kind
	view.free()
	return problem


func test_the_check_fails_a_plain_shape_and_a_missing_kind() -> String:
	var view: DebrisView = _drawn()
	var posed: Dictionary[String, int] = CheckFile.first_of_each(view)
	var problem: String = ""
	for kind: String in AcceptanceHazardPose.KINDS:
		var entry: MeshInstance3D = view.entry(posed[kind])
		var built: Mesh = entry.mesh
		entry.mesh = SphereMesh.new()  # As every hazard was drawn before #2564.
		var verdict: Array = CheckFile.judge_view(view, {})
		if verdict[0] != AcceptanceReport.RESULT_FAIL or not kind in str(verdict[1]):
			problem = "a %s drawn as a ball gave %s" % [kind, verdict]
		entry.mesh = built
	view.show_debris([Vector3.ZERO] as Array[Vector3], [2.0] as Array[float], [true] as Array[bool],
		[false] as Array[bool], [0.0] as Array[float])
	var alone: Array = CheckFile.judge_view(view, {})
	if alone[0] != AcceptanceReport.RESULT_FAIL or not "no blast_door" in str(alone[1]):
		problem = "rocks alone gave %s" % [alone]
	view.free()
	return problem


static func _box(low: Vector3, high: Vector3) -> BoxUnion:
	return BoxUnion.new([BoxBounds.new(low, high)] as Array[BoxBounds])


func test_the_eye_stays_in_the_mine_and_off_other_debris() -> String:
	var tunnel: BoxUnion = _box(Vector3(-4, -4, -30), Vector3(4, 4, 30))
	var none: Array[Vector4] = []
	var pose: Variant = AcceptanceHazardPose.eye_pose(tunnel, Vector3.ZERO, 2.0, -1, none)
	if pose == null or not is_equal_approx((pose as Transform3D).origin.z, 5.0) or (pose as Transform3D).origin.y <= 0.0:
		return "in an open tunnel the pose is %s" % [pose]
	var rock: Array[Vector4] = [Vector4(0, 0, 4, 1)]
	pose = AcceptanceHazardPose.eye_pose(tunnel, Vector3.ZERO, 2.0, -1, rock)
	if pose == null or not is_equal_approx((pose as Transform3D).origin.z, -5.0):
		return "with rock on one side the pose is %s" % [pose]
	# A door shut across the tunnel's width shows its face only along x, where there is no room.
	if AcceptanceHazardPose.eye_pose(tunnel, Vector3.ZERO, 4.0, 0, none) != null:
		return "a door against the walls got a pose from its edge or inside the rock"
	return ""
