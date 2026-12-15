extends RefCounted

## Taking the headset off in a co-op game (#2394, PLT-7, MP-2, ARC-3): the
## scene's focus events go to the game's `HeadsetAway` and the safe overlay
## instead of pausing, the shared game goes on with neutral input for the away
## ship, and the others see that pilot marked "Headset off". Solo still
## pauses. The network test runs over 127.0.0.1 with the announcement sent
## nowhere.

const RUN_SEED: int = 12345


func test_the_head_message_carries_the_headset_off_beside_the_map() -> String:
	for map_held: bool in [false, true]:
		for away: bool in [false, true]:
			var message: Dictionary = NetMessages.decode(
				NetSessionMessages.encode_head(2, 600, Vector3.FORWARD, map_held, away))
			if message.get("map_held") != map_held or message.get("away") != away:
				return "map %s, away %s came back as %s" % [map_held, away, message]
	var bytes: PackedByteArray = NetSessionMessages.encode_head(2, 600, Vector3.FORWARD, true)
	if bytes.size() != NetSessionMessages.HEAD_SIZE:
		return "the head grew to %d bytes" % bytes.size()
	return ""


func test_the_host_passes_the_away_flag_on_and_the_others_list_it() -> String:
	var own: NetHeads = NetHeads.new()
	own.source = func() -> Vector3: return Vector3.FORWARD
	var off: Array[bool] = [true]  # A lambda copies a local; an array is shared.
	own.away_source = func() -> bool: return off[0]
	var host: NetHeads = NetHeads.new()
	var relayed: PackedByteArray = host.relay(1, NetMessages.decode(own.outgoing(60)))
	var other: NetHeads = NetHeads.new()
	var message: Dictionary = NetMessages.decode(relayed)
	other.take(message["ship"], message["sequence"], message["direction"], message["map_held"], message["away"])
	if not host.away(1) or not other.away(1) or other.away(2):
		return "away on the host %s, on the other %s" % [host.away(1), other.away(1)]
	off[0] = false
	message = NetMessages.decode(host.relay(1, NetMessages.decode(own.outgoing(66))))
	other.take(message["ship"], message["sequence"], message["direction"], message["map_held"], message["away"])
	return "" if not other.away(1) else "the pilot stayed away after putting the headset back on"


func test_an_away_mark_shows_over_the_ship_and_a_drop_wins_over_it() -> String:
	var view: OtherShipsView = OtherShipsView.new()
	view.crew = true
	var ships: Array[ShipState] = [ShipState.new(), ShipState.new(), ShipState.new()]
	view.show_ships(ships, ships, 1.0, [], [], [false, false, true], [false, true, true])
	var states: Array[String] = [view.crew_of(0).mark().state, view.crew_of(1).mark().state,
		view.crew_of(2).mark().state]
	var text: String = view.crew_of(1).mark().text
	view.free()
	if states != ["", PilotMark.AWAY, PilotMark.DROPPED]:
		return "the marks are %s" % [states]
	return "" if text == "Headset off" else "the away mark reads %s" % text


func test_an_away_joiner_keeps_the_shared_game_going_and_is_marked_away() -> String:
	var pair: AcceptanceCoopRunPair = AcceptanceCoopRunPair.new()
	var problem: String = pair.start(RUN_SEED)
	if problem == "":
		problem = _away_and_back(pair)
	pair.stop()
	return problem


func test_the_scene_hands_focus_loss_in_co_op_to_the_game_and_still_pauses_solo() -> String:
	var main: Node = (load("res://main.tscn") as PackedScene).instantiate()
	main.get_node("XRRig").call("build")
	main.call("_ready")
	var wiring: CoopAwayWiring = main.get("away") as CoopAwayWiring
	var session: LocalSession = main.get("session") as LocalSession
	var problem: String = ""
	if wiring == null or wiring.overlay == null or wiring.overlay.get_parent() != main.get_node("XRRig/Camera"):
		problem = "the scene has no away overlay under its camera"
	var coop: HostedCoop = HostedCoop.new()
	coop.away = HeadsetAway.new(null, true)
	if problem == "":
		session.hosted = coop
		main.call("on_session_visible")
		wiring.update(session)
		if session.paused or not coop.away.away or not wiring.overlay.visible:
			problem = "co-op focus loss: paused %s, away %s, overlay %s" % [session.paused, coop.away.away,
				wiring.overlay.visible]
	if problem == "":
		main.call("on_session_focussed")
		wiring.update(session)
		if coop.away.away or wiring.overlay.visible:
			problem = "back in focus the player stayed away or the overlay showed"
	if problem == "":
		session.hosted = null
		main.call("on_session_visible")
		wiring.update(session)
		if not session.paused or wiring.overlay.visible:
			problem = "solo focus loss: paused %s, overlay %s" % [session.paused, wiring.overlay.visible]
		main.call("on_session_focussed")
	session.hosted = null
	main.free()
	return problem


## The joiner takes the headset off: the host keeps ticking, hashes still agree and the host marks it away; then
## it comes back.
func _away_and_back(pair: AcceptanceCoopRunPair) -> String:
	pair.host.coop.client.heads.source = func() -> Vector3: return Vector3.FORWARD
	pair.bot.coop.client.heads.source = func() -> Vector3: return Vector3.FORWARD
	var host: HostedCoop = pair.host.coop
	var joiner: HostedCoop = pair.bot.coop
	if not pair._until(func() -> bool: return host.client.heads.directions.has(1)):
		return "the host never heard the joiner's head"
	var from_tick: int = host.host.sim.tick
	joiner.away.lose_focus()
	if not pair._until(func() -> bool: return host.others.away() == [true]):
		return "the host never marked the joiner away: %s" % [host.others.away()]
	var checks: int = joiner.client.hash_checks
	if not pair._until(func() -> bool: return host.host.sim.tick > from_tick + 120 and joiner.client.hash_checks > checks):
		return "the shared game stopped while the joiner was away: tick %d" % host.host.sim.tick
	if not joiner.client.desyncs.is_empty() or not host.problems().is_empty():
		return "while away: %s %s" % [joiner.problems(), host.problems()]
	joiner.away.regain_focus()
	if not pair._until(func() -> bool: return host.others.away() == [false]):
		return "the host still marks the joiner away after the headset went back on"
	return ""
