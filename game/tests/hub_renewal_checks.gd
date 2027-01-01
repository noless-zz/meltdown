extends "res://tests/hub_transfer_checks.gd"

## The main scene's base around a deal at the transfer terminal, for the tests of what it
## shows afterwards (#3338). A base script, so each of them keeps under the 300-line limit.

## More frames than both fades, the steps between them and a card on its way take.
const AFTER_MAX: int = 900


## Both put `gives` and `gets` on a list, each the presses between the list and the next
## kind, and approve; "" with the last approval just sent.
func _agree(gives: Array[String], gets: Array[String]) -> String:
	var problem: String = _use()
	if problem == "" and not _until(func() -> bool: return _hub.transfer.list() != null and _terminal(0).list() != null):
		problem = "no list opened"
	if problem == "":
		problem = _tell(gives)
	for action: String in gets:
		problem += _terminal(0).press(action)
	if problem == "" and not _settled(0):
		problem = "the two never read one list"
	_run(100)
	if problem == "":
		problem = _tell([HubTransfer.APPROVE])
	if problem == "":
		problem = _stale()  # Reads every station, as a press lets go of what was kept.
	if problem == "":
		problem = _terminal(0).press(HubTransfer.APPROVE)
	return problem


## Flies on until the room shows `miners` miners, clear of any cover; "" or what was wrong
## on the way: who sits in the tavern may change only in the dark and once, the pilot stays at
## the terminal, and a frame does one thing.
func _until_shown(miners: int) -> String:
	var crowd: HubTavernCrowd = _hub.room.crowd
	var eye: Transform3D = _hub.hop.eye()
	var fade: LaunchFade = _hub.launching.fade
	var most: float = AcceptanceAimProbe.FRAME / minf(fade.fade_out_seconds, fade.fade_in_seconds) + 0.001
	var covered: float = _hub.launching.alpha()
	var seated: int = 0
	for frame: int in AFTER_MAX:
		var before: Array = [crowd.shown_roles, _hub.stories.told]
		var ranks: Array[int] = crowd.shown_ranks
		_step()
		OS.delay_usec(200)
		var now: Array = [crowd.shown_roles, _hub.stories.told]
		var cover: float = _hub.launching.alpha()
		if absf(cover - covered) > most:
			return "the view went from %.2f to %.2f at a stroke" % [covered, cover]
		covered = cover
		seated += 1 if now[0] != before[0] else 0
		if (now != before or crowd.shown_ranks != ranks) and cover < 1.0:
			return "the tavern changed under a cover of %.2f" % cover
		if now[0] != before[0] and now[1] != before[1]:
			return "one frame seated the miners and gave out their stories"
		if seated > 1:
			return "the miners were seated twice for one deal"
		if cover < 1.0 and not crowd.settled():
			return "the room shows before its miners are drawn"
		if _hub.stations.in_use != HubTransfer.STATION or _hub.hop.eye() != eye:
			return "the pilot no longer stands at the terminal"
		if crowd.shown() == miners and not _hub.visit.changing() and cover <= 0.0:
			return ""
	return "the tavern shows %d miners, not %d" % [crowd.shown(), miners]


## Where the open base reads otherwise than one opened now on the same save, or "".
func _stale() -> String:
	var kept: HubText = _hub.visit.own(_hub)
	var fresh: HubText = HubText.new(HubOpening.model_for(_hub.run, HubShipped.config(), _hub.components_dir))
	for id: String in ["craft", "fit", "crew", "launch"]:
		var was: String = kept.station
		kept.choose_station(id)
		fresh.choose_station(id)
		var problem: String = _otherwise(kept, fresh)
		var row: int = -2
		while problem == "" and kept.row != row:  # Down every row, as the tree shows the chosen node's alone.
			row = kept.row
			kept.move(1)
			fresh.move(1)
			problem = _otherwise(kept, fresh)
		kept.choose_station(was)
		if problem != "":
			return "%s: %s" % [id, problem]
	return "" if kept.model.summary() == fresh.model.summary() else "the ship's figures are %s" % [kept.model.summary()]


static func _otherwise(kept: HubText, fresh: HubText) -> String:
	if kept.lines() != fresh.lines():
		return "it reads %s, not %s" % [kept.lines(), fresh.lines()]
	if kept.note() != fresh.note() or str(kept.drawing()) != str(fresh.drawing()):
		return "row %d is drawn otherwise than afresh" % fresh.row
	return ""


func _board() -> String:
	var view: HubBoardView = _hub.stations.board_view("crew")
	var said: Array = []
	for id: String in view.items:
		said.append([id, view.item_texts(id)])
	return str(said)
