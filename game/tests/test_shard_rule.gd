extends RefCounted

## Issue #1636: the unit tests split into parallel parts by file name, and the
## parts together run every test file exactly once.

const ShardRule := preload("res://tests/shard_rule.gd")
const TESTS_DIR: String = "res://tests"
## CI's shard count: six shared by hash and the last for `ShardRule.SOLO` (#1805).
const MAX_SHARDS: int = 7


func _test_files() -> PackedStringArray:
	var files: PackedStringArray = []
	for file: String in DirAccess.get_files_at(TESTS_DIR):
		if file.begins_with("test_") and file.ends_with(".gd"):
			files.append(file)
	files.sort()
	return files


func test_every_file_runs_in_exactly_one_shard_for_one_to_seven_shards() -> String:
	var files: PackedStringArray = _test_files()
	if files.size() < 100:
		return "expected the real suite, found only %d test files" % files.size()
	for count: int in range(1, MAX_SHARDS + 1):
		var seen: Dictionary = {}
		for index: int in range(1, count + 1):
			for file: String in files:
				if ShardRule.runs(file, index, count):
					seen[file] = int(seen.get(file, 0)) + 1
		for file: String in files:
			if int(seen.get(file, 0)) != 1:
				return "%s runs %d times with %d shards" % [file, int(seen.get(file, 0)), count]
	return ""


func test_no_shared_shard_of_seven_is_empty_or_lopsided() -> String:
	var files: PackedStringArray = _test_files()
	var shared: int = MAX_SHARDS - 1
	var sizes: Array[int] = []
	sizes.resize(shared)
	sizes.fill(0)
	var placed: int = 0
	for file: String in files:
		var shard: int = ShardRule.shard_of(file, MAX_SHARDS)
		if shard <= shared:
			sizes[shard - 1] += 1
			placed += 1
	var fair: float = float(placed) / shared
	for size: int in sizes:
		if size < fair * 0.5 or size > fair * 1.5:
			return "shard sizes %s are far from %.0f each" % [str(sizes), fair]
	return ""


func test_the_hash_is_fnv1a_and_pinned() -> String:
	# Pinned values: a change here would move files between shards.
	if ShardRule.file_hash("") != 2166136261:
		return "empty name hash %d" % ShardRule.file_hash("")
	if ShardRule.file_hash("test_example.gd") != 3737858329:
		return "test_example.gd hash %d" % ShardRule.file_hash("test_example.gd")
	if ShardRule.file_hash("é") != 513665217:
		return "non-ASCII name not hashed as UTF-8: %d" % ShardRule.file_hash("é")
	return ""


func test_a_file_keeps_its_shard_when_others_are_added() -> String:
	var before: int = ShardRule.shard_of("test_shard_rule.gd", MAX_SHARDS)
	for i: int in 50:
		ShardRule.shard_of("test_new_%d.gd" % i, MAX_SHARDS)
	if ShardRule.shard_of("test_shard_rule.gd", MAX_SHARDS) != before:
		return "shard moved"
	if ShardRule.shard_of("test_shard_rule.gd", 1) != 1:
		return "one shard must hold every file"
	return ""


func test_without_the_flag_the_whole_suite_is_one_shard() -> String:
	var parsed: Dictionary = ShardRule.parse(PackedStringArray(["--only=test_hub"]))
	if parsed["error"] != "" or parsed["index"] != 1 or parsed["count"] != 1:
		return "got %s" % str(parsed)
	return ""


func test_both_flag_forms_are_read() -> String:
	var joined: Dictionary = ShardRule.parse(PackedStringArray(["--shard=3/6"]))
	if joined["error"] != "" or joined["index"] != 3 or joined["count"] != 6:
		return "--shard=3/6 gave %s" % str(joined)
	var spaced: Dictionary = ShardRule.parse(PackedStringArray(["--shard", "2/4"]))
	if spaced["error"] != "" or spaced["index"] != 2 or spaced["count"] != 4:
		return "--shard 2/4 gave %s" % str(spaced)
	return ""


func test_malformed_shards_are_refused() -> String:
	for bad: String in ["--shard=0/6", "--shard=7/6", "--shard=1/0", "--shard=a/6", "--shard=3", "--shard="]:
		var parsed: Dictionary = ShardRule.parse(PackedStringArray([bad]))
		if parsed["error"] == "":
			return "%s was accepted" % bad
	if ShardRule.parse(PackedStringArray(["--shard"]))["error"] == "":
		return "--shard with no value was accepted"
	return ""


## A slow file gets the last shard to itself (#1805), and the other files keep
## the shards six shards gave them, so no failure moves to another shard.
func test_solo_files_run_alone_in_the_last_shard() -> String:
	var files: PackedStringArray = _test_files()
	for solo: String in ShardRule.SOLO:
		if not files.has(solo):
			return "%s is listed as solo but is not a test file" % solo
	for file: String in files:
		var shard: int = ShardRule.shard_of(file, MAX_SHARDS)
		if ShardRule.SOLO.has(file):
			if shard != MAX_SHARDS:
				return "%s runs in shard %d, not alone in %d" % [file, shard, MAX_SHARDS]
		elif shard == MAX_SHARDS:
			return "%s shares the solo shard" % file
		elif shard != ShardRule.file_hash(file) % 6 + 1:
			return "%s moved to shard %d" % [file, shard]
	return ""
