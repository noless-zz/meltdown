extends RefCounted

## What the save keeps for the transfer terminal (#3334, COOP-8): the pilot's
## lasting number and the deals not settled yet.

const PATH: String = "user://test_profile_deals.json"
const HEAD: String = "{\"version\": %d, \"banked\": {}, \"crafted\": [], \"story_seed\": 4%s}"
const GOODS: String = "{\"components\": {\"ore\": 2}, \"miners\": [{\"role\": \"surveyor\", \"rank\": 1, \"story\": \"One.\"}]}"

var _drawn: int = 0


func _draw() -> int:
	_drawn += 1
	return 500 + _drawn


func _load(text: String) -> Profile:
	DirAccess.remove_absolute(PATH)
	if text != "":
		var file: FileAccess = FileAccess.open(PATH, FileAccess.WRITE)
		file.store_string(text)
		file.close()
	return _again()


func _again() -> Profile:
	var store: ProfileStore = ProfileStore.new(PATH)
	store.draw_number = _draw
	return store.load_profile()


func test_the_version_was_raised() -> String:
	# A version 6 build refuses the new keys and would save an empty profile over the file.
	return "" if Profile.VERSION >= 7 else "VERSION is %d" % Profile.VERSION


## Also for a pilot who has nothing else to save yet: a teammate's save may hold a
## deal with that number.
func test_the_number_is_drawn_once_and_on_disk_at_once() -> String:
	for text: String in ["", HEAD % [6, ""], HEAD % [6, ", \"lasting_number\": \"seven\""], HEAD % [6, ", \"lasting_number\": 0"]]:
		_drawn = 0
		var first: int = _load(text).lasting_number
		var second: int = _again().lasting_number
		DirAccess.remove_absolute(PATH)
		if first != 501 or second != 501 or _drawn != 1:
			return "%s: %d then %d after %d draws" % [text, first, second, _drawn]
	return ""


func test_a_number_that_is_there_stays() -> String:
	_drawn = 0
	var profile: Profile = _load(HEAD % [7, ", \"lasting_number\": 77"])
	DirAccess.remove_absolute(PATH)
	return "" if profile.lasting_number == 77 and _drawn == 0 else "%d after %d draws" % [profile.lasting_number, _drawn]


func test_the_number_decides_nothing_in_play() -> String:
	var readers: Array[String] = []
	var folders: Array[String] = ["res://"]
	while not folders.is_empty():
		var folder: String = folders.pop_back()
		for inner: String in DirAccess.get_directories_at(folder):
			if not inner.begins_with(".") and folder.path_join(inner) != "res://tests":
				folders.append(folder.path_join(inner))
		for file: String in DirAccess.get_files_at(folder):
			if file.ends_with(".gd") and FileAccess.get_file_as_string(folder.path_join(file)).contains("lasting_number"):
				readers.append(folder.path_join(file))
	readers.sort()
	var allowed: Array[String] = [
		"res://coop_station_deals.gd", "res://meta/deal_steps.gd", "res://meta/pilot_deal.gd",
		"res://meta/profile.gd", "res://meta/profile_store.gd"]
	return "" if readers == allowed else "read by %s" % [readers]


func test_deals_survive_the_round_trip() -> String:
	var deals: String = "{\"pending\": [{\"number\": 8, \"with\": 9, \"gives\": %s, \"gets\": %s}], \"notes\": [{\"number\": 3, \"with\": 9}]}" % [
		GOODS, "{\"components\": {}, \"miners\": []}"]
	var profile: Profile = Profile.parse_json(HEAD % [7, ", \"lasting_number\": 77, \"deals\": " + deals])
	if profile.error != "":
		return profile.error
	var open: PilotDeal = profile.deals.pending_with(9)
	if open == null or open.number != 8 or open.gives.components != {"ore": 2} or open.gives.miners.size() != 1:
		return "read %s" % [profile.deals.to_dict()]
	if profile.deals.noted_with(9) != [3] or not profile.deals.noted_with(8).is_empty():
		return "notes %s" % [profile.deals.notes]
	var read: Profile = Profile.parse_json(profile.to_json())
	return "" if read.to_json() == profile.to_json() and read.lasting_number == 77 else "the text changed on a round trip"


func test_no_deals_leave_no_key() -> String:
	return "the key is written" if Profile.new().to_json().contains("\"deals\"") else ""


func test_wrong_deals_are_refused_naming_the_field() -> String:
	var deal: String = "{\"number\": 8, \"with\": 9, \"gives\": %s, \"gets\": %s}"
	var cases: Dictionary[String, String] = {
		"[]": "\"deals\": must be an object",
		"{\"pending\": []}": "key \"notes\" must be a list",
		"{\"pending\": [], \"notes\": [], \"more\": 1}": "unknown key \"more\"",
		"{\"pending\": [4], \"notes\": []}": "pending entry 1 must be an object",
		"{\"pending\": [{\"number\": 0}], \"notes\": []}": "pending entry 1 key \"number\"",
		"{\"pending\": [{\"number\": 8, \"with\": 9, \"gives\": 3}], \"notes\": []}": "key \"gives\": must be an object",
		"{\"pending\": [%s], \"notes\": []}" % (deal % [GOODS, "{\"components\": {\"ore\": 1.5}, \"miners\": []}"]): "key \"gets\": component \"ore\"",
		"{\"pending\": [%s], \"notes\": []}" % (deal % [GOODS, "{\"components\": {}, \"miners\": [{\"role\": \"\"}]}"]): "miner 1 has no \"role\"",
		"{\"pending\": [%s, %s], \"notes\": []}" % [deal % [GOODS, GOODS], deal % [GOODS, GOODS]]: "pending entry 2 is a second deal",
		"{\"pending\": [], \"notes\": [{\"number\": 3}]}": "notes entry 1 key \"with\"",
		"{\"pending\": [], \"notes\": [{\"number\": 3, \"with\": 2, \"x\": 1}]}": "notes entry 1 has unknown key \"x\"",
	}
	for deals: String in cases:
		var profile: Profile = Profile.parse_json(HEAD % [7, ", \"deals\": " + deals])
		if not profile.error.contains(cases[deals]) or not profile.deals.is_empty():
			return "%s: \"%s\"" % [deals, profile.error]
	return ""
