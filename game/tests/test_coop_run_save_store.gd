extends RefCounted

## The team run kept on the host's headset (#3206, RUN-8, NAM-1): one file of its
## own, apart from the solo run's; a second save replaces the first; reading leaves
## it; a kill in the middle of a save leaves the old one whole; a newer build's file
## is neither read, overwritten nor deleted.

const DIR: String = "user://test_coop_run_save_store"
const BIG_SEED: int = 9007199254740993  # 2^53 + 1, which a float cannot hold.


func _store() -> CoopRunSaveStore:
	DirAccess.make_dir_recursive_absolute(DIR)
	var store: CoopRunSaveStore = CoopRunSaveStore.new(DIR + "/meltdown_coop_run.json")
	_clean(store)
	return store


func _clean(store: CoopRunSaveStore) -> void:
	for path: String in [store.path, store.temp_path()]:
		if FileAccess.file_exists(path):
			DirAccess.remove_absolute(path)


func _write(path: String, text: String) -> void:
	var file: FileAccess = FileAccess.open(path, FileAccess.WRITE)
	file.store_string(text)
	file.close()


func _run(next_level: int, run_seed: int = BIG_SEED) -> CoopRunSave:
	var run: CoopRunSave = CoopRunSave.new()
	run.run_seed = run_seed
	run.next_level = next_level
	run.levels = 8
	run.first = "deep"
	for level: int in range(2, next_level):
		run.chosen.append("chute")
	return run


func test_the_file_is_its_own_and_uses_the_codename() -> String:
	var path: String = CoopRunSaveStore.new().path
	if path != "user://meltdown_coop_run.json":
		return "the default path is %s" % path
	return "" if not [RunSaveStore.DEFAULT_PATH, ProfileStore.DEFAULT_PATH].has(path) else "the file is shared"


func test_a_saved_run_reads_back_and_stays() -> String:
	var store: CoopRunSaveStore = _store()
	if store.has_save() or store.read() != null or store.message == "":
		return "an empty place gave a run, message '%s'" % store.message
	var saved: bool = store.save(_run(4))
	var first: CoopRunSave = CoopRunSaveStore.new(store.path).read()
	var again: CoopRunSave = store.read()
	var temp_left: bool = FileAccess.file_exists(store.temp_path())
	_clean(store)
	if not saved or first == null or first.to_json() != _run(4).to_json() or first.run_seed != BIG_SEED:
		return "read back %s ('%s')" % ["nothing" if first == null else first.to_json(), store.message]
	if again == null:
		return "looking at the run took it"
	return "the temporary file was left behind" if temp_left else ""


func test_the_file_names_no_ship_player_or_friendly_fire() -> String:
	var data: Dictionary = JSON.parse_string(_run(3).to_json())
	var keys: Array = data.keys()
	keys.sort()
	return "" if keys == ["chosen", "first", "levels", "next_level", "run_seed", "version"] else "the file holds %s" % [keys]


func test_a_second_run_replaces_the_first() -> String:
	var store: CoopRunSaveStore = _store()
	store.save(_run(4))
	store.save(_run(2, 7))
	var kept: CoopRunSave = store.read()
	_clean(store)
	return "" if kept != null and kept.to_json() == _run(2, 7).to_json() else "the second run did not replace the first"


func test_a_kill_in_the_middle_leaves_the_old_run_whole() -> String:
	var store: CoopRunSaveStore = _store()
	var killed: CoopRunSaveStore = CoopRunSaveStore.new(store.path)
	killed.stop_before_rename = true
	killed.save(_run(3))
	var first_counts: bool = store.has_save()
	store.save(_run(4))
	killed.save(_run(6))
	var half_done: bool = FileAccess.file_exists(store.temp_path())
	var kept: CoopRunSave = store.read()
	var discarded: bool = store.discard()
	var left: bool = store.has_save() or FileAccess.file_exists(store.temp_path())
	_clean(store)
	if first_counts or not half_done:
		return "a killed first save counts as a run, or the kill was not tried"
	if kept == null or kept.to_json() != _run(4).to_json():
		return "after the kill the file reads '%s'" % store.message
	return "" if discarded and not left else "discard left a file: %s" % store.message


func test_a_newer_builds_file_is_left_alone_with_a_reason() -> String:
	var store: CoopRunSaveStore = _store()
	var text: String = "{\"version\": %d, \"run_seed\": \"1\", \"crew\": []}" % (CoopRunSave.VERSION + 1)
	_write(store.path, text)
	var said: Array[String] = []
	var read: CoopRunSave = store.read()
	said.append(store.message)
	var saved: bool = store.save(_run(3))
	said.append(store.message)
	var discarded: bool = store.discard()
	said.append(store.message)
	var on_disk: String = FileAccess.get_file_as_string(store.path)
	_clean(store)
	if read != null or saved or discarded or on_disk != text:
		return "read %s, saved %s, deleted %s, on disk: %s" % [read, saved, discarded, on_disk]
	return "" if said.all(func(line: String) -> bool: return line.contains("newer")) else "the reasons are %s" % [said]


func test_an_unreadable_file_gives_a_reason_and_can_be_replaced() -> String:
	var store: CoopRunSaveStore = _store()
	var good: Dictionary = JSON.parse_string(_run(3).to_json())
	var texts: Array[String] = ["", "[]", "{\"version\": ", "{\"version\": 0}", "{\"version\": true}", "{\"version\": 1}"]
	for change: Array in [["ship", "default_ship"], ["run_seed", 5], ["run_seed", "05"], ["next_level", 2.5], ["next_level", 1],
			["next_level", 9], ["next_level", 4], ["levels", 1], ["levels", RunPlan.MOST_LEVELS + 1], ["levels", "8"],
			["first", 3], ["chosen", "chute"], ["chosen", [4]], ["chosen", [""]], ["chosen", []]]:
		var bad: Dictionary = good.duplicate(true)
		bad[change[0]] = change[1]
		texts.append(JSON.stringify(bad))
	var problem: String = ""
	for text: String in texts:
		_write(store.path, text)
		if store.read() != null or store.message == "" or not store.has_save():
			problem = "'%s' was read, taken away or refused without a reason" % text
			break
	var saved: bool = store.save(_run(3))
	_clean(store)
	return problem if problem != "" or saved else "a run could not be kept over an unreadable file"


func test_a_run_that_would_not_read_back_is_not_written() -> String:
	var store: CoopRunSaveStore = _store()
	store.save(_run(4))
	var bad: CoopRunSave = _run(5)
	bad.chosen.clear()
	var saved: bool = store.save(bad)
	var why: String = store.message
	var kept: CoopRunSave = store.read()
	_clean(store)
	if saved or not why.contains("chosen"):
		return "saved %s, message '%s'" % [saved, why]
	return "" if kept != null and kept.next_level == 4 else "the refusal touched the file"


func test_a_missing_folder_fails_with_a_reason() -> String:
	var store: CoopRunSaveStore = CoopRunSaveStore.new(DIR + "/no_such_dir/run.json")
	return "" if not store.save(_run(3)) and store.message != "" else "a save into a missing folder reported success"


func test_the_solo_run_and_the_team_run_leave_each_other_alone() -> String:
	var team: CoopRunSaveStore = _store()
	var solo: RunSaveStore = RunSaveStore.new(DIR + "/meltdown_run.json")
	var waiting: RunSave = RunSave.new()
	waiting.run_seed = 42
	waiting.next_level = 2
	waiting.ship = "default_ship"
	waiting.loadout = {"primary": ["pulse_cannon", ""], "secondary": ["", ""]}
	solo.save(waiting)
	var solo_text: String = FileAccess.get_file_as_string(solo.path)
	team.save(_run(3))
	team.read()
	team.discard()
	var solo_kept: bool = FileAccess.get_file_as_string(solo.path) == solo_text
	team.save(_run(3))
	var team_text: String = FileAccess.get_file_as_string(team.path)
	solo.save(waiting)
	var taken: RunSave = solo.take()
	solo.discard()
	var team_kept: bool = FileAccess.get_file_as_string(team.path) == team_text
	_clean(team)
	if solo_text == "" or not solo_kept:
		return "the team's run changed the solo run's file"
	return "" if taken != null and team_kept else "the solo run changed the team run's file"


func test_the_save_depends_only_on_core() -> String:
	for path: String in ["res://meta/coop_run_save.gd", "res://meta/coop_run_save_store.gd"]:
		var text: String = FileAccess.get_file_as_string(path)
		for word: String in ["Node", "res://", "Input.", "randi", "randf", "Time.", "RunState", "CoopRun."]:
			if text.contains(word):
				return "%s mentions %s" % [path, word]
	return ""
