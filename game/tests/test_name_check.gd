extends RefCounted

## NAM-3 over everything that is named (#1619): the shared word check splits
## names into words, every string in the JSON under `data/`, `xr/` and `view/`
## is free of the banned words, and so is every room and robot the generator
## places in seeds 0 to 999. A match fails naming the file, key and word.

const NameCheck := preload("res://tests/name_check.gd")
const SeedLevelCache := preload("res://tests/seed_level_cache.gd")
const FOLDERS: Array[String] = ["res://data", "res://xr", "res://view"]
const SEEDS: int = 1000


func test_names_split_into_words() -> String:
	var cases: Dictionary = {
		"guide_bot": ["guide", "bot"],
		"Pyro-GX": ["pyro", "gx"],
		"PhoenixCannon": ["phoenix", "cannon"],
		"PTMC mk2": ["ptmc", "mk"],
		"Guided": ["guided"],
		"": [],
	}
	for text: String in cases:
		var words: Array[String] = NameCheck.words_in(text)
		if str(words) != str(cases[text]):
			return "\"%s\" split into %s" % [text, str(words)]
	return ""


func test_whole_words_match_and_parts_of_words_do_not() -> String:
	for text: String in ["Guide bot", "the_defender", "VertigoSeries", "DESCENT"]:
		if NameCheck.banned_word(text) == "":
			return "\"%s\" passed" % text
	for text: String in ["Guided", "Service lift: usual robots, usual alarm, fewest rare finds", "pyrotechnic", "defenders"]:
		if NameCheck.banned_word(text) != "":
			return "\"%s\" matched \"%s\"" % [text, NameCheck.banned_word(text)]
	return ""


func test_a_match_names_the_file_key_and_word() -> String:
	var json: JSON = JSON.new()
	json.parse("{\"robots\": [{\"name\": \"Scout\"}, {\"name\": \"Pyro Hunter\"}], \"label\": \"ok\"}")
	var strings: Dictionary[String, String] = {}
	NameCheck.strings_in(json.data, "", strings)
	if strings.get("robots[1].name", "") != "Pyro Hunter" or strings.get("label", "") != "ok":
		return "paths %s" % str(strings)
	var problems: Array[String] = NameCheck.json_matches(["res://tests/fixtures/name_check"])
	var wanted: String = "res://tests/fixtures/name_check/banned_name.json: key \"parts[1].label\" has \"phoenix\""
	if problems != [wanted]:
		return "fixture gave %s" % str(problems)
	return ""


func test_the_crew_test_reads_the_shared_list() -> String:
	var crew: GDScript = load("res://tests/test_crew_roles.gd")
	if crew.get_script_constant_map().get("BANNED", []) != NameCheck.BANNED:
		return "crew test has its own list"
	return ""


func test_json_names_avoid_the_original_games() -> String:
	var files: int = 0
	for folder: String in FOLDERS:
		files += NameCheck.json_files(folder).size()
	if files < 50:
		return "only %d JSON files found" % files
	var problems: Array[String] = NameCheck.json_matches(FOLDERS)
	if not problems.is_empty():
		return "; ".join(problems)
	return ""


func test_generated_rooms_and_robots_avoid_the_original_games() -> String:
	var names: Dictionary[String, int] = {}
	for level_seed: int in SEEDS:
		for placement: ModulePlacement in SeedLevelCache.generator(level_seed).placements:
			names[placement.module_id] = level_seed
		var level: LevelDef = SeedLevelCache.level(level_seed)
		if level.robots != null:
			for spawn: RobotSpawn in level.robots.spawns:
				names[spawn.id] = level_seed
	if names.size() < 4:
		return "only %d names generated" % names.size()
	for id: String in names:
		var word: String = NameCheck.banned_word(id)
		if word != "":
			return "seed %d generated \"%s\", which has \"%s\"" % [names[id], id, word]
	return ""
