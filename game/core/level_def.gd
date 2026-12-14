class_name LevelDef
extends LevelDefBoxes

## A hand-built level read from a data file: its walls as a union of boxes, where
## the player starts, and the robots it starts with (GEN-5, CMB-3, ARC-4). The
## caller reads the file and hands over its text, because core never opens files.
##
## The file is one JSON object:
##
##     {"boxes": [{"min": [-6, -4, -40], "max": [6, 4, 6]}, ...],
##      "start": {"position": [0, 0, 0], "facing": [0, 0, -1]},
##      "robots": [{"id": "drone", "position": [0, -20, -42], "facing": [0, 1, 0]}],
##      "reactor": {"position": [0, -39, -114], "radius": 2.5, "hull": 400, "meltdown_seconds": 90},
##      "exit_radius": 4,
##      "debris": [{"position": [-3, -15, -45], "radius": 1, "after_seconds": 10}],
##      "miners": [[2, -20, -60]],
##      "rooms": [{"module": "room_four_way", "boxes": [3]}]}
##
## Corners, positions and facings are metres, read in whole millimetres like
## robot spawns, so a level reads the same on every run (ARC-2). `robots` uses
## the entry format of `RobotSpawnList`, which parses it. `reactor` is optional
## (RUN-2) and read by `ReactorState`; a level without one runs as before. Its
## optional `meltdown_base_seconds`, `meltdown_seconds_per_metre`,
## `meltdown_min_seconds` and `meltdown_max_seconds` scale the countdown with the
## escape path (RUN-5, `EscapePath`).
## `exit_radius` is optional too: the radius in metres of the exit sphere around
## the start (RUN-3). When it is left out the level takes the `LevelDefaults`
## handed to `parse_json`, which the loader reads from the data file (ARC-4). It
## is handed to the reactor, which carries it into the simulation and the replay.
## `debris` is optional too: spheres that fall during the meltdown (RUN-4), read
## by `MeltdownDebris`. Whether they leave a way out is the level validator's job.
## `miners` is optional too (#938, SLV-3): the positions of trapped miners, metres
## read in whole millimetres; a level without the key has none. `miners_json`
## writes them back in the same form.
## `rooms` is optional too (#2366): which boxes stand for which room module, so a
## hand-built level is dressed like a generated one. Each entry is one module,
## read into `module_ids` and `room_boxes`; a box may be in one entry at most.
## It is view data only: `box_modules` stays empty for a level file, so the
## generator's checks (`ReactorFar`, `MinerPlan`) treat it as before.
##
## A level is rejected, with a message naming the problem, when a box's min is
## not below its max, a box cannot be reached from box 0, the start or a robot
## spawn is not held by the union with `CLEARANCE_M` to spare, the reactor's
## sphere is not held by the union, or a key is unknown or missing. Checking here, not when the level is flown, means a bad
## file never puts a ship in rock (see the #271 devlog). The walls, and when
## two boxes are joined, are read and checked by the base `LevelDefBoxes` (#2075).

const TOP_KEYS: Array[String] = ["boxes", "start", "robots"]
## Top-level keys a level may leave out.
const OPTIONAL_KEYS: Array[String] = ["reactor", "exit_radius", "debris", "miners", "rooms"]
const ROOM_KEYS: Array[String] = ["module", "boxes"]
const START_KEYS: Array[String] = ["position", "facing"]
## Radius the union must hold, whole, at the start and at every spawn.
const CLEARANCE_M: float = 1.0

## The level's robots, unresolved (`RobotSpawnList.resolve` gives them types).
var robots: RobotSpawnList = RobotSpawnList.new()
var start_position_mm: Vector3i = Vector3i.ZERO
var start_facing_mm: Vector3i = Vector3i(0, 0, -RobotSpawn.SCALE)
## The level's reactor before the first tick, or null for a level without one.
var reactor: ReactorState = null
## The level's falling debris before the first tick, or null without a `debris` key.
var debris: MeltdownDebris = null
## Trapped miners' positions in millimetres (#938); empty without a `miners` key.
var miners: Array[Vector3i] = []
## For a generated level, the module each box belongs to by placement index,
## or -1 for a doorway or loop bridge box; empty for a level read from a file,
## which has no modules. `ReactorFar` reads it to tell modules apart (#912).
var box_modules: Array[int] = []
## The id of each placed module: a generated level's placements, indexed as
## `box_modules` counts them, or a level file's `rooms` entries, indexed as
## `room_boxes` counts them; empty for a file without `rooms`. The view reads it
## to dress rooms by their module (`RoomProps`, #2366); the simulation and the
## generator's checks never do.
var module_ids: Array[String] = []
## For a level file with `rooms`, the entry each box belongs to, or -1; empty
## otherwise. Kept apart from `box_modules` so that a level file's rooms reach
## only the view and never `ReactorFar` or `MinerPlan` (#2366).
var room_boxes: Array[int] = []
## Radius of the exit sphere around the start (RUN-3), also set on `reactor`.
var exit_radius_mm: int = LevelDefaults.FALLBACK_EXIT_RADIUS_MM
## Set by `parse_json` when the text was rejected; empty otherwise.
var error: String = ""


## Parses the text of a level file. On failure `error` is set and the level is
## empty, so nothing half-read is ever flown. `defaults` fills in what the file
## leaves out; the loader reads them from `res://data/level_defaults.json`.
static func parse_json(text: String, defaults: LevelDefaults = null) -> LevelDef:
	var json: JSON = JSON.new()
	if json.parse(text) != OK:
		return _failed("invalid JSON at line %d: %s" % [json.get_error_line(), json.get_error_message()])
	if typeof(json.data) != TYPE_DICTIONARY:
		return _failed("top level must be a JSON object")
	var data: Dictionary = json.data
	var problem: String = _check_keys(data, TOP_KEYS, OPTIONAL_KEYS)
	if problem != "":
		return _failed(problem)
	var level: LevelDef = LevelDef.new()
	if defaults != null:
		level.exit_radius_mm = defaults.exit_radius_mm
	problem = level._read_boxes(data["boxes"])
	if problem == "":
		problem = level._read_start(data["start"])
	if problem == "":
		problem = level._read_robots(data["robots"])
	if problem == "" and data.has("reactor"):
		problem = level._read_reactor(data["reactor"])
	if problem == "" and data.has("exit_radius"):
		problem = level._read_exit_radius(data["exit_radius"])
	if problem == "" and data.has("debris"):
		var read: MeltdownDebris = MeltdownDebris.parse(data["debris"])
		problem = read.error
		level.debris = read
	if problem == "" and data.has("miners"):
		problem = level._read_miners(data["miners"])
	if problem == "" and data.has("rooms"):
		problem = level._read_rooms(data["rooms"])
	if problem == "":
		problem = level._check_connected()
	if problem == "":
		problem = level._check_held()
	if problem != "":
		return _failed(problem)
	return level


## Where the player starts, metres.
## The module index of each box for the view to dress rooms by, matching
## `module_ids`: `box_modules` for a generated level, `room_boxes` for a file.
func view_box_modules() -> Array[int]:
	return box_modules if not box_modules.is_empty() else room_boxes


func start_position() -> Vector3:
	return Vector3(start_position_mm) / float(RobotSpawn.SCALE)


## The direction the player faces at the start, unit length.
func start_facing() -> Vector3:
	return Vector3(start_facing_mm).normalized()


func _read_start(value: Variant) -> String:
	if typeof(value) != TYPE_DICTIONARY:
		return "start: must be a JSON object"
	var entry: Dictionary = value
	var problem: String = _check_keys(entry, START_KEYS)
	var read: Array[Vector3i] = []
	if problem == "":
		problem = RobotSpawn.read_mm(entry["position"], "position", read)
	if problem == "":
		problem = RobotSpawn.read_mm(entry["facing"], "facing", read)
	if problem == "" and read[1] == Vector3i.ZERO:
		problem = "facing must not be zero"
	if problem != "":
		return "start: %s" % problem
	start_position_mm = read[0]
	start_facing_mm = read[1]
	return ""


func _read_robots(value: Variant) -> String:
	# Re-encoded so the spawn format has exactly one parser.
	var list: RobotSpawnList = RobotSpawnList.parse_json(JSON.stringify({"robots": value}))
	if list.error != "":
		return list.error
	robots = list
	return ""


func _read_miners(value: Variant) -> String:
	if typeof(value) != TYPE_ARRAY:
		return "key \"miners\" must be a list of positions"
	var read: Array[Vector3i] = []
	for index: int in (value as Array).size():
		var problem: String = RobotSpawn.read_mm(value[index], "position", read)
		if problem != "":
			return "miner %d: %s" % [index + 1, problem]
	miners = read
	return ""


## The `miners` list as a level file holds it: one `[x, y, z]` in metres each.
func miners_json() -> Array:
	var list: Array = []
	for miner: Vector3i in miners:
		list.append([miner.x / float(RobotSpawn.SCALE), miner.y / float(RobotSpawn.SCALE),
				miner.z / float(RobotSpawn.SCALE)])
	return list


func _read_rooms(value: Variant) -> String:
	if typeof(value) != TYPE_ARRAY:
		return "\"rooms\" must be a list"
	var owners: Array[int] = []
	owners.resize(union.boxes.size())
	owners.fill(-1)
	var ids: Array[String] = []
	for entry: Variant in value:
		var where: String = "\"rooms\" entry %d" % ids.size()
		if typeof(entry) != TYPE_DICTIONARY:
			return "%s must be an object" % where
		var problem: String = _check_keys(entry, ROOM_KEYS)
		if problem != "":
			return "%s: %s" % [where, problem]
		if typeof(entry["module"]) != TYPE_STRING or str(entry["module"]) == "":
			return "%s: \"module\" must be a module id" % where
		if typeof(entry["boxes"]) != TYPE_ARRAY or (entry["boxes"] as Array).is_empty():
			return "%s: \"boxes\" must list box indices" % where
		for box: Variant in entry["boxes"]:
			if typeof(box) != TYPE_FLOAT or float(box) != floorf(float(box)) or float(box) < 0.0 \
					or int(box) >= owners.size():
				return "%s: box %s is not a box of the level" % [where, str(box)]
			if owners[int(box)] >= 0:
				return "%s: box %d is already in a room" % [where, int(box)]
			owners[int(box)] = ids.size()
		ids.append(str(entry["module"]))
	module_ids = ids
	room_boxes = owners
	return ""


func _read_reactor(value: Variant) -> String:
	# One place to set the exit in a level file: the top level.
	if typeof(value) == TYPE_DICTIONARY and (value as Dictionary).has("exit_radius"):
		return "reactor: unknown key \"exit_radius\" (it belongs at the top level)"
	var read: ReactorState = ReactorState.parse(value)
	if read.error != "":
		return read.error
	reactor = read
	# The default exit until a top-level `exit_radius` replaces it.
	reactor.exit_radius_mm = exit_radius_mm
	return ""


func _read_exit_radius(value: Variant) -> String:
	var read: Array[int] = []
	var problem: String = ReactorState.read_radius_mm(value, "exit_radius", read)
	if problem != "":
		return problem
	exit_radius_mm = read[0]
	if reactor != null:
		reactor.exit_radius_mm = exit_radius_mm
	return ""


func _check_held() -> String:
	if not union.holds(start_position(), CLEARANCE_M):
		return "start: position is not inside the level with %s m to spare" % CLEARANCE_M
	for index: int in robots.spawns.size():
		if not union.holds(robots.spawns[index].position(), CLEARANCE_M):
			return "robot %d: position is not inside the level with %s m to spare" \
					% [index + 1, CLEARANCE_M]
	for index: int in miners.size():
		if not union.holds(Vector3(miners[index]) / float(RobotSpawn.SCALE), CLEARANCE_M):
			return "miner %d: position is not inside the level with %s m to spare" \
					% [index + 1, CLEARANCE_M]
	if reactor != null and not union.holds(reactor.position(), reactor.radius()):
		return "reactor: position is not inside the level with its radius to spare"
	return ""


static func _failed(message: String) -> LevelDef:
	var level: LevelDef = LevelDef.new()
	level.error = message
	return level
