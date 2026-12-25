extends RefCounted

## The miners' stories: the shipped file, and who gets which (CRW-5, #2938).

const NameCheck := preload("res://tests/name_check.gd")
const ROLE_STORIES_MIN: int = 10


func _roles() -> CrewRoles:
	return CrewRoles.parse_json(FileAccess.get_file_as_string(CrewRoles.ROLES_FILE))


func _shipped() -> CrewStories:
	return CrewStories.shipped(_roles())


## A profile that rescued two miners on each of `levels` levels of a run.
func _crew(run_seed: int, levels: int, story_seed: int = 11) -> Profile:
	var profile: Profile = Profile.new()
	profile.story_seed = story_seed
	for level: int in levels:
		CrewRoster.add_rescued(profile, _roles(), run_seed, level, 2)
	return profile


func test_the_shipped_file_has_enough_for_every_role() -> String:
	var stories: CrewStories = _shipped()
	if stories.error != "":
		return stories.error
	if stories.texts.size() < 55 or stories.texts.size() > 65:
		return "%d stories, wanted about 60" % stories.texts.size()
	for role: String in _roles().ids:
		if stories.story_roles.count(role) < ROLE_STORIES_MIN:
			return "%s has %d stories" % [role, stories.story_roles.count(role)]
	return "" if stories.story_roles.has("") else "no story fits everyone"


func test_shipped_stories_are_short_and_all_different() -> String:
	var seen: Dictionary[String, bool] = {}
	for text: String in _shipped().texts:
		# Written out here, so loosening the limits in the code is noticed.
		if text.length() > 120 or CrewStories.sentences_in(text) < 2 or CrewStories.sentences_in(text) > 3:
			return "too long or too short: %s" % text
		var plain: String = " ".join(NameCheck.words_in(text))
		if seen.has(plain):
			return "there twice: %s" % text
		seen[plain] = true
		if NameCheck.banned_word(text) != "":
			return "\"%s\" is a name of the original games: %s" % [NameCheck.banned_word(text), text]
	return "" if seen.size() > 0 else "no stories"


func test_sentences_are_counted() -> String:
	var cases: Dictionary[String, int] = {
		"": 0, "No end mark": 0, "One. Two": 0, "One.": 1, "It was 2.5 metres.": 1, "One. Two!": 2, "One? Two. Three.": 3}
	for text: String in cases:
		if CrewStories.sentences_in(text) != cases[text]:
			return "\"%s\" has %d" % [text, CrewStories.sentences_in(text)]
	return ""


func test_a_miner_keeps_their_story_whoever_joins_later() -> String:
	var stories: CrewStories = _shipped()
	var before: Array[String] = []
	for levels: int in range(1, 60):
		var now: Array[String] = stories.of_crew(_crew(7, levels))
		if now.size() != levels * 2 or now.has(""):
			return "%d stories for %d miners" % [now.size(), levels * 2]
		if now.slice(0, before.size()) != before:
			return "a rescue on level %d changed an earlier story" % levels
		before = now
	var loaded: Profile = Profile.parse_json(_crew(7, 59).to_json())
	return "" if stories.of_crew(loaded) == before else "a saved and loaded crew has other stories"


func test_the_same_crew_hears_other_stories_under_another_seed() -> String:
	var hands: Dictionary[String, bool] = {}
	for story_seed: int in range(1, 21):
		hands[str(_shipped().of_crew(_crew(7, 5, story_seed)))] = true
	return "" if hands.size() == 20 else "20 seeds give only %d different hands" % hands.size()


func test_the_first_miner_differs_from_pilot_to_pilot() -> String:
	var stories: CrewStories = _shipped()
	var first: Dictionary[String, bool] = {}
	for i: int in 200:
		var profile: Profile = Profile.new()
		profile.story_seed = StorySeed.draw() if i >= 100 else i + 1
		profile.crew = [{Profile.CREW_ID: "crew-1", Profile.CREW_ROLE: "surveyor", Profile.CREW_RANK: 1}]
		first[stories.of_crew(profile)[0]] = true
	return "" if first.size() >= 15 else "200 pilots' first miners tell only %d stories" % first.size()


func test_only_the_seed_the_place_and_the_role_choose_the_story() -> String:
	var profile: Profile = _crew(7, 5)
	var before: Array[String] = _shipped().of_crew(profile)
	for member: Dictionary in profile.crew:
		member[Profile.CREW_ID] = "other-%s" % member[Profile.CREW_ID]
		member[Profile.CREW_RANK] = 3
	profile.bank({"ore": 5})
	profile.stats.runs_won += 1
	return "" if _shipped().of_crew(profile) == before else "a miner's id, a rank or a run changed a story"


func test_a_role_shares_no_story_while_it_has_unused_ones() -> String:
	var stories: CrewStories = _shipped()
	for run_seed: int in 10:
		var profile: Profile = _crew(run_seed, 100)
		var given: Array[String] = stories.of_crew(profile)
		for role: String in _roles().ids:
			var fits: int = stories.story_roles.count(role) + stories.story_roles.count("")
			var told: Dictionary[String, int] = {}
			var miners: int = 0
			for i: int in given.size():
				if profile.crew[i][Profile.CREW_ROLE] != role:
					continue
				var story_role: String = stories.story_roles[stories.texts.find(given[i])]
				if story_role != "" and story_role != role:
					return "a %s has a story of a %s" % [role, story_role]
				# Round after round: no story comes again before all that fit were told.
				@warning_ignore("integer_division")
				var round_number: int = miners / fits
				if told.get(given[i], 0) != round_number:
					return "seed %d: %s miner %d repeats a story" % [run_seed, role, miners + 1]
				told[given[i]] = round_number + 1
				miners += 1
			if miners <= fits:
				return "seed %d has only %d of %s, too few to test" % [run_seed, miners, role]
	return ""


func test_nothing_is_written_to_the_profile() -> String:
	var profile: Profile = _crew(3, 20)
	var before: String = profile.to_json()
	_shipped().of_crew(profile)
	return "" if profile.to_json() == before else "the profile changed"


func test_a_broken_file_is_refused_with_the_reason() -> String:
	var good: String = "{\"text\": \"One. Two.\"}"
	var cases: Dictionary[String, String] = {
		"": "invalid JSON",
		"[]": "top level",
		"{}": "\"stories\"",
		"{\"stories\": []}": "non-empty",
		"{\"stories\": [%s], \"more\": 1}" % good: "unknown key \"more\"",
		"{\"stories\": [%s, 4]}" % good: "story 2: must be a JSON object",
		"{\"stories\": [{\"role\": \"surveyor\"}]}": "story 1: key \"text\" must be a string",
		"{\"stories\": [{\"text\": \"One. Two.\", \"name\": \"x\"}]}": "unknown key \"name\"",
		"{\"stories\": [{\"text\": \"One. Two.\", \"role\": \"cook\"}]}": "\"cook\", not a crew role",
		"{\"stories\": [{\"text\": \"One. Two.\", \"role\": 3}]}": "not a crew role",
		"{\"stories\": [{\"text\": \"One. Two. \"}]}": "ends with a space",
		"{\"stories\": [{\"text\": \"Only one.\"}]}": "1 whole sentences",
		"{\"stories\": [{\"text\": \"A. B. C. D.\"}]}": "4 whole sentences",
		"{\"stories\": [{\"text\": \"One. %s.\"}]}" % "a".repeat(120): "at most 120",
		"{\"stories\": [%s, %s]}" % [good, good]: "story 2: key \"text\" repeats story 1",
	}
	var profile: Profile = _crew(1, 1)
	for text: String in cases:
		var stories: CrewStories = CrewStories.parse_json(text, _roles())
		if not stories.error.contains(cases[text]):
			return "%s gave \"%s\"" % [text, stories.error]
		if not stories.texts.is_empty() or stories.of_crew(profile) != ["", ""]:
			return "%s still gives stories" % text
	for roles: CrewRoles in [null, CrewRoles.parse_json("{}")]:
		if CrewStories.shipped(roles).error == "":
			return "accepted without crew roles"
	return ""


func test_a_miner_no_story_fits_has_none() -> String:
	var only: CrewStories = CrewStories.parse_json(
		"{\"stories\": [{\"text\": \"One. Two.\", \"role\": \"surveyor\"}]}", _roles())
	var profile: Profile = Profile.new()
	if only.of_crew(null) != [] or only.of_crew(profile) != []:
		return "stories without a crew"
	profile.crew = [{"id": "crew-1", "role": "reactor_hand"}, {"id": "crew-2", "role": "surveyor"}]
	return "" if only.of_crew(profile) == ["", "One. Two."] else str(only.of_crew(profile))
