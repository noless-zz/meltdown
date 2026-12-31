class_name CoopLobbyDealSide
extends RefCounted

## What one pilot puts on the list of a deal at the transfer terminal (#3335,
## COOP-8, decision record 0031): counts of components, and miners by role and
## rank with their stories. Either may be empty.
##
## The lobby only carries it. Whether a component or role exists, and whether the
## pilot has it, is known in `meta/` (`DealSteps`), which this layer may not use.
## So `problem` asks only what every headset can ask of bytes from another one:
## that it is well formed and not too large.
##
## As bytes: how many kinds of component u8, each id length u8, id, count u32; how
## many miners u8, each role length u8, role, rank u8, story length u8, story. All
## text is plain ASCII. The longest list of 50 miners is 8 KB at most.

const FILE: String = "res://data/coop/deal.json"
const KEY: String = "most_miners"
## Used when the file is rejected, so a bad file never stops a lobby.
const DEFAULT_MOST_MINERS: int = 50
## What the count's one byte holds.
const LIMIT: int = 255
const ROLE: String = "role"
const RANK: String = "rank"
const STORY: String = "story"
const MOST_KINDS: int = 16
const MOST_OF_A_KIND: int = 1000000
const ID_MAX_BYTES: int = 32
## `CrewStories.TEXT_MAX_LENGTH`; a test holds the two together.
const STORY_MAX_BYTES: int = 120

static var _most_miners: int = 0

## Component id to a count of at least 1.
var components: Dictionary[String, int] = {}
## Each `{"role": String, "rank": int, "story": String}`.
var miners: Array[Dictionary] = []


static func of(counts: Dictionary[String, int], crew: Array[Dictionary] = []) -> CoopLobbyDealSide:
	var side: CoopLobbyDealSide = CoopLobbyDealSide.new()
	side.components = counts.duplicate()
	side.miners = crew.duplicate(true)
	return side


## The most miners one side of a list may have, from `FILE`.
static func most_miners() -> int:
	if _most_miners == 0:
		_most_miners = parse(FileAccess.get_file_as_string(FILE))
		if _most_miners < 1:
			push_warning("%s needs \"%s\" alone, a whole number from 1 to %d; using %d" % [
				FILE, KEY, LIMIT, DEFAULT_MOST_MINERS])
			_most_miners = DEFAULT_MOST_MINERS
	return _most_miners


## The number in `text`, or -1 when it is not exactly one valid `most_miners`.
static func parse(text: String) -> int:
	var json: JSON = JSON.new()
	if json.parse(text) != OK or typeof(json.data) != TYPE_DICTIONARY:
		return -1
	var data: Dictionary = json.data
	var value: Variant = data.get(KEY)
	# A bool must not pass as 1.
	if data.size() != 1 or (typeof(value) != TYPE_FLOAT and typeof(value) != TYPE_INT):
		return -1
	var most: float = value
	return int(most) if most >= 1.0 and most <= LIMIT and most == floorf(most) else -1


func copy() -> CoopLobbyDealSide:
	return of(components, miners)


func is_empty() -> bool:
	return components.is_empty() and miners.is_empty()


func same_as(other: CoopLobbyDealSide) -> bool:
	return components == other.components and miners == other.miners


## Why this cannot be a side of a list; "" when it can.
func problem() -> String:
	if miners.size() > most_miners():
		return "%d miners on one side, %d at most" % [miners.size(), most_miners()]
	if components.size() > MOST_KINDS:
		return "%d kinds of component, %d at most" % [components.size(), MOST_KINDS]
	for id: String in components:
		if not _is_name(id):
			return "a component without a usable name"
		if components[id] < 1 or components[id] > MOST_OF_A_KIND:
			return "%d of \"%s\", it must be 1 to %d" % [components[id], id, MOST_OF_A_KIND]
	for miner: Dictionary in miners:
		if miner.size() != 3 or typeof(miner.get(ROLE)) != TYPE_STRING or typeof(miner.get(RANK)) != TYPE_INT \
				or typeof(miner.get(STORY)) != TYPE_STRING:
			return "a miner needs a role, a rank and a story, and nothing else"
		if not _is_name(miner[ROLE]):
			return "a miner without a usable role"
		if miner[RANK] < 1 or miner[RANK] > LIMIT:
			return "a miner of rank %d" % miner[RANK]
		if String(miner[STORY]).length() > STORY_MAX_BYTES or not _is_plain(miner[STORY]):
			return "a miner with a story that does not fit"
	return ""


## Appends this side, which `problem` found nothing wrong with.
func put(bytes: PackedByteArray) -> void:
	bytes.append(components.size())
	for id: String in components:
		CoopLobbyWire.put_text(bytes, id, 1)
		CoopLobbyWire.put_u32(bytes, components[id])
	bytes.append(miners.size())
	for miner: Dictionary in miners:
		CoopLobbyWire.put_text(bytes, miner[ROLE], 1)
		bytes.append(miner[RANK])
		CoopLobbyWire.put_text(bytes, miner[STORY], 1)


## The side at the reader's place; sets its error for one that `problem` refuses.
static func read(reader: Dictionary) -> CoopLobbyDealSide:
	var side: CoopLobbyDealSide = CoopLobbyDealSide.new()
	for _kind: int in CoopLobbyWire.read_byte(reader):
		var id: String = CoopLobbyWire.read_ascii(reader, ID_MAX_BYTES)
		var count: int = CoopLobbyWire.read_u32(reader)
		if reader["error"] == "" and side.components.has(id):
			reader["error"] = "component \"%s\" is there twice" % id
		if reader["error"] != "":
			return side
		side.components[id] = count
	for _miner: int in CoopLobbyWire.read_byte(reader):
		var miner: Dictionary = {ROLE: CoopLobbyWire.read_ascii(reader, ID_MAX_BYTES)}
		miner[RANK] = CoopLobbyWire.read_byte(reader)
		miner[STORY] = CoopLobbyWire.read_ascii(reader, STORY_MAX_BYTES)
		if reader["error"] != "":
			return side
		side.miners.append(miner)
	if reader["error"] == "":
		reader["error"] = side.problem()
	return side


static func _is_name(text: String) -> bool:
	return text != "" and text.length() <= ID_MAX_BYTES and _is_plain(text)


static func _is_plain(text: String) -> bool:
	for index: int in text.length():
		if text.unicode_at(index) < 32 or text.unicode_at(index) > 126:
			return false
	return true
