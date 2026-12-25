extends RefCounted

## Three players over 127.0.0.1 leave a mine one by one (#3000, COOP-4, MP-1,
## MP-2): the first one out reads that two ships are still in, then one, and
## nothing once the level has ended.

const MOST_FRAMES: int = 1200
## Frames each count must hold before the next pilot is sent out.
const HOLD_FRAMES: int = 30


func test_the_first_one_out_reads_two_then_one_then_nothing() -> String:
	var flight: CoopOutFirstFlight = CoopOutFirstFlight.new()
	var rigs: Array[Node3D] = []
	for player: int in CoopOutFirstFlight.PLAYERS:
		rigs.append(Node3D.new())
	var problem: String = flight.start()
	if problem == "":
		problem = _fly(flight, rigs)
	flight.stop()
	for rig: Node3D in rigs:
		rig.free()
	return problem


func _fly(flight: CoopOutFirstFlight, rigs: Array[Node3D]) -> String:
	# Each player's sign over the flight, every change once.
	var read: Array[Array] = [[""], [""], [""]]
	var held: int = 0
	var after: int = 0
	for frames: int in MOST_FRAMES:
		flight.frame()
		for player: int in rigs.size():
			var session: LocalSession = flight.sessions[player]
			CoopOutWiring.update_on(rigs[player], session, null, false, Transform3D.IDENTITY)
			var sign: EscapedSign = rigs[player].get_node(EscapedSign.SIGN_NAME) as EscapedSign
			var words: String = sign.text() if sign.visible else ""
			if words != "" and not flight.agreed(player).ships[session.own_ship].escaped:
				return "player %d reads \"%s\" before the agreed game has them out" % [player, words]
			if read[player][-1] != words:
				read[player].append(words)
				held = 0
		held += 1
		if held >= HOLD_FRAMES and read[0].size() in [2, 3]:
			flight.pilots[read[0].size() - 1].leaves = true
		if _ended(flight):
			after += 1
			if after > HOLD_FRAMES:
				break
	if not _ended(flight):
		return "the level never ended with everyone out; player 0 read %s" % [read[0]]
	for player: int in rigs.size():
		var client: NetClient = flight.games[player].client
		if not client.desyncs.is_empty() or client.hash_checks == 0:
			return "player %d: %d hashes compared, %s" % [player, client.hash_checks, client.desyncs]
	var two: String = "You are out\n2 ships still in the mine"
	var one: String = "You are out\n1 ship still in the mine"
	var wanted: Array[Array] = [["", two, one, ""], ["", one, ""], [""]]
	return "" if read == wanted else "the players read %s, wanted %s" % [read, wanted]


static func _ended(flight: CoopOutFirstFlight) -> bool:
	for player: int in CoopOutFirstFlight.PLAYERS:
		if flight.agreed(player).outcome() != ExitRule.Outcome.ESCAPED:
			return false
	return true
