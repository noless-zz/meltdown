extends RefCounted

## The `coop_voice` acceptance check (#2310, MP-9): in a hosted co-op step,
## the first bot player talks a tone the whole way (`AcceptanceCoopHost`,
## `VoiceTone`), and the headset hosting the game hears it. The host passed the
## bot's frames on, the player's own client took them in, `VoiceWiring` handed
## them to the speakers, and the voice sat where that bot's ship is drawn.
## Off the headset the tone is a silent placeholder that the speakers skip, so
## only the device run plays it; everything up to the speakers is judged the
## same everywhere. The bot must also be named in the view and marked over its ship as
## talking, and no other pilot (#3272), which the step's screenshots show. The player never talks in the step, so no microphone
## permission is asked for.

const CHECK: String = "coop_voice"
## Share of the bot's frames the player must hear; frames still in flight at
## the end, and none lost over 127.0.0.1, leave it well above this.
const MIN_HEARD_SHARE: float = 0.8
## How far, in metres, the voice may sit from the drawn ship.
const MAX_OFFSET: float = 0.5


static func judges() -> Dictionary[String, Callable]:
	return {CHECK: _coop_voice}


static func _coop_voice(step: AcceptanceStep, runner: AcceptanceRunner, measurements: Dictionary) -> Array:
	if not runner.flown():
		return [AcceptanceReport.RESULT_FAIL, "the step's replay was not flown"]
	var session: LocalSession = runner.main.get("session") as LocalSession
	var coop: HostedCoop = session.hosted if session != null else null
	var voice: VoiceWiring = runner.main.get("voice") as VoiceWiring
	if coop == null or voice == null:
		return [AcceptanceReport.RESULT_FAIL, "the headset did not host the game, or has no voice"]
	var talker: NetBot = coop.bots[0]
	var ship: int = talker.own_ship
	var heard: int = voice.heard.get(ship, 0)
	measurements["voice_spoken"] = talker.voice_spoken
	measurements["voice_passed_on"] = coop.host.voice.sent
	measurements["voice_heard"] = heard
	measurements["voice_dropped"] = coop.host.voice.over_budget
	measurements["voice_played"] = voice.speakers != null and voice.speakers.available
	var problems: PackedStringArray = PackedStringArray()
	if talker.voice_spoken == 0:
		problems.append("the bot of ship %d never talked" % ship)
	elif heard < int(talker.voice_spoken * MIN_HEARD_SHARE):
		problems.append("heard %d of the %d frames ship %d spoke" % [heard, talker.voice_spoken, ship])
	if coop.host.voice.over_budget > 0:
		problems.append("the host dropped %d frames of a normal talker" % coop.host.voice.over_budget)
	if voice.frames_sent > 0:
		problems.append("the player sent %d frames without talking" % voice.frames_sent)
	var offset: float = _offset(runner.main, coop, voice, ship)
	measurements["voice_offset_metres"] = offset
	if offset > MAX_OFFSET:
		problems.append("ship %d's voice sat %.2f m from its ship" % [ship, offset])
	var marks: Array[String] = _marks(runner.main, coop)
	measurements["voice_names"] = voice.who.sign.texts() if voice.who.sign != null else []
	measurements["voice_marks"] = marks
	if voice.who.ships != [ship] or voice.who.sign == null or voice.who.sign.texts().size() != 1:
		problems.append("ships %s are shown as talking, named %s" % [voice.who.ships, measurements["voice_names"]])
	for index: int in marks.size():
		if (marks[index] != "") != (coop.others.ships[index] == ship):
			problems.append("the marks over the ships are %s" % [marks])
			break
	if not problems.is_empty():
		return [AcceptanceReport.RESULT_FAIL, "; ".join(problems)]
	return [AcceptanceReport.RESULT_PASS, "heard %d of %d frames from ship %d, placed %.2f m from its ship, none dropped" % [
		heard, talker.voice_spoken, ship, offset]]


## How each other ship is marked as talking, in the order they are drawn.
static func _marks(main: Node, coop: HostedCoop) -> Array[String]:
	var found: Array[String] = []
	var view: OtherShipsView = main.get_node_or_null(OtherShipsView.NODE_NAME) as OtherShipsView
	for index: int in (mini(coop.others.ships.size(), view.models().size()) if view != null else 0):
		found.append(view.crew_of(index).mark().talking)
	return found


## Metres between where `ship`'s voice was placed last and where its ship is
## drawn; INF when either is missing.
static func _offset(main: Node, coop: HostedCoop, voice: VoiceWiring, ship: int) -> float:
	var view: OtherShipsView = main.get_node_or_null(OtherShipsView.NODE_NAME) as OtherShipsView
	var index: int = coop.others.ships.find(ship)
	if view == null or index < 0 or index >= view.models().size() or not voice.places.has(ship):
		return INF
	# Both in the scene root's space, which works off the tree too.
	var drawn: Vector3 = (view.transform * view.models()[index].transform).origin
	return voice.places[ship].distance_to(drawn)
