extends RefCounted

## The shaft choice in co-op (#2298): the same offer on every peer, the host's
## choice on every peer, and a client's own panel never changing it.

const RUN_FILE: String = "res://data/run/run.json"
const SHAFTS_FILE: String = "res://data/run/shafts.json"
const SHIP_FILE: String = "res://data/ships/default_ship.json"
const RUN_SEED: int = 4242
const PLAYERS: int = 3


func test_every_peer_gets_the_hosts_offer() -> String:
	for run_seed: int in [1, 77, RUN_SEED, 900001]:
		var peers: Array[CoopShaftChoice] = _peers(run_seed)
		var offered: Array[String] = peers[0].offer()
		if offered.size() < ShaftOffer.OFFER_FEWEST:
			return "seed %d: the host was offered %s" % [run_seed, offered]
		for index: int in range(1, peers.size()):
			if peers[index].offer() != offered:
				return "seed %d: client %d was offered %s, the host %s" % [run_seed, index, peers[index].offer(), offered]
	return ""


func test_the_hosts_choice_starts_the_same_level_everywhere() -> String:
	var peers: Array[CoopShaftChoice] = _peers(RUN_SEED)
	var offered: Array[String] = peers[0].offer()
	var kind: String = offered[offered.size() - 1]
	var message: PackedByteArray = peers[0].pick(kind)
	if message.is_empty():
		return "the host could not choose %s: %s" % [kind, peers[0].refusal]
	for index: int in range(1, peers.size()):
		var problem: String = peers[index].apply(message)
		if problem != "":
			return "client %d: %s" % [index, problem]
	var ships: Array[String] = []
	for speed: float in [21.0, 23.0, 25.0]:
		ships.append(_ship(speed))
	var hashes: Array[int] = []
	var ticks: Array[int] = []
	for peer: CoopShaftChoice in peers:
		if peer.state.current_shaft() != kind or peer.state.needs_choice():
			return "a peer is in shaft '%s', not the host's %s" % [peer.state.current_shaft(), kind]
		var problem: Array[String] = []
		var level_seed: int = peer.state.current_level_seed()
		var source: Replay = ServerMain.header_for(level_seed, 1, problem)
		if source == null:
			return problem[0]
		var header: Replay = CoopLaunch.new(RUN_SEED, level_seed, ships).header(source, problem)
		if header == null:
			return problem[0]
		var sim: Sim = header.run()
		for _tick: int in 30:
			var inputs: Array[ShipInput] = []
			for _ship_index: int in PLAYERS:
				inputs.append(ShipInput.new())
			sim.step(inputs)
		hashes.append(sim.state_hash())
		ticks.append(sim.tick)
	if hashes.count(hashes[0]) != hashes.size():
		return "the peers' next levels differ after %s ticks: %s" % [ticks, hashes]
	if peers[1].apply(message) == "":
		return "a client took the same choice twice"
	return ""


func test_a_clients_own_panel_never_changes_the_choice() -> String:
	var peers: Array[CoopShaftChoice] = _peers(RUN_SEED)
	var client: CoopShaftChoice = peers[1]
	var offered: Array[String] = client.offer()
	var shafts: ShaftOffer = ShaftOffer.build(FileAccess.get_file_as_string(SHAFTS_FILE))
	var panel: ShaftPanelModel = ShaftPanelModel.build(offered, shafts, ShaftPanelLook.FALLBACK)
	var host_kind: String = offered[0]
	var pointed: String = offered[offered.size() - 1]
	panel.point(pointed)
	panel.update({})
	var pressed: String = panel.update({DevMenuModel.CONFIRM: true})
	if pressed != pointed:
		return "the panel confirmed '%s', not the pointed %s" % [pressed, pointed]
	if not client.pick(pressed).is_empty() or client.refusal != "the host chooses the shaft":
		return "a client's panel pick was sent or gave \"%s\"" % client.refusal
	if not client.state.needs_choice() or client.state.current_shaft() != "":
		return "a client's panel pick changed its run to '%s'" % client.state.current_shaft()
	var problem: String = client.apply(peers[0].pick(host_kind))
	if problem != "":
		return problem
	panel.point(offered[1])
	client.pick(panel.selected())
	return "" if client.state.current_shaft() == host_kind else "the client flies %s, not the host's %s" % [
		client.state.current_shaft(), host_kind]


func test_bad_shaft_messages_are_refused() -> String:
	var peers: Array[CoopShaftChoice] = _peers(RUN_SEED)
	var client: CoopShaftChoice = peers[1]
	var level: int = client.state.level_index
	var cases: Dictionary[String, PackedByteArray] = {
		"another level": CoopLobbyMessages.encode_shaft(level + 1, client.offer()[0]),
		"not offered": CoopLobbyMessages.encode_shaft(level, "no_such_shaft"),
		"no shaft choice": CoopLobbyMessages.encode_ready(true),
		"short": CoopLobbyMessages.encode_shaft(level, "x").slice(0, 3),
	}
	for name: String in cases:
		if client.apply(cases[name]) == "":
			return "a client took a message for %s" % name
	if peers[0].apply(CoopLobbyMessages.encode_shaft(level, client.offer()[0])) == "":
		return "the host took a shaft choice from a client"
	return "" if client.state.needs_choice() else "a refused message changed the client's run"


## The host then two clients, each past the first level with a choice due.
func _peers(run_seed: int) -> Array[CoopShaftChoice]:
	var run_text: String = FileAccess.get_file_as_string(RUN_FILE)
	var shafts_text: String = FileAccess.get_file_as_string(SHAFTS_FILE)
	var peers: Array[CoopShaftChoice] = []
	for index: int in PLAYERS:
		var state: RunState = RunState.new(RunPlan.build(run_seed, run_text), ShaftOffer.build(shafts_text))
		state.advance()
		peers.append(CoopShaftChoice.new(state, index == 0))
	return peers


func _ship(max_speed: float) -> String:
	var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(SHIP_FILE))
	data["max_speed"] = max_speed
	return ReplayShipLines.ship_text(ShipTuning.parse_json(JSON.stringify(data)), null)
