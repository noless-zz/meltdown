extends RefCounted

## Which part of a sharded test run a test file belongs to (issue #1636).
##
## CI runs the unit tests as parallel jobs, each given `--shard=<i>/<n>`. A file
## goes to shard `fnv1a(name) % (n - 1) + 1`, or the last shard if it is listed
## in `SOLO`: the rule depends on the file's name only,
## so adding or removing other files never moves it, and a failure seen in one
## shard is found in the same shard on the next run. The hash is written out here
## instead of `String.hash()` so an engine update cannot reshuffle the shards.

const FLAG: String = "--shard"
## Test files slow enough to get a shard of their own (#1805): with more than
## one shard, each listed file runs in the last shard, alone with the others
## listed, and every other file shares the rest by its hash. With CI's seven
## shards the other files land exactly where six shards put them before.
## test_base_steps_own_state.gd flies the whole m6 base part twice in one scene (#1878).
const SOLO: Array[String] = ["test_bot_preset_one_robots.gd", "test_base_steps_own_state.gd"]
const FNV_OFFSET: int = 2166136261
const FNV_PRIME: int = 16777619
const MASK_32: int = 0xFFFFFFFF


## 32-bit FNV-1a over the UTF-8 bytes of `file`.
static func file_hash(file: String) -> int:
	var value: int = FNV_OFFSET
	for byte: int in file.to_utf8_buffer():
		value = ((value ^ byte) * FNV_PRIME) & MASK_32
	return value


## The shard, 1 to `count`, that runs `file`: the last for a `SOLO` file,
## otherwise one of the shards before it by the file's hash.
static func shard_of(file: String, count: int) -> int:
	if count <= 1:
		return 1
	if SOLO.has(file):
		return count
	return file_hash(file) % (count - 1) + 1


## Whether shard `index` of `count` runs `file`.
static func runs(file: String, index: int, count: int) -> bool:
	return shard_of(file, count) == index


## Reads `--shard=<i>/<n>` or `--shard <i>/<n>` from the user arguments. Returns
## `{"index": int, "count": int, "error": String}`; without the flag the whole
## suite is one shard, 1/1. A malformed value is an error, never a quiet full or
## empty run, so a mistyped CI matrix fails loudly.
static func parse(args: PackedStringArray) -> Dictionary:
	var result: Dictionary = {"index": 1, "count": 1, "error": ""}
	var value: String = ""
	var found: bool = false
	for i: int in args.size():
		var arg: String = args[i]
		if arg.begins_with(FLAG + "="):
			value = arg.substr(FLAG.length() + 1)
			found = true
		elif arg == FLAG:
			value = args[i + 1] if i + 1 < args.size() else ""
			found = true
	if not found:
		return result
	var parts: PackedStringArray = value.split("/")
	if parts.size() != 2 or not parts[0].is_valid_int() or not parts[1].is_valid_int():
		result["error"] = "%s needs <i>/<n>, got '%s'" % [FLAG, value]
		return result
	var index: int = parts[0].to_int()
	var count: int = parts[1].to_int()
	if count < 1 or index < 1 or index > count:
		result["error"] = "%s %s: need 1 <= i <= n" % [FLAG, value]
		return result
	result["index"] = index
	result["count"] = count
	return result
