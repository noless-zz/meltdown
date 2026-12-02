extends RefCounted

## The NAM-3 word check, shared by every test that looks at names (#1619):
## the crew roles test and `test_name_check.gd`, which runs it over the JSON
## data and the generator's output.
##
## A name matches when one of its words is a banned word. Words split at
## anything that is not a letter and where a lower-case letter meets a capital,
## so "guide_bot", "Pyro-GX" and "PhoenixCannon" match but "Guided" (comfort
## preset 2's own name in the requirements) does not.

## Words from the original games that must never name anything (NAM-3).
const BANNED: Array[String] = ["descent", "pyro", "ptmc", "vertigo", "guide", "thief", "dravis", "samindhi", "defender", "phoenix"]


## The words of `text`, lower case, in order.
static func words_in(text: String) -> Array[String]:
	var found: Array[String] = []
	var word: String = ""
	var previous_lower: bool = false
	for index: int in text.length():
		var character: String = text[index]
		var lower: String = character.to_lower()
		var upper: String = character.to_upper()
		var is_letter: bool = lower != upper
		var is_upper: bool = is_letter and character == upper
		if not is_letter or (is_upper and previous_lower):
			if word != "":
				found.append(word)
			word = ""
		if is_letter:
			word += lower
		previous_lower = is_letter and not is_upper
	if word != "":
		found.append(word)
	return found


## The first banned word in `text`, or "" when it has none.
static func banned_word(text: String) -> String:
	for word: String in words_in(text):
		if BANNED.has(word):
			return word
	return ""


## Every string value inside `value` (a parsed JSON value), keyed by its path
## from `path`, such as "robots[2].name". Keys are settings names chosen in
## code, not names a player reads, so only the values are collected.
static func strings_in(value: Variant, path: String, into: Dictionary[String, String]) -> void:
	if value is String:
		into[path] = value
	elif value is Dictionary:
		var entries: Dictionary = value
		for key: Variant in entries:
			var child: String = str(key) if path == "" else "%s.%s" % [path, str(key)]
			strings_in(entries[key], child, into)
	elif value is Array:
		var items: Array = value
		for index: int in items.size():
			strings_in(items[index], "%s[%d]" % [path, index], into)


## Every `.json` file under `folder` and its subfolders, sorted.
static func json_files(folder: String) -> Array[String]:
	var found: Array[String] = []
	var dir: DirAccess = DirAccess.open(folder)
	if dir == null:
		return found
	var files: PackedStringArray = dir.get_files()
	files.sort()
	for file: String in files:
		if file.ends_with(".json"):
			found.append(folder.path_join(file))
	var folders: PackedStringArray = dir.get_directories()
	folders.sort()
	for sub: String in folders:
		found.append_array(json_files(folder.path_join(sub)))
	return found


## Each banned name in the JSON files under `folders`, as
## "<file>: key \"<path>\" has \"<word>\"", and each file that does not parse.
static func json_matches(folders: Array[String]) -> Array[String]:
	var problems: Array[String] = []
	for folder: String in folders:
		for file: String in json_files(folder):
			var json: JSON = JSON.new()
			if json.parse(FileAccess.get_file_as_string(file)) != OK:
				problems.append("%s: does not parse" % file)
				continue
			var strings: Dictionary[String, String] = {}
			strings_in(json.data, "", strings)
			for path: String in strings:
				var word: String = banned_word(strings[path])
				if word != "":
					problems.append("%s: key \"%s\" has \"%s\"" % [file, path, word])
	return problems
