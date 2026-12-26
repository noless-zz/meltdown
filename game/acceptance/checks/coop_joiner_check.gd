extends RefCounted

## The `coop_joiner` acceptance check (#3024, #2930, MP-8, MP-10, MP-2): the scene
## as the joiner of a co-op game. In `suites/m5.json`:
##
##     {"id": "coop_joiner", "replay": "res://acceptance/replays/m5_joiner.replay",
##      "coop_join": true, "checks": ["coop_joiner", "no_script_errors"]}
##
## The scene joined a host without a scene (`AcceptanceCoopJoiner`), flew ship 1, and
## its agreed game matched the host's by hash before and after the host's silence. The host's
## ship is drawn. While the host was silent for two seconds the cockpit said so, no
## sooner than `HostSilence.sign_msec` and hardly later, and the sign went once the host
## was heard again. Two named screenshots, one with the sign and one after, are
## skipped on a headless display. Whether the sign is easy to read stays a
## headset check (#2930).

const CHECK: String = AcceptanceCoopJoiner.CHECK
## Frames the sign may lag what it tells of. Counted in frames, so that one long
## frame on a busy machine is not a late sign.
const SLACK_FRAMES: int = 10


static func judges() -> Dictionary[String, Callable]:
	return {CHECK: _coop_joiner}


static func _coop_joiner(_step: AcceptanceStep, runner: AcceptanceRunner, measurements: Dictionary) -> Array:
	if not runner.flown():
		return [AcceptanceReport.RESULT_FAIL, "the step's replay was not flown"]
	var session: LocalSession = runner.main.get("session") as LocalSession
	var game: CoopJoinedGame = session.hosted as CoopJoinedGame if session != null else null
	if game == null:
		return [AcceptanceReport.RESULT_FAIL, "the scene did not join a game (see the log)"]
	var ships_view: OtherShipsView = runner.main.get_node_or_null(OtherShipsView.NODE_NAME) as OtherShipsView
	var at: int = game.others.ships.find(0)
	var host_drawn: bool = ships_view != null and at >= 0 and at < ships_view.models().size() \
		and ships_view.models()[at].visible
	return judge(game, session.own_ship, host_drawn, measurements)


## [result, message] for the `game` after the flight, in which the scene flew
## `own_ship`; adds what it read to `measurements`.
static func judge(game: CoopJoinedGame, own_ship: int, host_drawn: bool, measurements: Dictionary) -> Array:
	var client: NetClient = game.client
	var last_hash: int = client.sim.tick - client.sim.tick % NetHost.HASH_INTERVAL
	measurements["own_ship"] = own_ship
	measurements["players"] = client.sim.ships.size()
	measurements["host_ticks"] = game.hosting.host.sim.tick
	measurements["agreed_ticks"] = client.sim.tick
	measurements["hash_checks"] = client.hash_checks
	measurements["host_ship_drawn"] = host_drawn
	measurements["host_silent_msec"] = game.silent_msec
	measurements["sign_after_msec"] = game.sign_after_msec
	measurements["sign_frames_late"] = game.frames_late
	measurements["sign_frames_stale"] = game.frames_stale
	measurements["lead_ticks_before"] = game.lead_before
	measurements["lead_ticks_after"] = game.lead_now
	var found: PackedStringArray = PackedStringArray()
	if game.problems() != "":
		found.append(game.problems())
	if own_ship != CoopJoinedGame.OWN_SHIP or client.own_ship != CoopJoinedGame.OWN_SHIP:
		found.append("the scene flew ship %d and was given ship %d, not %d" % [own_ship, client.own_ship,
			CoopJoinedGame.OWN_SHIP])
	# Every hash up to the last one due, so those after the silence count too.
	if last_hash <= AcceptanceCoopJoiner.SILENT_AT_TICK or client.hash_checks < last_hash / NetHost.HASH_INTERVAL:
		found.append("%d hashes matched the host's by tick %d" % [client.hash_checks, client.sim.tick])
	if not host_drawn:
		found.append("the host's ship is not drawn")
	found.append_array(sign_problems(game))
	if not found.is_empty():
		return [AcceptanceReport.RESULT_FAIL, "; ".join(found)]
	return [AcceptanceReport.RESULT_PASS, "joined as ship %d, %d hashes matched, the host's ship drawn; the host was silent for %d ms, the sign came after %d ms and went when it was back" % [
		own_ship, client.hash_checks, game.silent_msec, game.sign_after_msec]]


## What is wrong with the sign in `game`, one line each.
static func sign_problems(game: CoopJoinedGame) -> PackedStringArray:
	var found: PackedStringArray = PackedStringArray()
	if game.silent_msec == CoopJoinedGame.NEVER:
		found.append("the host was never silent and back")
	if game.sign_after_msec == CoopJoinedGame.NEVER:
		found.append("no sign told of the host's silence")
	elif game.sign_after_msec < game.sign_msec:
		found.append("the sign came %d ms after the host was last heard, too soon" % game.sign_after_msec)
	if game.frames_late > SLACK_FRAMES:
		found.append("the sign was missing for %d frames of the silence" % game.frames_late)
	if game.frames_stale > SLACK_FRAMES:
		found.append("the sign stood for %d frames with the host heard" % game.frames_stale)
	return found
