class_name CrewStories
extends RefCounted

## The short stories rescued miners tell at the base (CRW-5, #2938). They are
## written ahead of time and are data (ARC-4); this class reads them and says
## which miner has which. It writes nothing to the profile and nothing in play
## asks for it.
##
## A miner's story comes from the profile's `story_seed` and their place in the
## crew (#3003), so two pilots' first miners differ. Crew only ever joins at the
## end, so a later rescue never changes an earlier story. Neither does a miner who
## goes to another pilot: their place stays, empty (`CrewPlaces`, #3333). One who
## came from another pilot brought their story and has no place here.

const STORIES_FILE: String = "res://data/crew/stories.json"
const FILE_KEYS: Array[String] = ["stories"]
const TEXT: String = "text"
## The crew role a story fits; left out when it fits everyone.
const ROLE: String = "role"
const STORY_KEYS: Array[String] = [TEXT, ROLE]
## What a small sign can hold.
const TEXT_MAX_LENGTH: int = 120
const SENTENCES_MIN: int = 2
const SENTENCES_MAX: int = 3
const SENTENCE_ENDS: String = ".!?"
## Mixed into the seed, so it shares no random stream with another system.
const SEED_SALT: String = "crew_stories"
## How many stories, from the top of the file, a base card names by number. Every
## build that reads the same `BaseCardBytes.VERSION` has these, word for word and in
## this order: a new story goes below them, and to change, move or remove one, or to
## name more, the version goes up. A test holds on to it.
const NAMED: int = 60

static var _named: Array[String] = []

## Every story's words, in file order.
var texts: Array[String] = []
## Role of each story in `texts`, "" for one that fits everyone.
var story_roles: Array[String] = []
## Set by `parse_json` when the text was rejected; empty otherwise.
var error: String = ""


## The stories of `STORIES_FILE`, for the roles in `roles`.
static func shipped(roles: CrewRoles) -> CrewStories:
	return parse_json(FileAccess.get_file_as_string(STORIES_FILE), roles)


## The words of the first `NAMED` stories of `STORIES_FILE`, by number, read once;
## none when the file is broken.
static func named() -> Array[String]:
	if _named.is_empty():
		var file: CrewStories = shipped(CrewRoles.parse_json(FileAccess.get_file_as_string(CrewRoles.ROLES_FILE)))
		_named = file.texts.slice(0, NAMED)
		_named.make_read_only()
	return _named


## Parses the text of the stories file. On failure `error` names the story and
## what is wrong, and no story is kept: miners then have none.
static func parse_json(text: String, roles: CrewRoles) -> CrewStories:
	if roles == null or roles.error != "":
		return _failed("no crew roles to match stories with")
	var json: JSON = JSON.new()
	if json.parse(text) != OK:
		return _failed("invalid JSON at line %d: %s" % [json.get_error_line(), json.get_error_message()])
	if typeof(json.data) != TYPE_DICTIONARY:
		return _failed("top level must be a JSON object")
	var data: Dictionary = json.data
	for key: Variant in data:
		if not FILE_KEYS.has(str(key)):
			return _failed("unknown key \"%s\"" % str(key))
	if typeof(data.get("stories")) != TYPE_ARRAY or (data["stories"] as Array).is_empty():
		return _failed("key \"stories\" must be a non-empty array")
	var stories: CrewStories = CrewStories.new()
	for entry: Variant in data["stories"]:
		var message: String = stories._add(entry, roles)
		if message != "":
			return _failed("story %d: %s" % [stories.texts.size() + 1, message])
	return stories


## Each miner's story, in the order of `profile.crew`; "" for a miner no story
## fits, and for all but those who brought one when the file was refused.
##
## A miner gets one of the stories told least by their role so far, so none
## comes twice in a role before all that fit it are used. Among those, one told
## least by the whole crew goes first, so roles rarely share one either.
func of_crew(profile: Profile) -> Array[String]:
	if profile == null:
		return []
	return of_roles(profile.story_seed, CrewRoster.roles_of(profile), CrewRoster.brought_of(profile), profile.empty_places)


## The same from only what decides a story, which is all a visitor's headset has
## (`BaseCard`, #3291): the profile's seed, each miner's role in crew order, the
## stories brought along by place in that order, and the empty places.
func of_roles(story_seed: int, roles: Array[String], brought: Dictionary[int, String],
		empty_places: Array[Dictionary]) -> Array[String]:
	var own: Array[String] = []
	for i: int in roles.size():
		if not brought.has(i):
			own.append(roles[i])
	var by_place: Array[String] = _by_place(story_seed, CrewPlaces.all_roles(own, empty_places))
	var places: Array[int] = CrewPlaces.of_own(own.size(), empty_places)
	var given: Array[String] = []
	var next_own: int = 0
	for i: int in roles.size():
		if brought.has(i):
			given.append(brought[i])
		else:
			given.append(by_place[places[next_own]])
			next_own += 1
	return given


## Why `text` cannot be a story on a sign; "" when it can. Plain ASCII only, so
## that a base card carries every story in as many bytes as it has characters.
static func unfit(text: String) -> String:
	if text.length() > TEXT_MAX_LENGTH:
		return "has %d characters, at most %d fit" % [text.length(), TEXT_MAX_LENGTH]
	# Without a walk for one that fits, as a deal and a card ask this of many miners.
	if text.to_utf8_buffer().size() == text.length() and text.strip_escapes() == text and not text.contains("\u007f"):
		return ""
	for i: int in text.length():
		if text.unicode_at(i) < 32 or text.unicode_at(i) > 126:
			return "has a character %d, only plain ASCII fits" % text.unicode_at(i)
	return ""


## The story of each place, whether its miner, whose role is in `roles`, is still
## there or not.
func _by_place(story_seed: int, roles: Array[String]) -> Array[String]:
	var given: Array[String] = []
	var fitting: Dictionary[String, Array] = {}
	var told_by_role: Dictionary[String, PackedInt32Array] = {}
	var told: PackedInt32Array = PackedInt32Array()
	told.resize(texts.size())
	for place: int in roles.size():
		var role: String = roles[place]
		var miner_seed: int = hash([SEED_SALT, story_seed, place])
		if not fitting.has(role):
			fitting[role] = _fitting(role)
			var none_told: PackedInt32Array = PackedInt32Array()
			none_told.resize(texts.size())
			told_by_role[role] = none_told
		var least: Array[int] = _least_told(_least_told(fitting[role], told_by_role[role]), told)
		if least.is_empty():
			given.append("")
			continue
		var story: int = least[miner_seed % least.size()]
		told_by_role[role][story] += 1
		told[story] += 1
		given.append(texts[story])
	return given


## How many sentences `text` has: an end mark counts before a space or at the
## very end, so "2.5" is not two. 0 when the last sentence has no end mark.
static func sentences_in(text: String) -> int:
	if text == "" or not SENTENCE_ENDS.contains(text[-1]):
		return 0
	var found: int = 1
	for i: int in text.length() - 1:
		if SENTENCE_ENDS.contains(text[i]) and text[i + 1] == " ":
			found += 1
	return found


## Indexes of the stories a miner of `role` can have.
func _fitting(role: String) -> Array[int]:
	var found: Array[int] = []
	for i: int in texts.size():
		if story_roles[i] == "" or story_roles[i] == role:
			found.append(i)
	return found


## Those of `among` with the lowest count in `counts`, in the same order.
static func _least_told(among: Array[int], counts: PackedInt32Array) -> Array[int]:
	var least: Array[int] = []
	var lowest: int = 0
	for story: int in among:
		if least.is_empty() or counts[story] < lowest:
			lowest = counts[story]
			least = [story]
		elif counts[story] == lowest:
			least.append(story)
	return least


func _add(entry: Variant, roles: CrewRoles) -> String:
	if typeof(entry) != TYPE_DICTIONARY:
		return "must be a JSON object"
	var story: Dictionary = entry
	for key: Variant in story:
		if not STORY_KEYS.has(str(key)):
			return "unknown key \"%s\"" % str(key)
	if typeof(story.get(TEXT)) != TYPE_STRING:
		return "key \"%s\" must be a string" % TEXT
	var text: String = story[TEXT]
	if text != text.strip_edges():
		return "key \"%s\" starts or ends with a space" % TEXT
	if unfit(text) != "":
		return "key \"%s\" %s" % [TEXT, unfit(text)]
	var sentences: int = sentences_in(text)
	if sentences < SENTENCES_MIN or sentences > SENTENCES_MAX:
		return "key \"%s\" has %d whole sentences, must be %d to %d" % [TEXT, sentences, SENTENCES_MIN, SENTENCES_MAX]
	if texts.has(text):
		return "key \"%s\" repeats story %d" % [TEXT, texts.find(text) + 1]
	var role: String = ""
	if story.has(ROLE):
		if typeof(story[ROLE]) != TYPE_STRING or not roles.has_role(String(story[ROLE])):
			return "key \"%s\" is \"%s\", not a crew role" % [ROLE, str(story[ROLE])]
		role = story[ROLE]
	texts.append(text)
	story_roles.append(role)
	return ""


static func _failed(message: String) -> CrewStories:
	var stories: CrewStories = CrewStories.new()
	stories.error = message
	return stories
