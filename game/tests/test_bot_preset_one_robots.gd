extends RefCounted

## The preset-1 bot against robots (#1805, CMF-5, CMB-8, G3): flying without
## roll, with slow turns and aiming by look-aim as preset 1 has it, the bot
## clears and escapes at least the bar's number of generated levels with
## robots. The bar and the seeds live in `net/bot_preset_one_bar.json`, next
## to the bot's preset-1 settings, so the Planner can move the bar without a
## code change. This file runs alone in CI's last shard (`ShardRule.SOLO`):
## twenty robot flights take about ninety seconds on a desktop.

const Sweep := preload("res://tests/bot_escape_sweep.gd")
const BAR_PATH: String = "res://net/bot_preset_one_bar.json"
const KEYS: Array[String] = ["first_seed", "seeds", "cleared_and_escaped"]
## About ninety seconds on a desktop; CI machines are slower.
const TIME_LIMIT_MS: int = 480000


## The bar file's values by key, or {"error": message}. Every key is a whole
## number, none is missing or unknown, and the bar is 1 to the seed count.
static func load_bar(path: String = BAR_PATH) -> Dictionary:
	var json: JSON = JSON.new()
	if json.parse(FileAccess.get_file_as_string(path)) != OK:
		return {"error": "%s: invalid JSON: %s" % [path, json.get_error_message()]}
	if typeof(json.data) != TYPE_DICTIONARY:
		return {"error": "%s: top level must be an object" % path}
	var data: Dictionary = json.data
	var bar: Dictionary = {}
	for key: Variant in data:
		if not KEYS.has(key):
			return {"error": "%s: unknown key \"%s\"" % [path, str(key)]}
	for key: String in KEYS:
		var value: Variant = data.get(key)
		if typeof(value) != TYPE_FLOAT and typeof(value) != TYPE_INT \
				or float(value) != floorf(float(value)):
			return {"error": "%s: \"%s\" must be a whole number" % [path, key]}
		bar[key] = int(value)
	if bar["seeds"] < 1 or bar["first_seed"] < 1:
		return {"error": "%s: seeds and first_seed must be at least 1" % path}
	if bar["cleared_and_escaped"] < 1 or bar["cleared_and_escaped"] > bar["seeds"]:
		return {"error": "%s: the bar must be 1 to the seed count" % path}
	return bar


func test_the_shipped_bar_file_loads() -> String:
	var bar: Dictionary = load_bar()
	return bar.get("error", "")


func test_the_preset_one_bot_clears_and_escapes_the_bar_with_robots() -> String:
	var bar: Dictionary = load_bar()
	if bar.has("error"):
		return bar["error"]
	var result: Dictionary = Sweep.run(bar["first_seed"], bar["seeds"], true, false, true)
	print("  %s" % Sweep.summary(result))
	print("  %s" % Sweep.details(result))
	for line: String in result["failures"]:
		print("  %s" % line)
	if result["no_reactor"] != 0:
		return "%d seeds without a reactor" % result["no_reactor"]
	# A seed counts once its reactor is destroyed and the ship got out.
	var passed: int = mini(result["cleared"], result["escaped"])
	if passed < bar["cleared_and_escaped"]:
		return "cleared and escaped %d of %d, the bar is %d: %s" % [passed, bar["seeds"],
				bar["cleared_and_escaped"], ", ".join(result["failures"])]
	if result["ms"] > TIME_LIMIT_MS:
		return "took %d ms, over %d" % [result["ms"], TIME_LIMIT_MS]
	return ""


func test_a_broken_bar_file_is_refused() -> String:
	var dir: String = "user://test_bot_preset_one_robots"
	DirAccess.make_dir_recursive_absolute(dir)
	var cases: Dictionary = {
		"over": '{"first_seed": 1, "seeds": 20, "cleared_and_escaped": 21}',
		"unknown": '{"first_seed": 1, "seeds": 20, "cleared_and_escaped": 18, "x": 1}',
		"missing": '{"first_seed": 1, "seeds": 20}',
		"fraction": '{"first_seed": 1, "seeds": 20, "cleared_and_escaped": 17.5}',
	}
	for name: String in cases:
		var path: String = "%s/%s.json" % [dir, name]
		var file: FileAccess = FileAccess.open(path, FileAccess.WRITE)
		file.store_string(cases[name])
		file.close()
		if not load_bar(path).has("error"):
			return "the %s file was accepted" % name
	return ""
