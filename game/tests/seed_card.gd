extends "res://tests/seed_card_pick.gd"

## One line per generated seed, saying what its level holds (#532, DEV-6,
## GEN-2, GEN-5, RUN-4, RUN-5): gate G3's human half flies "three unseen
## seeds", and without this the owner cannot tell which seeds have a loop, a
## blast door, fire or a long escape without flying many of them.
##
##     godot --headless --path game -s res://tests/seed_card.gd -- --seeds=200 --first=1
##     godot --headless --path game -s res://tests/seed_card.gd -- --seeds=200 --first=1 --pick=3
##     godot --headless --path game -s res://tests/seed_card.gd -- --seeds=200 --pick=3 --fair
##
## Each level is built as the validator sweep builds it: `SeedLevel`'s inputs,
## generator and level (the loader `--seed` flies), checked by the validator and
## `seed_sweep.gd`'s `debris_route`, so a card describes the level the owner
## will fly. Without `--pick` it prints a `MELTDOWN_SEED_CARD` line per seed.
## With `--pick=N` it prints the cards of N seeds chosen to cover, between
## them, a loop, a door, a fire and the range's longest escape, then a
## `MELTDOWN_SEED_PICK` line; it exits 1 when they cannot cover all four.
## `--fair` (#547, G3) only lets the pick take a seed after the bot pilot has
## destroyed its reactor and escaped, so the owner is never handed an ambush.
## The functions are static so the unit test can call them without starting a
## second SceneTree.
## The pick and its line are in `seed_card_pick.gd` (issue #2129).

const SeedSweep := preload("res://tests/seed_sweep.gd")
const CARD_TAG: String = "MELTDOWN_SEED_CARD"


## The card for `level_seed`, built from `inputs` as the sweep builds it:
## "seed", "modules" (placed), "loops", "robots", "spheres", "doors" and
## "fires" (debris entries of each kind), "escape_mm" (the shortest path from
## the reactor to the exit, `EscapePath.UNREACHABLE` without one), "countdown_ticks"
## (what `ReactorState.meltdown_ticks_for_path` gives for it, 0 without a
## reactor) and "valid" (the level built and passed the sweep's checks).
static func card(inputs: SeedLevel, level_seed: int) -> Dictionary:
	var generator: MineGenerator = inputs.generate(level_seed)
	var level: LevelDef = inputs.level_of(generator)
	var result: Dictionary = {"seed": level_seed, "modules": generator.placements.size(),
			"loops": generator.loops, "robots": level.robots.spawns.size(), "spheres": 0,
			"doors": 0, "fires": 0, "escape_mm": EscapePath.UNREACHABLE, "countdown_ticks": 0,
			"valid": false}
	if level.debris != null:
		for index: int in level.debris.size():
			var kind: String = "fires" if level.debris.is_fire(index) \
					else ("doors" if level.debris.is_box(index) else "spheres")
			result[kind] += 1
	if level.error != "" or level.reactor == null:
		return result
	# Where the ship is when the reactor dies (RUN-5), as the validator measures it.
	var path_mm: int = EscapePath.length_mm(level.union, level.reactor.position(),
			level.start_position())
	result["escape_mm"] = path_mm
	result["countdown_ticks"] = level.reactor.meltdown_ticks() if path_mm == EscapePath.UNREACHABLE \
			else level.reactor.meltdown_ticks_for_path(path_mm)
	var found: Array[String] = inputs.validate(level, generator)
	if found.is_empty() and level.debris != null:
		var held: Array[int] = []
		if SeedSweep.debris_route(level, inputs.tuning.radius, held) != "":
			found.append("debris_route")
	result["valid"] = found.is_empty()
	return result


## Cards for `first_seed` up to `first_seed + count - 1`, or one card holding
## only "error" when a data file is broken.
static func cards(first_seed: int, count: int) -> Array[Dictionary]:
	var inputs: SeedLevel = SeedLevel.load_inputs()
	var list: Array[Dictionary] = []
	if inputs.error != "":
		list.append({"error": inputs.error})
		return list
	for level_seed: int in range(first_seed, first_seed + count):
		list.append(card(inputs, level_seed))
	return list


## `MELTDOWN_SEED_CARD {"seed":s,...,"valid":true}`, keys in a fixed order and
## the escape and countdown to one decimal, so a line is the same on every machine.
static func line(seed_card: Dictionary) -> String:
	var escape_mm: int = seed_card["escape_mm"]
	var escape_m: String = "-1" if escape_mm == EscapePath.UNREACHABLE \
			else "%.1f" % (escape_mm / float(RobotSpawn.SCALE))
	# A `--fair` card adds the bot's escape at the end, so other cards keep their bytes.
	var bot: String = ',"bot":"escaped","escape_tick":%d' % seed_card["escape_tick"] \
			if seed_card.has("escape_tick") else ""
	return '%s {"seed":%d,"modules":%d,"loops":%d,"robots":%d,"spheres":%d,"doors":%d,"fires":%d,"escape_m":%s,"countdown_s":%.1f,"valid":%s%s}' % [
			CARD_TAG, seed_card["seed"], seed_card["modules"], seed_card["loops"],
			seed_card["robots"], seed_card["spheres"], seed_card["doors"], seed_card["fires"],
			escape_m, seed_card["countdown_ticks"] / float(ReactorState.TICKS_PER_SECOND),
			"true" if seed_card["valid"] else "false", bot]


## Every seed named by a step of the suite at `path` (the m3 suite by default),
## so the pick can prefer seeds the owner has not watched the bot fly.
static func suite_seeds(path: String = M3SeedPick.SUITE_PATH) -> Array[int]:
	var seeds: Array[int] = []
	var data: Variant = JSON.parse_string(SeedLevel.read_text(path))
	if not data is Dictionary:
		return seeds
	for step: Variant in (data as Dictionary).get("steps", []):
		if step is Dictionary and (step as Dictionary).has("seed"):
			var level_seed: int = int(step["seed"])
			if not seeds.has(level_seed):
				seeds.append(level_seed)
	return seeds


func _init() -> void:
	var options: Dictionary[String, int] = {"seeds": 200, "first": 1, "pick": 0}
	var fair: bool = false
	for argument: String in OS.get_cmdline_user_args():
		if argument == "--fair":
			fair = true
			continue
		var parts: PackedStringArray = argument.trim_prefix("--").split("=")
		if parts.size() != 2 or not options.has(parts[0]) or not parts[1].is_valid_int():
			printerr("unknown option ", argument, "; expected --seeds=N, --first=S, --pick=N or --fair")
			quit(2)
			return
		options[parts[0]] = parts[1].to_int()
	if options["seeds"] < 1 or options["pick"] < 0:
		printerr("--seeds must be at least 1 and --pick at least 0")
		quit(2)
		return
	if fair and options["pick"] == 0:
		printerr("--fair only applies with --pick=N")
		quit(2)
		return
	var list: Array[Dictionary] = cards(options["first"], options["seeds"])
	if list.size() == 1 and list[0].has("error"):
		printerr(list[0]["error"])
		quit(1)
		return
	if options["pick"] == 0:
		for seed_card: Dictionary in list:
			print(line(seed_card))
		quit(0)
		return
	var picked: Dictionary = pick(list, suite_seeds(), options["pick"], fair)
	for level_seed: int in picked["seeds"]:
		var seed_card: Dictionary = list[level_seed - options["first"]]
		if fair:
			seed_card["escape_tick"] = picked["escape_ticks"][level_seed]
		print(line(seed_card))
	print(pick_line(picked))
	quit(0 if (picked["missing"] as Array).is_empty() else 1)
