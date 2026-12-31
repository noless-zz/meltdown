extends RefCounted

## One side of a list as bytes (#3335, COOP-8, ARC-4), and the texts of every lobby
## message: what does not fit is refused with a reason.

const MINER: Dictionary = {"role": "rigger", "rank": 2, "story": "I dug. Then I ran."}


func test_a_side_comes_back_as_it_was() -> String:
	var full: CoopLobbyDealSide = CoopLobbyDealSide.of({"coil": 1, "salts": CoopLobbyDealSide.MOST_OF_A_KIND})
	for _miner: int in CoopLobbyDealSide.most_miners():
		full.miners.append(MINER.duplicate())
	for side: CoopLobbyDealSide in [CoopLobbyDealSide.new(), CoopLobbyDealSide.of({"coil": 7}), full]:
		var reader: Dictionary = _reader(side)
		var back: CoopLobbyDealSide = CoopLobbyDealSide.read(reader)
		if reader["error"] != "" or reader["at"] != (reader["bytes"] as PackedByteArray).size() or not back.same_as(side):
			return "%d miners came back as %d: %s" % [side.miners.size(), back.miners.size(), reader["error"]]
	return ""


func test_a_side_that_cannot_be_is_refused_here_and_as_bytes() -> String:
	var most: int = CoopLobbyDealSide.most_miners()
	var crowd: Array[Dictionary] = []
	crowd.resize(most + 1)
	crowd.fill(MINER)
	var kinds: Dictionary[String, int] = {}
	for kind: int in CoopLobbyDealSide.MOST_KINDS + 1:
		kinds["kind %d" % kind] = 1
	var bad: Dictionary[String, CoopLobbyDealSide] = {
		"one miner too many": CoopLobbyDealSide.of({}, crowd),
		"too many kinds": CoopLobbyDealSide.of(kinds),
		"none of a kind": CoopLobbyDealSide.of({"coil": 0}),
		"too many of a kind": CoopLobbyDealSide.of({"coil": CoopLobbyDealSide.MOST_OF_A_KIND + 1}),
		"no name": CoopLobbyDealSide.of({"": 1}),
		"a long name": CoopLobbyDealSide.of({"x".repeat(CoopLobbyDealSide.ID_MAX_BYTES + 1): 1}),
		"a name in Hebrew": CoopLobbyDealSide.of({"טל": 1}),
		"no role": CoopLobbyDealSide.of({}, [_miner("role", "")]),
		"no rank": CoopLobbyDealSide.of({}, [_miner("rank", 0)]),
		"a long story": CoopLobbyDealSide.of({}, [_miner("story", "x".repeat(CoopLobbyDealSide.STORY_MAX_BYTES + 1))]),
		"a story with a line break": CoopLobbyDealSide.of({}, [_miner("story", "a\nb")]),
	}
	for name: String in bad:
		if bad[name].problem() == "":
			return "%s has no problem" % name
		var reader: Dictionary = _reader(bad[name])
		CoopLobbyDealSide.read(reader)
		if reader["error"] == "":
			return "%s was read" % name
	for miner: Dictionary in [{"role": "a", "rank": 1}, _miner("rank", "2"), _miner("extra", 1), _miner("story", 5)]:
		if CoopLobbyDealSide.of({}, [miner]).problem() == "":
			return "miner %s has no problem" % miner
	return ""


func test_a_component_named_twice_is_refused() -> String:
	var bytes: PackedByteArray = PackedByteArray([2])
	for _time: int in 2:
		CoopLobbyWire.put_text(bytes, "coil", 1)
		CoopLobbyWire.put_u32(bytes, 1)
	bytes.append(0)
	var reader: Dictionary = {"bytes": bytes, "at": 0, "error": ""}
	CoopLobbyDealSide.read(reader)
	return "" if str(reader["error"]).contains("twice") else "it was read: '%s'" % reader["error"]


## The lobby and the save must not disagree on what a list may hold.
func test_the_limits_are_those_of_the_save() -> String:
	if CoopLobbyDealSide.STORY_MAX_BYTES != CrewStories.TEXT_MAX_LENGTH:
		return "a story has %d or %d characters" % [CoopLobbyDealSide.STORY_MAX_BYTES, CrewStories.TEXT_MAX_LENGTH]
	if CoopLobbyDealSide.MOST_OF_A_KIND != DealGoods.MOST_OF_A_KIND:
		return "a kind goes up to %d or %d" % [CoopLobbyDealSide.MOST_OF_A_KIND, DealGoods.MOST_OF_A_KIND]
	for id: String in ["scrap_alloy", "circuit_shards", "cell_salts", "core_glass"]:
		if CoopLobbyDealSide.of({id: 1}).problem() != "":
			return "%s cannot be on a list" % id
	var goods: DealGoods = DealGoods.of({"coil": 2}, [MINER])
	var side: CoopLobbyDealSide = CoopLobbyDealSide.of(goods.components, goods.miners)
	if side.problem() != "" or DealGoods.problem({"components": side.components, "miners": side.miners}) != "":
		return "goods of the save do not fit the list, or the other way round"
	return ""


func test_the_number_of_miners_is_data() -> String:
	if CoopLobbyDealSide.most_miners() != 50 \
			or CoopLobbyDealSide.parse(FileAccess.get_file_as_string(CoopLobbyDealSide.FILE)) != 50:
		return "the file does not say 50"
	if CoopLobbyDealSide.parse("{\"most_miners\": 7}") != 7:
		return "another number is not read"
	for text: String in ["", "[]", "{}", "{\"most_miners\": true}", "{\"most_miners\": 0}", "{\"most_miners\": 256}",
			"{\"most_miners\": 2.5}", "{\"most_miners\": \"9\"}", "{\"most_miners\": 9, \"x\": 1}"]:
		if CoopLobbyDealSide.parse(text) != -1:
			return "'%s' was read" % text
	return ""


## `read_text` is what keeps a wrong length harmless, in each width it has.
func test_a_text_over_its_limit_is_refused_by_the_wire() -> String:
	for width: int in [1, 2, 4]:
		for size: int in [9, 10, 11]:
			var bytes: PackedByteArray = PackedByteArray()
			CoopLobbyWire.put_text(bytes, "x".repeat(size), width)
			var reader: Dictionary = {"bytes": bytes, "at": 0, "error": ""}
			var text: String = CoopLobbyWire.read_text(reader, width, 10)
			if (reader["error"] == "") != (size <= 10) or text.length() != (size if size <= 10 else 0):
				return "%d characters of 10, with %d bytes of length: '%s', '%s'" % [size, width, text, reader["error"]]
	var long_name: String = "x".repeat(CoopLobbyMessages.MAX_NAME_BYTES + 1)
	var join: PackedByteArray = CoopLobbyMessages.encode_join(long_name, "a")
	return "" if CoopLobbyMessages.decode(join).has("error") else "a name of %d bytes was read" % long_name.length()


static func _miner(key: String, value: Variant) -> Dictionary:
	var miner: Dictionary = MINER.duplicate()
	miner[key] = value
	return miner


static func _reader(side: CoopLobbyDealSide) -> Dictionary:
	var bytes: PackedByteArray = PackedByteArray()
	side.put(bytes)
	return {"bytes": bytes, "at": 0, "error": ""}
