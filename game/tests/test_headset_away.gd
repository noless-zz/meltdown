extends RefCounted

## Taking the headset off (PLT-7, #2308): co-op shows the safe overlay, sends
## neutral input and keeps the shared game going; solo still pauses.


static func _flying() -> LatestInputSource:
	var source: LatestInputSource = LatestInputSource.new()
	source.set_input(ShipInput.new(Vector3i(0, 0, -1000), Vector3i(0, 300, 0), false, false, true))
	return source


func test_coop_focus_loss_shows_the_overlay_sends_neutral_input_and_does_not_pause() -> String:
	var away: HeadsetAway = HeadsetAway.new(_flying(), true)
	var other: LatestInputSource = _flying()
	var sims: Array[Sim] = [Sim.new(2308, 2), Sim.new(2308, 2)]
	var overlay: AwayOverlay = AwayOverlay.new()
	var problem: String = ""
	for tick: int in 120:
		if tick == 30:
			away.lose_focus()
			overlay.show_away(away.shows_overlay())
		var packets: Array[PackedByteArray] = [
			NetMessages.encode_input(tick, 0, away.next_input(tick)),
			NetMessages.encode_input(tick, 1, other.next_input(tick))]
		var sent: ShipInput = NetMessages.decode(packets[0])["input"]
		var neutral: bool = sent.thrust_q == Vector3i.ZERO and sent.turn_q == Vector3i.ZERO \
				and not sent.fire_primary
		if tick >= 30 and not neutral and problem == "":
			problem = "tick %d: player 0 sent %s while away" % [tick, sent]
		if tick < 30 and neutral and problem == "":
			problem = "tick %d: player 0 sent neutral input before taking the headset off" % tick
		for sim: Sim in sims:
			var inputs: Array[ShipInput] = []
			for packet: PackedByteArray in packets:
				inputs.append(NetMessages.decode(packet)["input"])
			sim.step(inputs)
	if problem == "" and (sims[0].tick != 120 or sims[1].tick != 120):
		problem = "the shared game stopped at ticks %d and %d" % [sims[0].tick, sims[1].tick]
	if problem == "" and sims[0].state_hash() != sims[1].state_hash():
		problem = "the two machines went apart"
	if problem == "" and (away.pauses_session() or not away.shows_overlay() or not overlay.visible):
		problem = "co-op away: pauses %s, overlay %s, shown %s" \
				% [away.pauses_session(), away.shows_overlay(), overlay.visible]
	if problem == "" and overlay.text().is_empty():
		problem = "the overlay says nothing"
	away.regain_focus()
	overlay.show_away(away.shows_overlay())
	if problem == "" and (overlay.visible or away.next_input(120).thrust_q == Vector3i.ZERO):
		problem = "back in focus, the overlay still shows or the input stays neutral"
	overlay.free()
	return problem


func test_solo_focus_loss_still_pauses() -> String:
	var away: HeadsetAway = HeadsetAway.new(_flying(), false)
	var session: LocalSession = LocalSession.new(7, away)
	for i: int in 30:
		session.advance(1.0 / 90.0)
	away.lose_focus()
	if not away.pauses_session() or away.shows_overlay():
		return "solo away: pauses %s, overlay %s" % [away.pauses_session(), away.shows_overlay()]
	session.paused = away.pauses_session()
	var tick: int = session.sim.tick
	var ran: int = 0
	for i: int in 90:
		ran += session.advance(1.0 / 90.0)
	if ran != 0 or session.sim.tick != tick:
		return "solo play ran %d ticks while the headset was off" % ran
	if away.next_input(tick).thrust_q == Vector3i.ZERO:
		return "solo input was made neutral; solo only pauses"
	away.regain_focus()
	session.paused = away.pauses_session()
	return "" if session.advance(1.0) <= 1 else "the first frame back ran more than one tick"


func test_the_overlay_line_draws_over_its_shell() -> String:
	var overlay: AwayOverlay = AwayOverlay.new()
	var shell: MeshInstance3D = null
	var label: Label3D = null
	for child: Node in overlay.get_children():
		if child is MeshInstance3D:
			shell = child
		elif child is Label3D:
			label = child
	var problem: String = ""
	if shell == null or label == null:
		problem = "the overlay has no shell or no line"
	else:
		var shell_priority: int = (shell.material_override as StandardMaterial3D).render_priority
		if label.render_priority != Material.RENDER_PRIORITY_MAX or shell_priority >= label.render_priority:
			problem = "the line draws at %d and the shell at %d, so the shell can cover it" % [label.render_priority,
				shell_priority]
	overlay.free()
	return problem
