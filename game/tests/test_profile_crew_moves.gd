extends RefCounted

## The save of a crew some miners left and others joined from another base
## (#3333, COOP-8, CRW-5): empty places and stories brought along.

const HEAD: String = "{\"version\": %d, \"banked\": {\"ore\": 2}, \"crafted\": [], \"crew\": [" \
	+ "{\"id\": \"crew-1\", \"role\": \"surveyor\", \"rank\": 1}, {\"id\": \"crew-2\", \"role\": \"shield_tech\", \"rank\": 2%s}]%s}"

## Which of the test's stories the build before this change gave each miner.
const TOLD_BY_VERSION_5: Array[int] = [3, 4, 6, 7, 8, 5, 8, 3]


func test_the_version_was_raised_for_both() -> String:
	# A version 5 build refuses the new keys and would save an empty profile over the file.
	return "" if Profile.VERSION >= 6 else "VERSION is %d" % Profile.VERSION


func test_both_survive_the_round_trip() -> String:
	var profile: Profile = Profile.parse_json(HEAD % [Profile.VERSION, ", \"story\": \"One. Two.\"",
		", \"empty_places\": [{\"place\": 0, \"role\": \"surveyor\"}, {\"place\": 2, \"role\": \"reactor_hand\"}]"])
	if profile.error != "":
		return profile.error
	if profile.crew[1] != {"id": "crew-2", "role": "shield_tech", "rank": 2, "story": "One. Two."}:
		return "read %s" % [profile.crew[1]]
	if profile.empty_places != [{"place": 0, "role": "surveyor"}, {"place": 2, "role": "reactor_hand"}]:
		return "read %s" % [profile.empty_places]
	var read: Profile = Profile.parse_json(profile.to_json())
	if read.error != "" or read.crew != profile.crew or read.empty_places != profile.empty_places:
		return "another crew after saving: %s" % read.error
	return "" if read.to_json() == profile.to_json() else "the text changed on a round trip"


## Written out as the build before wrote it, with the stories that build told.
func test_a_version_5_file_loads_with_every_story_as_it_was() -> String:
	var crew: Array[String] = []
	for i: int in 8:
		crew.append("{\"id\": \"crew-%d\", \"rank\": 1, \"role\": \"%s\"}" % [
			i + 1, ["surveyor", "shield_tech", "cargo_rigger", "reactor_hand"][i % 4]])
	var profile: Profile = Profile.parse_json(
		"{\"version\": 5, \"banked\": {}, \"crafted\": [], \"story_seed\": 11, \"crew\": [%s]}" % ", ".join(crew))
	if profile.error != "" or profile.version != Profile.VERSION or not profile.empty_places.is_empty():
		return "version %d, %s, error \"%s\"" % [profile.version, profile.empty_places, profile.error]
	var roles: CrewRoles = CrewRoles.parse_json(FileAccess.get_file_as_string(CrewRoles.ROLES_FILE))
	# Stories of its own, so that a new one in the shipped file fails nothing here.
	var file: Array[String] = []
	for i: int in 9:
		file.append("{\"text\": \"Story %d. The end.\"%s}" % [i, ", \"role\": \"surveyor\"" if i < 3 else ""])
	var stories: CrewStories = CrewStories.parse_json("{\"stories\": [%s]}" % ", ".join(file), roles)
	var told: Array[int] = []
	for story: String in stories.of_crew(profile):
		told.append(stories.texts.find(story))
	return "" if told == TOLD_BY_VERSION_5 else "stories %s" % [told]


func test_a_wrong_list_is_refused_naming_the_field() -> String:
	var cases: Dictionary[String, String] = {
		"{}": "\"empty_places\": must be a list",
		"[4]": "\"empty_places\": entry 1 must be an object",
		"[{\"role\": \"surveyor\"}]": "entry 1: key \"place\"",
		"[{\"place\": -1, \"role\": \"surveyor\"}]": "entry 1: key \"place\"",
		"[{\"place\": 0.5, \"role\": \"surveyor\"}]": "entry 1: key \"place\"",
		"[{\"place\": true, \"role\": \"surveyor\"}]": "entry 1: key \"place\"",
		"[{\"place\": 0}]": "entry 1: key \"role\"",
		"[{\"place\": 0, \"role\": \"\"}]": "entry 1: key \"role\"",
		"[{\"place\": 0, \"role\": \"surveyor\", \"rank\": 1}]": "entry 1 has unknown key \"rank\"",
		"[{\"place\": 1, \"role\": \"surveyor\"}, {\"place\": 1, \"role\": \"surveyor\"}]": "entry 2: key \"place\" is 1, must be more",
		"[{\"place\": 1, \"role\": \"surveyor\"}, {\"place\": 0, \"role\": \"surveyor\"}]": "entry 2: key \"place\" is 0, must be more",
		"[{\"place\": 3, \"role\": \"surveyor\"}]": "entry 1: key \"place\" is 3, but there are only 3 places",
	}
	for list: String in cases:
		var profile: Profile = Profile.parse_json(HEAD % [Profile.VERSION, "", ", \"empty_places\": " + list])
		if not profile.error.contains(cases[list]):
			return "%s: \"%s\"" % [list, profile.error]
		if not profile.crew.is_empty() or not profile.empty_places.is_empty():
			return "%s left data in the rejected profile" % list
	# The one who brought a story has no place, so with them there is one fewer.
	var guest: Profile = Profile.parse_json(HEAD % [
		Profile.VERSION, ", \"story\": \"\"", ", \"empty_places\": [{\"place\": 2, \"role\": \"surveyor\"}]"])
	return "" if guest.error.contains("only 2 places") else "a guest has a place: \"%s\"" % guest.error


func test_a_wrong_story_is_refused_naming_the_miner() -> String:
	var cases: Dictionary[String, String] = {
		"3": "must be a string", "null": "must be a string", "\"%s\"" % "a".repeat(121): "at most 120",
		"\"One.\\nTwo.\"": "character 10"}
	for story: String in cases:
		var profile: Profile = Profile.parse_json(HEAD % [Profile.VERSION, ", \"story\": " + story, ""])
		if not profile.error.contains("crew entry 2 (\"crew-2\"): key \"story\"") or not profile.error.contains(cases[story]):
			return "%s: \"%s\"" % [story, profile.error]
	return ""
