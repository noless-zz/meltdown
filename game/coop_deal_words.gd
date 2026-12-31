class_name CoopDealWords
extends RefCounted

## How an agreed deal ended, in words from data (#3336, COOP-8, ARC-4), for the
## transfer terminal to say.

const FILE: String = "res://data/coop/deal_words.json"
## Both saves have changed.
const DONE: String = "done"
## Neither has, or what was set aside is back.
const NOTHING: String = "nothing"
## A cut in the middle: this pilot's goods are set aside until the two meet again.
const WAITING: String = "waiting"
## A deal cut in an earlier lobby, now that the two have met again.
const DONE_LATER: String = "done_later"
const BACK_LATER: String = "back_later"
const ENDS: Array[String] = [DONE, NOTHING, WAITING, DONE_LATER, BACK_LATER]

static var _words: Dictionary = {}


## What to say to a pilot whose deal with the pilot called `name` ended as `end`.
static func of(end: String, name: String) -> String:
	if _words.is_empty():
		_words = parse(FileAccess.get_file_as_string(FILE))
		if _words.is_empty():
			push_warning("%s needs a text with {name} for each of %s and nothing else" % [FILE, ENDS])
			for key: String in ENDS:
				_words[key] = key + ": {name}"
	return str(_words[end]).format({"name": name})


## The words in `text`, or {} when any is missing, unknown or names nobody.
static func parse(text: String) -> Dictionary:
	var json: JSON = JSON.new()
	if json.parse(text) != OK or typeof(json.data) != TYPE_DICTIONARY:
		return {}
	var data: Dictionary = json.data
	for key: String in ENDS:
		if typeof(data.get(key)) != TYPE_STRING or not String(data[key]).contains("{name}"):
			return {}
	return data if data.size() == ENDS.size() else {}
