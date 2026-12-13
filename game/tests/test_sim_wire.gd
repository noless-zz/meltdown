extends RefCounted

## The agreed sim as bytes for a rejoining client (#2303, MP-8): `SimWire`
## encodes a sim and decodes it onto one built the same way, which then flies
## on exactly as the original (ARC-2).

const Levels := preload("res://tests/bot_sweep_levels.gd")
const LEVEL_SEED: int = 7


func _sim() -> Sim:
	var levels: Levels = Levels.new(true, true)
	var level: LevelDef = levels.level_of(levels.generate(LEVEL_SEED))
	var session: LocalSession = LocalSession.for_level(level, LEVEL_SEED, null, levels.tuning)
	RunLevelRules.load_files().install(session, level)
	session.sim.set_crew_bonus(CrewBonus.of(1, 30))
	return session.sim


func _fly(sim: Sim, bot: BotPilot, count: int) -> Array[ShipInput]:
	var used: Array[ShipInput] = []
	for i: int in count:
		var input: ShipInput = bot.next_input(sim.tick)
		used.append(input)
		var inputs: Array[ShipInput] = [input]
		sim.step(inputs)
	return used


func test_a_decoded_sim_has_the_same_hash_and_flies_on_the_same() -> String:
	var sender: Sim = _sim()
	var levels: Levels = Levels.new(true, true)
	var bot: BotPilot = BotPilot.new(sender, 0, levels.level_of(levels.generate(LEVEL_SEED)))
	_fly(sender, bot, 600)
	for part: String in ["robots", "salvage", "components", "reactor", "debris", "rescue",
			"alarm", "crew"]:
		var value: Variant = sender.get(part)
		if value == null or (value is Array and (value as Array).is_empty()):
			return "the level has no %s at tick 600, so it cannot be checked" % part
	var bytes: PackedByteArray = SimWire.encode(sender)
	var receiver: Sim = _sim()
	var problem: String = SimWire.decode(bytes, receiver)
	if not problem.is_empty():
		return problem
	print("  sim state at tick %d: %d bytes, %d robots, %d projectiles" % [sender.tick, bytes.size(),
			sender.robots.size(), sender.projectiles.size()])
	if receiver.tick != sender.tick or receiver.state_hash() != sender.state_hash():
		return "decoded tick %d hash %d, sent tick %d hash %d" % [receiver.tick,
				receiver.state_hash(), sender.tick, sender.state_hash()]
	for input: ShipInput in _fly(sender, bot, 600):
		var inputs: Array[ShipInput] = [input]
		receiver.step(inputs)
	if receiver.state_hash() != sender.state_hash():
		return "after 600 more ticks the decoded sim hashes %d, the sender %d" \
				% [receiver.state_hash(), sender.state_hash()]
	return ""


func test_shared_definitions_stay_shared_and_the_rules_stay_the_receivers() -> String:
	var sender: Sim = _sim()
	var levels: Levels = Levels.new(true, true)
	_fly(sender, BotPilot.new(sender, 0, levels.level_of(levels.generate(LEVEL_SEED))), 300)
	var receiver: Sim = _sim()
	var rules: SimRules = receiver.rules
	var problem: String = SimWire.decode(SimWire.encode(sender), receiver)
	if not problem.is_empty():
		return problem
	if receiver.rules != rules:
		return "the receiver's rules were replaced"
	var shared: int = 0
	for i: int in sender.robots.size():
		for j: int in range(i + 1, sender.robots.size()):
			if sender.robots[i].def != sender.robots[j].def:
				continue
			shared += 1
			if receiver.robots[i].def != receiver.robots[j].def:
				return "robots %d and %d share a definition but were given two" % [i, j]
	if shared == 0:
		return "no two robots share a definition, so sharing cannot be checked"
	for serial: Variant in receiver.robot_serials:
		var robot: Variant = receiver.robot_serials[serial]
		if robot is RobotState and not receiver.robots.has(robot):
			return "robot serial %s points outside the decoded robots" % str(serial)
	return ""


func test_bad_bytes_are_refused() -> String:
	var receiver: Sim = Sim.new(1, 1)
	if SimWire.decode(PackedByteArray([1, 2]), receiver).is_empty():
		return "two bytes were accepted"
	var junk: PackedByteArray = PackedByteArray([200, 0, 0, 0, 9, 9, 9, 9])
	if SimWire.decode(junk, receiver).is_empty():
		return "junk was accepted"
	var values: Dictionary = {}
	for property: String in SimWire._properties(receiver):
		values[property] = receiver.get(property) if typeof(receiver.get(property)) != TYPE_OBJECT \
				and typeof(receiver.get(property)) != TYPE_ARRAY \
				and typeof(receiver.get(property)) != TYPE_DICTIONARY else null
	for path: String in ["res://tests/test_sim_wire.gd", "res://core/../tests/test_sim_wire.gd",
			"res://core//../tests/test_sim_wire.gd", "res://core/./sim.gd"]:
		values["crew"] = {"o": 1, "script": path, "fields": {}}
		var problem: String = SimWire.decode(_packed(var_to_bytes(values)), Sim.new(1, 1))
		if not problem.contains("not core state"):
			return "script %s was not refused: %s" % [path, problem]
	return ""


func test_a_size_over_the_cap_is_refused_before_decompressing() -> String:
	var bytes: PackedByteArray = SimWire.encode(Sim.new(1, 1))
	if SimWire.decode(bytes, Sim.new(1, 1)) != "":
		return "a real state was refused"
	if bytes.decode_u32(0) > SimWire.MAX_RAW_BYTES / 16:
		return "a one-ship state is %d bytes, too close to the cap" % bytes.decode_u32(0)
	bytes.encode_u32(0, 0xFFFFFFFF)
	var problem: String = SimWire.decode(bytes, Sim.new(1, 1))
	if not problem.contains("more than"):
		return "a 4 GiB size was not refused: %s" % problem
	return ""


func _packed(raw: PackedByteArray) -> PackedByteArray:
	var bytes: PackedByteArray = PackedByteArray()
	bytes.resize(4)
	bytes.encode_u32(0, raw.size())
	bytes.append_array(raw.compress(FileAccess.COMPRESSION_ZSTD))
	return bytes


## Escape pods (#2300, on main since this wire was written) ride along: a pod
## left by a lost ship and the once-per-level marks reach the rejoiner.
func test_escape_pods_cross_the_wire() -> String:
	var rules: EscapePodRules = EscapePodRules.parse_json(
			FileAccess.get_file_as_string("res://data/coop/pod.json"))
	var sender: Sim = Sim.new(2300, 2)
	var receiver: Sim = Sim.new(2300, 2)
	for sim: Sim in [sender, receiver]:
		if EscapePods.install(sim, rules) != "":
			return "pods did not install"
	var still: Array[ShipInput] = [ShipInput.from_floats(Vector3.ZERO, Vector3.ZERO),
			ShipInput.from_floats(Vector3.ZERO, Vector3.ZERO)]
	sender.step(still)
	var live: Array[bool] = ExitRule.live_ships(sender)
	sender.ships[1].hull = 0.0
	EscapePods.step(sender, live)
	if sender.pods.pods.size() != 1:
		return "the sender left %d pods" % sender.pods.pods.size()
	var problem: String = SimWire.decode(SimWire.encode(sender), receiver)
	if not problem.is_empty():
		return problem
	if receiver.pods == null or receiver.pods.pods.size() != 1 or not receiver.pods.ejected[1]:
		return "the receiver did not get the pod"
	if receiver.pods.rules == null or receiver.pods.rules.tow_reach != rules.tow_reach:
		return "the receiver's pods have no rules"
	for i: int in 120:
		sender.step(still)
		receiver.step(still)
	if receiver.state_hash() != sender.state_hash():
		return "after 120 ticks the receiver hashes %d, the sender %d" \
				% [receiver.state_hash(), sender.state_hash()]
	return ""
