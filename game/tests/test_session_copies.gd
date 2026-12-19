extends RefCounted

## The robots and floating parts the session copies for the view after every tick
## are written over older copies instead of made anew (#2719, PRF-2). They are
## still copies (MP-2), equal to the simulation field by field, and nothing a view
## took changes under it before its next frame.

## Six robots, four of them destroyed, with parts dropped and four picked up.
const REPLAY_FILE: String = "res://acceptance/replays/flare_salvage.replay"
const ROBOT_FILE: String = "res://data/robots/drone.json"
const TIME_LIMIT_MSEC: int = 30000


func _replay() -> Replay:
	return Replay.load_file(REPLAY_FILE)


## Every script variable of `source` by name, as it is now.
static func _values(source: Object) -> Dictionary:
	var values: Dictionary = {}
	for field: String in SessionSnapshots.script_variables(source):
		values[field] = source.get(field)
	return values


static func _all_values(sources: Array) -> Array[Dictionary]:
	var values: Array[Dictionary] = []
	for source: Object in sources:
		values.append(_values(source))
	return values


## Where `copies` differ from `expected`, or "".
static func _difference(what: String, copies: Array, expected: Array[Dictionary]) -> String:
	if copies.size() != expected.size():
		return "%d %s for %d" % [copies.size(), what, expected.size()]
	for index: int in copies.size():
		for field: String in expected[index]:
			var value: Variant = (copies[index] as Object).get(field)
			if value != expected[index][field]:
				return "%s %d has %s %s, expected %s" % [what, index, field, value, expected[index][field]]
	return ""


## A value other than `value`, of the same type; null for a type not known here.
static func _other_than(value: Variant, field: String) -> Variant:
	match typeof(value):
		TYPE_BOOL: return not value
		TYPE_INT: return int(value) + 7
		TYPE_FLOAT: return float(value) + 0.25
		TYPE_STRING: return str(value) + "x"
		TYPE_VECTOR3: return (value as Vector3) + Vector3(1.0, 2.0, 3.0)
		TYPE_BASIS: return (value as Basis).rotated(Vector3.UP, 0.5)
	return {"def": RobotDef.new(), "weapon": WeaponDef.new(), "roll": WeaponRoll.new()}.get(field, null)


## Sets every field of `source` to another value than `copy` holds; returns the
## field it cannot set, or "".
static func _change_all(source: Object, copy: Object) -> String:
	for field: String in SessionSnapshots.script_variables(source):
		var value: Variant = _other_than(copy.get(field), field)
		if value == null:
			return field
		source.set(field, value)
	return ""


func test_every_field_reaches_a_copy_used_again() -> String:
	var def: RobotDef = RobotDef.parse_json(FileAccess.get_file_as_string(ROBOT_FILE))
	var robots: Array[RobotState] = [RobotState.new(def)]
	var parts: Array[SalvageItem] = [SalvageItem.new("pulse_cannon")]
	var robot_copies: Array[RobotState] = SessionSnapshots.robots(robots)
	var part_copies: Array[SalvageItem] = SessionSnapshots.salvage(parts)
	var unset: String = _change_all(robots[0], robot_copies[0]) + _change_all(parts[0], part_copies[0])
	if unset != "":
		return "this test knows no second value for the new field %s" % unset
	if not is_same(SessionSnapshots.robots(robots, robot_copies)[0], robot_copies[0]) \
			or not is_same(SessionSnapshots.salvage(parts, part_copies)[0], part_copies[0]):
		return "a copy given for reuse was replaced"
	var problem: String = _difference("robot copies", robot_copies, _all_values(robots))
	return problem if problem != "" else _difference("part copies", part_copies, _all_values(parts))


func test_reuse_follows_the_number_of_robots_and_parts() -> String:
	var def: RobotDef = RobotDef.parse_json(FileAccess.get_file_as_string(ROBOT_FILE))
	var robots: Array[RobotState] = []
	var parts: Array[SalvageItem] = []
	var robot_copies: Array[RobotState] = []
	var part_copies: Array[SalvageItem] = []
	for count: int in [3, 1, 0, 2]:
		robots.clear()
		parts.clear()
		for index: int in count:
			robots.append(RobotState.new(def, Vector3(count, index, 0.0)))
			parts.append(SalvageItem.new("part-%d" % index, Vector3(count, index, 0.0)))
		robot_copies = SessionSnapshots.robots(robots, robot_copies)
		part_copies = SessionSnapshots.salvage(parts, part_copies)
		var problem: String = _difference("robot copies", robot_copies, _all_values(robots))
		problem += _difference("part copies", part_copies, _all_values(parts))
		if problem != "":
			return problem
	return ""


## Over the replay's deaths, drops and pick-ups: once every set has been written,
## a tick that adds nothing makes no new object.
func test_a_tick_makes_no_new_robot_or_part() -> String:
	var replay: Replay = _replay()
	var session: LocalSession = ReplayInputSource.new(replay).new_session()
	# Held, so a freed object's identity cannot come back as a new one's.
	var seen: Dictionary[Object, bool] = {}
	for robot: RobotState in session.current_robots():
		seen[robot] = true
	var settled_ticks: int = 0
	var parts_seen_again: int = 0
	var since_added: int = 0
	var robots: int = session.sim.robots.size()
	var parts: int = session.sim.salvage.size()
	for tick: int in replay.frames.size():
		session.advance(ShipState.TICK_DT)
		var added: bool = session.sim.robots.size() > robots or session.sim.salvage.size() > parts
		robots = session.sim.robots.size()
		parts = session.sim.salvage.size()
		since_added = 0 if added else since_added + 1
		var copies: Array[Object] = []
		copies.append_array(session.current_robots())
		copies.append_array(session.current_salvage())
		for copy: Object in copies:
			if since_added >= LocalSessionFrames.KEPT_TICKS and not seen.has(copy):
				return "tick %d made a new %s" % [tick, "robot" if copy is RobotState else "part"]
			seen[copy] = true
		if since_added >= LocalSessionFrames.KEPT_TICKS:
			settled_ticks += 1
			parts_seen_again += parts
	if settled_ticks < 100 or parts_seen_again == 0:
		return "only %d ticks and %d parts were judged" % [settled_ticks, parts_seen_again]
	return ""


func test_the_copies_equal_the_simulation_over_a_replay() -> String:
	var replay: Replay = _replay()
	return _follow(ReplayInputSource.new(replay).new_session(), replay.frames.size())


## A co-op client's prediction makes every simulation object anew on each replay.
func test_the_copies_equal_the_simulation_of_a_client_that_rolls_back() -> String:
	var replay: Replay = _replay()
	var header: Replay = _replay()
	header.frames.clear()
	var coop: HostedCoop = HostedCoop.new()
	var alone: Array[ShipInputSource] = []
	var problem: String = coop.start(header, ReplayInputSource.new(replay), alone)
	if problem == "":
		var session: LocalSession = LocalSession.new()
		session.fly_hosted(coop)
		problem = "" if session.rolls_back else "the hosted session does not roll back"
		if problem == "":
			problem = _follow(session, replay.frames.size())
		if problem == "":
			problem = coop.problems()
	coop.stop()
	return problem


## Flies `ticks` ticks and compares both sets of copies with the simulation after
## each; the flight must hold a death, a drop and a pick-up.
func _follow(session: LocalSession, ticks: int) -> String:
	var deadline: int = Time.get_ticks_msec() + TIME_LIMIT_MSEC
	var robots: Array[Dictionary] = _all_values(session.sim.robots)
	var parts: Array[Dictionary] = _all_values(session.sim.salvage)
	var deaths: int = 0
	var drops: int = 0
	var taken: int = 0
	while session.sim.tick < ticks:
		if Time.get_ticks_msec() > deadline:
			return "%d ticks did not finish in time" % ticks
		var tick: int = session.sim.tick
		session.advance(ShipState.TICK_DT)
		if session.sim.tick == tick:
			OS.delay_usec(200)  # A co-op stall: the host has not answered yet.
			continue
		var robots_now: Array[Dictionary] = _all_values(session.sim.robots)
		var parts_now: Array[Dictionary] = _all_values(session.sim.salvage)
		var problem: String = _difference("previous robots", session.previous_robots(), robots)
		problem += _difference("current robots", session.current_robots(), robots_now)
		problem += _difference("previous parts", session.previous_salvage(), parts)
		problem += _difference("current parts", session.current_salvage(), parts_now)
		if problem != "":
			return "tick %d: %s" % [session.sim.tick, problem]
		deaths += maxi(robots.size() - robots_now.size(), 0)
		drops += maxi(parts_now.size() - parts.size(), 0)
		taken += maxi(parts.size() - parts_now.size(), 0)
		robots = robots_now
		parts = parts_now
	if deaths == 0 or drops == 0 or taken == 0:
		return "the flight had %d deaths, %d drops and %d pick-ups; it needs each" % [deaths, drops, taken]
	return ""


func test_changing_the_copies_every_tick_changes_no_hash() -> String:
	var replay: Replay = _replay()
	var session: LocalSession = ReplayInputSource.new(replay).new_session()
	for tick: int in replay.frames.size():
		session.advance(ShipState.TICK_DT)
		var before: int = session.sim.state_hash()
		var robots: Array[RobotState] = session.previous_robots() + session.current_robots()
		for robot: RobotState in robots:
			robot.position += Vector3.ONE
			robot.hull = 0.0
			robot.weapon = null
		var parts: Array[SalvageItem] = session.previous_salvage() + session.current_salvage()
		for part: SalvageItem in parts:
			part.position += Vector3.ONE
			part.part_id = "changed"
		if session.sim.state_hash() != before:
			return "changing the copies of tick %d changed the simulation" % tick
	var flown: int = replay.run().state_hash()
	return "" if session.sim.state_hash() == flown else "the run ended on another hash than its replay"


## The longest frame: a snap's tick of its own, then as many as `advance` allows.
## What the view took on the frame before is unchanged and is told from the new
## copies by its objects, as `RobotHitTracker` does.
func test_what_a_view_took_holds_through_the_longest_frame() -> String:
	var replay: Replay = _replay()
	var session: LocalSession = ReplayInputSource.new(replay).new_session()
	while session.sim.tick < replay.frames.size():
		var previous: Array[RobotState] = session.previous_robots()
		var current: Array[RobotState] = session.current_robots()
		var parts: Array[SalvageItem] = session.previous_salvage() + session.current_salvage()
		var previous_values: Array[Dictionary] = _all_values(previous)
		var current_values: Array[Dictionary] = _all_values(current)
		var part_values: Array[Dictionary] = _all_values(parts)
		var ran: int = session.advance(ShipState.TICK_DT)
		ran += session.advance(ShipState.TICK_DT * float(LocalSession.MAX_TICKS_PER_ADVANCE))
		if ran != LocalSession.MAX_TICKS_PER_ADVANCE + 1:
			return "the long frame ran %d ticks" % ran
		var problem: String = _difference("held previous robots", previous, previous_values)
		problem += _difference("held current robots", current, current_values)
		problem += _difference("held parts", parts, part_values)
		if problem != "":
			return problem
		for robot: RobotState in session.current_robots():
			if current.has(robot):
				return "a new tick's robot is the object drawn on the frame before"
	return ""
