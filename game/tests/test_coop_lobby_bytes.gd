extends RefCounted

## Every lobby message, byte for byte (#3080, MP-11). `WRITTEN` was printed by
## `main` before the messages were split over several files; the cards came later
## (#3292), whose base a player is in and the poses (#3296), the gathering (#3295) the deals (#3335), and their words and RENEW last (#3336). Whoever changes a layout on purpose raises `CoopLobbyMessages.VERSION`
## and writes its line anew.

## The second byte is the lobby's version, 10 when these were written; the tests
## put today's there, so raising it for another message does not touch these.
const WRITTEN: Dictionary[String, String] = {
	"join": "010a04d798d79c0900000074756e696e67207b7d",
	"ready": "020a01",
	"not ready": "020a00",
	"state": "030a030102050201010101034e6f610a70756c73652c7261696c0300020104d798d79c00",
	"refused": "040a040066756c6c",
	"launch": "050afeffffffffffffffcb04fb711f01000005010102000464656570020900000074756e696e67207b7d010000007822c803",
	"first launch": "050a0100000000000000020000000000000000000000010100000061000001",
	"shaft": "060a020464656570",
	"results": "070a63000000000000000200010201030204636f696c701101000b73637261705f706c617465030000000100010100",
	"where": "080a0300286bee",
	"run at": "090a02fbffffffffffffff22c8030004646565700477696465",
	"card": "0a0b030300010002",
	"no card": "0a0b000000",
	"pose": "0b0c0201ffffe803fa0030f8fffdf7dfd4fe70fe0cfefefff75f000000000000fffdf7df",
	"gather": "0c0e010000",
	"no launch": "0c0e0003006e6f74",
	"no game": "0c140203006e6f74",
	"deal open": "0d10000000000003",
	"deal side": "0d10010201000002050000000104636f696c701101000106726967676572020848692e205965732e",
	"deal empty side": "0d10010100000001010000000000",
	"deal mark": "0d1002020100000500000000286bee04",
	"deal close": "0d10030201000005",
	"deal word": "0d110402010000030102000000286bee0002ffffff7f07000000",
	"renew": "0e110100000078020005ff",
}


func test_every_message_has_the_bytes_it_had_before_the_split() -> String:
	var messages: Dictionary[String, PackedByteArray] = _messages()
	if messages.size() != WRITTEN.size():
		return "%d messages are built, %d are written down" % [messages.size(), WRITTEN.size()]
	for name: String in WRITTEN:
		if messages[name] != _written(name):
			return "%s is %s, not %s" % [name, messages[name].hex_encode(), _written(name).hex_encode()]
	return ""


func test_every_message_type_is_written_down() -> String:
	var types: Dictionary[int, bool] = {}
	for name: String in WRITTEN:
		types[_written(name)[0]] = true
	for type: int in range(CoopLobbyMessages.JOIN, CoopLobbyMessages.RENEW + 1):
		if not types.has(type):
			return "no bytes of message type %d are written down" % type
	return ""


func test_the_written_bytes_are_read_back_whole() -> String:
	for name: String in WRITTEN:
		var message: Dictionary = CoopLobbyMessages.decode(_written(name))
		if message.has("error"):
			return "%s was refused: %s" % [name, message["error"]]
		if _encoded_again(message) != _written(name):
			return "%s was read as %s" % [name, message]
	return ""


func test_a_message_cut_anywhere_or_too_long_is_refused() -> String:
	for name: String in WRITTEN:
		var bytes: PackedByteArray = _written(name)
		for size: int in bytes.size():
			if not CoopLobbyMessages.decode(bytes.slice(0, size)).has("error"):
				return "%s was read from its first %d of %d bytes" % [name, size, bytes.size()]
		if not CoopLobbyMessages.decode(bytes + PackedByteArray([0])).has("error"):
			return "%s was read with a byte left over" % name
	return ""


func _written(name: String) -> PackedByteArray:
	var bytes: PackedByteArray = WRITTEN[name].hex_decode()
	bytes[1] = CoopLobbyMessages.VERSION
	return bytes


## The messages `WRITTEN` holds, built by today's code.
func _messages() -> Dictionary[String, PackedByteArray]:
	var first: CoopLobbyPlayer = CoopLobbyPlayer.new(1, "Noa", true)
	first.guns = "pulse,rail"
	var second: CoopLobbyPlayer = CoopLobbyPlayer.new(3, "טל", false)
	second.link = CoopLobbyPlayer.LINK_SLOW
	second.base = 1
	var players: Array[CoopLobbyPlayer] = [first, second]
	var launch: CoopLaunch = CoopLaunch.new(-2, 1234567890123, ["tuning {}", "x"], 5, true)
	launch.game_port = 51234
	launch.seat_phase = 3
	launch.start_index = 1
	launch.start_shafts = ["", "deep"]
	var results: CoopResults = CoopResults.new(99)
	results.record_escape(0, {"scrap_plate": 3, "coil": 70000}, 1, [1, 3])
	results.record_escape(1, {}, 0, [1])
	var gather: CoopLobbyGather = CoopLobbyGather.new()
	gather.turn(true, "not")
	var called_off: CoopLobbyGather = CoopLobbyGather.new()
	called_off.turn(false, "not")
	var side: CoopLobbyDealSide = CoopLobbyDealSide.of({"coil": 70000}, [{"role": "rigger", "rank": 2, "story": "Hi. Yes."}])
	return {
		"deal open": CoopLobbyDealMessages.encode_open(0, 3),
		"deal side": CoopLobbyDealMessages.encode_side(258, 2, 5, side),
		"deal empty side": CoopLobbyDealMessages.encode_side(1, 1, 1, CoopLobbyDealSide.new()),
		"deal mark": CoopLobbyDealMessages.encode_mark(258, 5, 4000000000, CoopLobbyDealMessages.HELD),
		"deal close": CoopLobbyDealMessages.encode_close(258, CoopLobbyDeal.LEAVING),
		"deal word": CoopLobbyDealPost.encode(258, 3, CoopLobbyDealPost.STATE, 2, 15625000, [2147483647, 7]),
		"renew": CoopLobbyMessages.encode_renew("x", PackedByteArray([5, 255])),
		"gather": gather.message(),
		"no launch": called_off.message(),
		"no game": CoopLobbyGather.encode(CoopLobbyGather.HOME, "not"),
		"join": CoopLobbyMessages.encode_join("טל", "tuning {}"),
		"ready": CoopLobbyMessages.encode_ready(true),
		"not ready": CoopLobbyMessages.encode_ready(false),
		"state": CoopLobbyMessages.encode_state(players, 3, true, 2, 5),
		"refused": CoopLobbyMessages.encode_refused("full"),
		"launch": CoopRunMessages.encode_launch(launch),
		"first launch": CoopRunMessages.encode_launch(CoopLaunch.new(1, 2, ["a"])),
		"shaft": CoopRunMessages.encode_shaft(2, "deep"),
		"results": CoopRunMessages.encode_results(results),
		"where": CoopRunDoorMessages.encode_where(3, 4000000000),
		"run at": CoopRunDoorMessages.encode_run_at(2, ["", "deep", "wide"], -5, 51234),
		"card": CoopLobbyMessages.encode_card(3, PackedByteArray([1, 0, 2])),
		"no card": CoopLobbyMessages.encode_card(0, PackedByteArray()),
		"pose": CoopLobbyPoseMessages.encode(2, 1, -1, CoopLobbyPose.of(Transform3D(Basis(), Vector3(1.0, 0.25, -2.0)),
			Transform3D(Basis(Vector3.UP, PI * 0.5), Vector3(-0.3, -0.4, -0.5)), Transform3D())),
	}


## The bytes of a decoded `message`, so a field read wrongly shows.
func _encoded_again(message: Dictionary) -> PackedByteArray:
	match int(message["type"]):
		CoopLobbyMessages.JOIN:
			return CoopLobbyMessages.encode_join(message["name"], message["ship"])
		CoopLobbyMessages.READY:
			return CoopLobbyMessages.encode_ready(message["ready"])
		CoopLobbyMessages.STATE:
			return CoopLobbyMessages.encode_state(message["players"], message["your_id"], message["friendly_fire"],
				message["kept_level"], message["kept_levels"])
		CoopLobbyMessages.REFUSED:
			return CoopLobbyMessages.encode_refused(message["reason"])
		CoopLobbyMessages.LAUNCH:
			return CoopRunMessages.encode_launch(message["launch"])
		CoopLobbyMessages.SHAFT:
			return CoopRunMessages.encode_shaft(message["level_index"], message["kind"])
		CoopLobbyMessages.RESULTS:
			return CoopRunMessages.encode_results(message["results"])
		CoopLobbyMessages.WHERE:
			return CoopRunDoorMessages.encode_where(message["ship"], message["token"])
		CoopLobbyMessages.RUN_AT:
			return CoopRunDoorMessages.encode_run_at(message["level_index"], message["shafts"], message["level_seed"],
				message["port"])
		CoopLobbyMessages.CARD:
			return CoopLobbyMessages.encode_card(message["id"], message["card"])
		CoopLobbyMessages.POSE:
			return CoopLobbyPoseMessages.encode(message["id"], message["base"], message["number"], message["pose"])
		CoopLobbyMessages.RENEW:
			return CoopLobbyMessages.encode_renew(message["ship"], message["card"])
		CoopLobbyMessages.DEAL:
			return _deal_again(message)
		CoopLobbyMessages.GATHER:
			var gather: CoopLobbyGather = CoopLobbyGather.new()
			gather.turn(message["on"], message["reason"])
			if message["home"]:
				return CoopLobbyGather.encode(CoopLobbyGather.HOME, gather.refusal)
			return gather.message()
	return PackedByteArray()


static func _deal_again(message: Dictionary) -> PackedByteArray:
	var number: int = message["number"]
	match int(message["what"]):
		CoopLobbyDealMessages.OPEN:
			return CoopLobbyDealMessages.encode_open(number, message["id"])
		CoopLobbyDealMessages.SIDE:
			return CoopLobbyDealMessages.encode_side(number, message["id"], message["change"], message["side"])
		CoopLobbyDealMessages.MARK:
			return CoopLobbyDealMessages.encode_mark(number, message["own_change"], message["other_change"], message["marks"])
		CoopLobbyDealMessages.WORD:
			return CoopLobbyDealPost.encode_again(message, message["id"])
	return CoopLobbyDealMessages.encode_close(number, message["reason"])
