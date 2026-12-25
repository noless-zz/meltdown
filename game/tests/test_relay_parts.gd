extends RefCounted

## Packets too large for the room-code server cross it as parts (#3047, MP-4,
## MP-1, MP-8): the launch carries every player's fitted ship, so two players in
## the shipped, armed ship already made it larger than the server passes, and a
## player who joined by code never reached level 1. `RelayFrames.parts` splits
## such a packet and `RelayAssembler` joins it again; a small one goes whole as
## before; a lost or stray part throws the packet away and says why; and a team
## of two, three or four in the armed ship, one of them by code, all reach
## level 1 through a room server on 127.0.0.1.

const SHIP_PATH: String = "res://data/ships/default_ship.json"
const WEAPON_DIR: String = "res://data/weapons/"
const RUN_SEED: int = 3047


func test_a_large_packet_goes_as_parts_that_each_pass_the_server_and_join_again() -> String:
	var packet: PackedByteArray = PackedByteArray()
	for i: int in 5000:
		packet.append(i % 251)
	var sent: Array[PackedByteArray] = RelayFrames.parts(1, 0, packet)
	if sent.size() < 5:
		return "5000 bytes went as %d packets" % sent.size()
	for part: PackedByteArray in sent:
		if part.size() > RoomRelay.MAX_PACKET_BYTES:
			return "a part of %d bytes is more than the server passes" % part.size()
	var assembler: RelayAssembler = RelayAssembler.new()
	for index: int in sent.size() - 1:
		if not assembler.take(sent[index]).is_empty():
			return "part %d gave a packet before the last part" % index
	var whole: Dictionary = assembler.take(sent[-1])
	if whole.get("packet") != packet or whole.get("phase") != 1 or whole.get("channel") != 0:
		return "the parts joined to %d bytes, phase %s, channel %s" % [(whole.get("packet", PackedByteArray()) as PackedByteArray).size(),
			whole.get("phase"), whole.get("channel")]
	var small: PackedByteArray = PackedByteArray([1, 2, 3])
	var once: Array[PackedByteArray] = RelayFrames.parts(0, NetVoice.CHANNEL, small)
	var as_before: Array[PackedByteArray] = [RelayFrames.wrap(0, NetVoice.CHANNEL, small)]
	if once != as_before:
		return "a small packet did not go whole as before"
	var voice: Dictionary = assembler.take(once[0])
	return "" if voice.get("packet") == small and voice.get("channel") == NetVoice.CHANNEL else "a whole packet came out as %s" % voice


func test_a_lost_or_stray_part_throws_the_packet_away_and_says_why() -> String:
	var packet: PackedByteArray = PackedByteArray()
	packet.resize(3000)
	var sent: Array[PackedByteArray] = RelayFrames.parts(0, 0, packet)
	var assembler: RelayAssembler = RelayAssembler.new()
	assembler.take(sent[0])
	var gap: Dictionary = assembler.take(sent[2])  # Part 2 was dropped by the server.
	if not gap.has("error") or assembler.error == "":
		return "a missing part was not noticed: %s" % gap
	if not assembler.take(sent[1]).has("error"):
		return "a stray part after the packet was thrown away joined something"
	for index: int in sent.size():
		var got: Dictionary = assembler.take(sent[index])
		if index == sent.size() - 1 and got.get("packet") != packet:
			return "the next whole packet did not join after a broken one"
	var huge: PackedByteArray = sent[0].duplicate()
	huge.encode_u16(4, 65535)  # A count that would hold far more than any game packet.
	var greedy: RelayAssembler = RelayAssembler.new()
	var part: PackedByteArray = sent[1].duplicate()
	part.encode_u16(4, 65535)
	greedy.take(huge)
	for index: int in range(1, 2000):
		part.encode_u16(2, index)
		if greedy.take(part).has("error"):
			return ""
	return "a sender could make the assembler hold more than %d bytes" % RelayAssembler.MOST_BYTES


func test_two_three_and_four_players_in_the_armed_ship_reach_level_1_with_one_by_code() -> String:
	var ship: String = armed_ship()
	for players: int in [2, 3, 4]:
		var team: CoopCodeTeam = CoopCodeTeam.new()
		team.by_code = [players - 1]
		team.ship_text = ship
		var problem: String = team.start(players, RUN_SEED)
		team.stop()
		if problem != "":
			return "%d players: %s" % [players, problem]
	return ""


## The shipped ship with its own weapons, as the lobby sends it.
static func armed_ship() -> String:
	var tuning: ShipTuning = ShipTuning.parse_json(FileAccess.get_file_as_string(SHIP_PATH))
	var texts: Dictionary = {}
	for id: String in tuning.loadout.weapon_ids():
		texts[id] = FileAccess.get_file_as_string(WEAPON_DIR + id + ".json")
	tuning.loadout.resolve(texts)
	return ReplayShipLines.ship_text(tuning, tuning.loadout)
