extends RefCounted

## The `coop_hosting` acceptance check (#2311, PRF-9, G5, MP-3): the m5 step's
## headset hosted a co-op game for its own ship and every other ship of the
## replay, each flown by a bot player over 127.0.0.1 (`AcceptanceCoopHost`),
## and it went through without a desync, a network error or the agreed sim
## falling far behind, with every other ship drawn beside the player's. The
## frame times beside it come from the frame_budget check, which only the
## headset can give; off it, this check still proves the hosting runs.

## Local ticks that may stall waiting for the agreed sim, as a share of the
## ticks flown; on one machine over 127.0.0.1 there should be almost none.
const MAX_STALL_SHARE: float = 0.02


static func judges() -> Dictionary[String, Callable]:
	return {"coop_hosting": _coop_hosting}


static func _coop_hosting(step: AcceptanceStep, runner: AcceptanceRunner, measurements: Dictionary) -> Array:
	if not runner.flown():
		return [AcceptanceReport.RESULT_FAIL, "the step's replay was not flown"]
	var session: LocalSession = runner.main.get("session") as LocalSession
	var coop: HostedCoop = session.hosted if session != null else null
	if coop == null:
		return [AcceptanceReport.RESULT_FAIL, "the headset did not host the game (see the log)"]
	var players: int = coop.host.sim.ships.size()
	var flown: int = coop.sim().tick
	var ships_view: OtherShipsView = runner.main.get_node_or_null(OtherShipsView.NODE_NAME) as OtherShipsView
	var drawn: int = ships_view.shown() if ships_view != null else 0
	measurements["players"] = players
	measurements["ticks_flown"] = flown
	measurements["host_ticks"] = coop.host.sim.tick
	measurements["stalled_ticks"] = coop.stalls
	measurements["hash_checks"] = coop.client.hash_checks
	measurements["ships_drawn"] = drawn
	var problems: PackedStringArray = PackedStringArray()
	if not coop.problems().is_empty():
		problems.append(coop.problems())
	if coop.client.hash_checks == 0:
		problems.append("the player's sim was never checked against the host's")
	if coop.stalls > maxi(1, int(flown * MAX_STALL_SHARE)):
		problems.append("%d of %d ticks stalled waiting for the host" % [coop.stalls, flown])
	for bot: NetBot in coop.bots:
		if bot.inputs_sent == 0:
			problems.append("bot %d sent no input" % bot.own_ship)
	if drawn != players - 1:
		problems.append("%d ships drawn beside the player's, not %d" % [drawn, players - 1])
	if not problems.is_empty():
		return [AcceptanceReport.RESULT_FAIL, "; ".join(problems)]
	return [AcceptanceReport.RESULT_PASS, "hosted %d players for %d ticks (host at %d), %d hash checks, %d stalled, %d ships drawn beside the player's" % [
		players, flown, coop.host.sim.tick, coop.client.hash_checks, coop.stalls, drawn]]
