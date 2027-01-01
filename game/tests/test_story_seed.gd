extends RefCounted

## The story seed a profile keeps (CRW-5, #3003, ARC-1): drawn once, saved at
## once, and no reason to lose anything else in the save.

const DIR: String = "user://test_story_seed"
const PATH: String = DIR + "/meltdown_profile.json"
const SHIPPED: String = "res://tests/fixtures/pre_rank_profile.json"
## A version 4 save, as the build before this one wrote it, with a miner whose rank must stay.
const OLD: String = "{\"version\": 4, \"banked\": {\"ore\": 3}, \"crafted\": [\"needle_gun\"], " \
	+ "\"crew\": [{\"id\": \"crew-1\", \"role\": \"surveyor\", \"rank\": 3}], \"stats\": {\"runs_won\": 4}%s}"

var _drawn: int = 0


func _draw() -> int:
	_drawn += 1
	return 100 + _drawn


## A store whose file holds `text`, or has no file when it is "".
func _store(text: String) -> ProfileStore:
	DirAccess.make_dir_recursive_absolute(DIR)
	DirAccess.remove_absolute(PATH)
	DirAccess.remove_absolute(PATH + ProfileStore.TEMP_SUFFIX)
	if text != "":
		var file: FileAccess = FileAccess.open(PATH, FileAccess.WRITE)
		file.store_string(text)
		file.close()
	_drawn = 0
	return _again()


func _again() -> ProfileStore:
	var store: ProfileStore = ProfileStore.new(PATH)
	store.draw_seed = _draw
	return store


func _done(problem: String) -> String:
	DirAccess.remove_absolute(PATH)
	DirAccess.remove_absolute(PATH + ProfileStore.TEMP_SUFFIX)
	return problem


func _rest_problem(profile: Profile) -> String:
	if profile.banked != {"ore": 3} or profile.crafted != ["needle_gun"] or profile.stats.runs_won != 4:
		return "components, upgrades or statistics changed: %s" % profile.to_json()
	if profile.crew != [{"id": "crew-1", "role": "surveyor", "rank": 3}]:
		return "the crew changed: %s" % str(profile.crew)
	return ""


func test_a_new_profile_has_a_seed_and_keeps_it() -> String:
	var store: ProfileStore = _store("")
	var profile: Profile = store.load_profile()
	if profile.story_seed != 101:
		return _done("the seed is %d" % profile.story_seed)
	if not store.save(profile):
		return _done(store.message)
	var read: Profile = _again().load_profile()
	return _done("" if read.story_seed == 101 and _drawn == 1 else "read back %d after %d draws" % [read.story_seed, _drawn])


func test_an_older_save_gets_its_seed_once_and_it_is_on_disk() -> String:
	var store: ProfileStore = _store(OLD % "")
	var profile: Profile = store.load_profile()
	if store.message != "" or profile.story_seed != 101 or profile.version != Profile.VERSION:
		return _done("message '%s', seed %d, version %d" % [store.message, profile.story_seed, profile.version])
	# No save by the game in between: a pilot may only look round the base.
	var read: Profile = _again().load_profile()
	if read.story_seed != 101 or _drawn != 1:
		return _done("the next load has seed %d after %d draws" % [read.story_seed, _drawn])
	var problem: String = _rest_problem(profile)
	return _done(problem if problem != "" else _rest_problem(read))


func test_an_unreadable_seed_is_replaced_and_nothing_else_is_lost() -> String:
	for bad: String in ["\"seven\"", "null", "true", "[]", "{}", "0", "-4", "1.5", "1e300", "2147483648"]:
		var store: ProfileStore = _store(OLD % (", \"story_seed\": %s" % bad))
		var profile: Profile = store.load_profile()
		var read: Profile = _again().load_profile()
		if store.message != "" or profile.story_seed != 101 or read.story_seed != 101:
			return _done("%s: message '%s', seeds %d and %d" % [bad, store.message, profile.story_seed, read.story_seed])
		var problem: String = _rest_problem(read)
		if problem != "":
			return _done("%s: %s" % [bad, problem])
	return _done("")


func test_a_good_seed_is_left_alone_and_nothing_is_written() -> String:
	for good: int in [StorySeed.MIN, 77, StorySeed.MAX]:
		var text: String = OLD % (", \"story_seed\": %d, \"lasting_number\": 5" % good)
		var profile: Profile = _store(text).load_profile()
		if profile.story_seed != good or _drawn != 0 or FileAccess.get_file_as_string(PATH) != text:
			return _done("%d became %d after %d draws" % [good, profile.story_seed, _drawn])
	return _done("")


func test_a_crew_from_before_ranks_keeps_the_ranks_dealt_beside_its_seed() -> String:
	var store: ProfileStore = _store(FileAccess.get_file_as_string(SHIPPED))
	var profile: Profile = store.load_profile()
	var read: Profile = _again().load_profile()
	if read.story_seed != 101 or read.to_json() != profile.to_json() or CrewRankSpread.needed(read):
		return _done("read back %s" % read.to_json())
	return _done("")


func test_a_crew_still_without_ranks_is_written_as_an_older_build_reads_it() -> String:
	var profile: Profile = Profile.parse_json(FileAccess.get_file_as_string(SHIPPED))
	profile.story_seed = 9
	var data: Dictionary = JSON.parse_string(profile.to_json())
	if int(data["version"]) != Profile.RANKLESS_VERSION or data.has(Profile.KEY_STORY_SEED):
		return "version %s, keys %s" % [data["version"], data.keys()]
	return ""


func test_a_profile_shipped_with_the_game_is_not_written() -> String:
	var before: String = FileAccess.get_file_as_string(SHIPPED)
	var profile: Profile = ProfileStore.new(SHIPPED).load_profile()
	if profile.story_seed == StorySeed.NONE:
		return "no seed"
	return "" if FileAccess.get_file_as_string(SHIPPED) == before else "the shipped file was written"


func test_a_failed_save_of_the_seed_does_not_spoil_the_load() -> String:
	var store: ProfileStore = _store(OLD % "")
	# A folder where the temporary file goes: the save cannot open it.
	DirAccess.make_dir_absolute(store.temp_path())
	var profile: Profile = store.load_profile()
	if store.message != "" or profile.story_seed != 101:
		return _done("message '%s', seed %d" % [store.message, profile.story_seed])
	return _done(_rest_problem(profile))


func test_drawn_seeds_differ_and_are_valid() -> String:
	var seen: Dictionary[int, bool] = {}
	for i: int in 50:
		var drawn: int = StorySeed.draw()
		if StorySeed.read(drawn) != drawn:
			return "%d is not a seed" % drawn
		seen[drawn] = true
	return "" if seen.size() >= 49 else "50 draws gave %d seeds" % seen.size()


func test_the_version_was_raised_for_the_seed() -> String:
	# A version 4 build refuses the new key and would save an empty profile over the file.
	return "" if Profile.VERSION >= 5 else "VERSION is %d" % Profile.VERSION


func test_nothing_in_play_reads_the_seed() -> String:
	var readers: Array[String] = []
	var folders: Array[String] = ["res://"]
	while not folders.is_empty():
		var folder: String = folders.pop_back()
		for inner: String in DirAccess.get_directories_at(folder):
			if not inner.begins_with(".") and folder.path_join(inner) != "res://tests":
				folders.append(folder.path_join(inner))
		for file: String in DirAccess.get_files_at(folder):
			if file.ends_with(".gd") and FileAccess.get_file_as_string(folder.path_join(file)).contains("story_seed"):
				readers.append(folder.path_join(file))
	readers.sort()
	# The base card only carries it to a visitor, whose headset gives out the same stories (#3291).
	# Showing that base takes it from the card, and the check makes a card up (#3293).
	# What a crew tells is kept with the seed it was worked out from, to see if it still holds (#3367).
	var allowed: Array[String] = ["res://acceptance/checks/base_card_shown_check.gd", "res://meta/base_card.gd",
		"res://meta/base_card_bytes.gd", "res://meta/crew_stories.gd", "res://meta/crew_told.gd", "res://meta/hub_visit_text.gd",
		"res://meta/profile.gd", "res://meta/profile_store.gd"]
	return "" if readers == allowed else "read by %s" % str(readers)
