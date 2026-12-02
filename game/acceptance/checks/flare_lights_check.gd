extends RefCounted

## The `flare_lights` check (#1603, CMB-5, LGT-1, ARC-2, DEV-6), lane-a's file
## under `acceptance/checks/`. In `suites/m2.json` it flies the step's replay
## again, tick by tick, from its own header: a scripted flare launch in the
## test tunnel.
##
##     {"id": "flare_lights", "replay": "res://acceptance/replays/flare_lights.replay",
##      "checks": ["final_hash", "flare_lights"], "expected_hash": 123}
##
## It passes when exactly one round was spent, the flare stuck and still burns
## at the end with light to give (`FlareLook.energy_at`), and it is in view:
## within `VIEW_HALF_ANGLE_DEG` of the ship's nose with no wall between. When
## the runner flew the step in the main scene in a tree, the scene's
## `FlareView` must also show it with its light on.

const CHECK: String = "flare_lights"
## Half the opening of the cone counted as in view, degrees: inside the
## headset's field of view on every comfort preset.
const VIEW_HALF_ANGLE_DEG: float = 40.0


static func judges() -> Dictionary[String, Callable]:
	return {CHECK: _judge}


static func _judge(step: AcceptanceStep, runner: AcceptanceRunner, measurements: Dictionary) -> Array:
	var result: Array = judge(Replay.load_file(step.replay_path), measurements)
	# Out of a tree (the unit tests' runner) the scene never ran `_ready`, so it
	# has no views to read; a real run always has.
	measurements["scene_checked"] = runner != null and runner.flown() and runner.main != null \
		and runner.main.is_inside_tree()
	if result[0] != AcceptanceReport.RESULT_PASS or not measurements["scene_checked"]:
		return result
	var wiring: MeltdownWiring = runner.main.get("meltdown") as MeltdownWiring
	var view: FlareView = wiring.flares.view if wiring != null else null
	if view == null or view.shown_count() < 1:
		return [AcceptanceReport.RESULT_FAIL, "the scene shows no flare; %s" % result[1]]
	measurements["scene_flare_energy"] = view.light(0).light_energy
	if view.light(0).light_energy <= 0.0:
		return [AcceptanceReport.RESULT_FAIL, "the scene's flare light is dark; %s" % result[1]]
	return result


## The verdict on `replay`, adding its measurements.
static func judge(replay: Replay, measurements: Dictionary) -> Array:
	var flown: Dictionary = fly(replay)
	if flown.has("error"):
		return [AcceptanceReport.RESULT_FAIL, flown["error"]]
	for key: String in ["launches", "flares", "flare_distance_m", "flare_angle_deg", "flare_seconds_left",
			"flare_energy", "clear_line"]:
		measurements[key] = flown[key]
	if flown["launches"] != 1:
		return [AcceptanceReport.RESULT_FAIL, "%d rounds spent, want one launch" % flown["launches"]]
	if flown["flares"] < 1:
		return [AcceptanceReport.RESULT_FAIL, "no flare burns at the end"]
	var where: String = "%.1f m ahead, %.1f° off the nose, %.1f s of burn left" % [flown["flare_distance_m"],
		flown["flare_angle_deg"], flown["flare_seconds_left"]]
	if flown["flare_energy"] <= 0.0:
		return [AcceptanceReport.RESULT_FAIL, "the flare gives no light: %s" % where]
	if flown["flare_angle_deg"] > VIEW_HALF_ANGLE_DEG or not flown["clear_line"]:
		return [AcceptanceReport.RESULT_FAIL, "the flare is out of view: %s, clear line %s" % [where,
			flown["clear_line"]]]
	return [AcceptanceReport.RESULT_PASS, "one flare lit and in view: %s" % where]


## Flies `replay` and reads the first ship's flare launches and the newest
## burning flare at the end. "error" is set when the replay cannot be flown.
static func fly(replay: Replay) -> Dictionary:
	if replay.error != "":
		return {"error": "the step's replay: %s" % replay.error}
	var frames: Array[Array] = replay.frames
	replay.frames = []
	var sim: Sim = replay.run()
	replay.frames = frames
	if sim == null:
		return {"error": "the step's replay: %s" % replay.run_error}
	var result: Dictionary = {"launches": 0, "flares": 0, "flare_distance_m": 0.0, "flare_angle_deg": 180.0,
		"flare_seconds_left": 0.0, "flare_energy": 0.0, "clear_line": false}
	for frame: Array in frames:
		var inputs: Array[ShipInput] = []
		inputs.assign(frame)
		var before: Array[int] = sim.ships[0].secondary.ammo.duplicate()
		if not sim.step(inputs):
			return {"error": "the step's replay has a tick without one input per ship"}
		for slot: int in before.size():
			var weapon: WeaponDef = sim.ships[0].secondary_slots[slot]
			if weapon != null and weapon.is_flare():
				result["launches"] += before[slot] - sim.ships[0].secondary.ammo[slot]
	result["flares"] = sim.flares.size()
	if sim.flares.is_empty():
		return result
	var ship: ShipState = sim.ships[0]
	var flare: Flare = sim.flares[sim.flares.size() - 1]
	var offset: Vector3 = flare.position - ship.position
	var seconds: float = float(flare.ticks_left) / float(ShipState.TICK_RATE)
	result["flare_distance_m"] = offset.length()
	result["flare_angle_deg"] = rad_to_deg((-ship.orientation.z).angle_to(offset))
	result["flare_seconds_left"] = seconds
	var look: Dictionary = FlareLook.parse(FileAccess.get_file_as_string(FlareLook.DEFAULT_FILE))
	result["flare_energy"] = FlareLook.energy_at(look if not look.has("error") else FlareLook.FALLBACK, seconds)
	# Stop just short of the wall the flare is stuck on, which it would otherwise touch.
	result["clear_line"] = LineOfSight.clear(sim.walls, ship.position, flare.position - offset.normalized() * 0.05)
	return result
