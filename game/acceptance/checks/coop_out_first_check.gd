extends RefCounted

## The `coop_out_first` acceptance check (#3000, COOP-4, RUN-3, CMF-8): the m5
## step's headset hosted `m5_out_first.replay`, in which its own ship leaves the
## mine first, a bot player's ship later and another's never. At the end of the
## flight the level still runs, and the cockpit must say that the pilot is out
## and one ship is still in. The step's screenshots show it with two ships in
## and with one; whether it reads at a glance stays a headset check.

const CHECK: String = "coop_out_first"
const SHIPS_LEFT: int = 1


static func judges() -> Dictionary[String, Callable]:
	return {CHECK: _coop_out_first}


static func _coop_out_first(_step: AcceptanceStep, runner: AcceptanceRunner, measurements: Dictionary) -> Array:
	if not runner.flown():
		return [AcceptanceReport.RESULT_FAIL, "the step's replay was not flown"]
	var session: LocalSession = runner.main.get("session") as LocalSession
	var coop: HostedCoop = session.hosted if session != null else null
	if coop == null:
		return [AcceptanceReport.RESULT_FAIL, "the headset did not host the game (see the log)"]
	var sign: EscapedSign = runner.main.get_node_or_null("XRRig/" + EscapedSign.SIGN_NAME) as EscapedSign
	return judge(coop.client.sim, coop.problems(), sign, measurements)


## [result, message] for the agreed `sim` after the flight, the session's
## `problems` and the scene's `sign`; adds what it read to `measurements`.
static func judge(sim: Sim, problems: String, sign: EscapedSign, measurements: Dictionary) -> Array:
	if sign == null:
		return [AcceptanceReport.RESULT_FAIL, "the scene has no sign for a pilot who is out"]
	var found: PackedStringArray = PackedStringArray()
	if problems != "":
		found.append(problems)
	if not sim.ships[0].escaped or sim.outcome() != ExitRule.Outcome.RUNNING:
		found.append("ship 0 is not out of a level that still runs")
	var read: String = sign.text() if sign.visible else ""
	measurements["words"] = read
	if read != sign.words_for(SHIPS_LEFT):
		found.append("the pilot who is out reads \"%s\"" % read)
	if not found.is_empty():
		return [AcceptanceReport.RESULT_FAIL, "; ".join(found)]
	return [AcceptanceReport.RESULT_PASS, "out first, the pilot reads \"%s\"" % read.replace("\n", " / ")]
