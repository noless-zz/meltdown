extends RefCounted

## The `coop_out_first` acceptance check (#3000, COOP-4, RUN-3, CMF-8): the m5
## step's headset hosted `m5_out_first.replay`, in which its own ship leaves the
## mine first, a bot player's ship later and another's never. At the end of the
## flight the level still runs, and the cockpit must say that the pilot is out
## and one ship is still in, and must not tell them to escape (#3107). The step's screenshots show it with two ships in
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
	return judge(coop.client.sim, coop.problems(), sign, (runner.main.get("meltdown") as MeltdownWiring).escape.cue, measurements)


## [result, message] for the agreed `sim` after the flight, the session's
## `problems`, the scene's `sign` and its meltdown `cue`; adds what it read to
## `measurements`.
static func judge(sim: Sim, problems: String, sign: EscapedSign, cue: MeltdownCue, measurements: Dictionary) -> Array:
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
	var told: String = _told_to_escape(cue)
	measurements["told_to_escape"] = told
	if told != "":
		found.append("the pilot who is out is still shown %s" % told)
	if not found.is_empty():
		return [AcceptanceReport.RESULT_FAIL, "; ".join(found)]
	return [AcceptanceReport.RESULT_PASS, "out first, the pilot reads \"%s\" and is not told to escape" % read.replace("\n", " / ")]


## Which part of `cue` would send the pilot out, or "". The flight ends between
## the countdown's two showings and in the room of the exit, which needs no
## route, so both are asked for here, as another moment of a level would, to see
## whether the scene lets them show; its next frame puts the cue right again.
static func _told_to_escape(cue: MeltdownCue) -> String:
	if cue == null:
		return "no meltdown cue at all"
	cue.show_countdown(0.0, 0.0)
	cue.point_at(true, Vector3.FORWARD, Transform3D.IDENTITY)
	var told: PackedStringArray = PackedStringArray()
	if cue.line.visible:
		told.append("\"%s\"" % cue.line.text)
	if cue.arrow.visible:
		told.append("the arrow")
	return " and ".join(told)
