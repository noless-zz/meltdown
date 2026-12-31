extends RefCounted

## The `base_visit` check (#3294, COOP-7, MP-1, MP-4, CRW-2, CMF-3, CMF-8,
## decision record 0005), lane-b's file under `acceptance/checks/`. In
## `suites/m5.json`:
##
##     {"id": "base_visit", "run": 12345, "preset": 1, "replay": "res://...craft_and_fit_idle.replay",
##      "profile": "res://acceptance/fittings/hub_boards_profile.json",
##      "checks": ["no_script_errors", "base_visit"]}
##
## After the replay the base opens and its pilot hosts a lobby on this machine; the
## dock hatch must be closed. A made-up teammate (`base_card_shown_check.gd`) joins
## over 127.0.0.1 and the hatch must open. On preset 1 the pilot hops to it, takes it
## into use, goes to the teammate's base and comes home again. On preset 3 he points
## at it, goes there again, reads on the Co-op board that he is there (#3321, and at
## home that he is home), marks himself ready, and is brought home when the
## teammate leaves, with a sign that says so. The view may change only under a full
## cover, and the base shown must be the teammate's and then the pilot's own.
##
## Last another teammate joins (#3295). The pilot goes to that base and launches from
## the Co-op board there: he must be home, in his own base as the host, before the
## launch begins, `HubDock.GATHER_MAX` seconds after the press at the latest, and the
## launch must fly a co-op level. That leaves the scene on a level whose game is closed,
## so it is the step's last check.
##
## Pictures: `<step id>_hatch.png` of the open hatch, `_there.png` as the pilot
## comes to the teammate's base, `_pilots.png` with the teammate before him there
## (#3298) and `_home.png` as he reads why he is home. A headless display skips them.
## Until the launch the profile and fitting stay.

const CHECK: String = "base_visit"
const PROFILE_FILE: String = "user://meltdown_acceptance_base_visit_profile.json"
const FITTING_FILE: String = "user://meltdown_acceptance_base_visit_fitting.json"
const CARD_CHECK: GDScript = preload("res://acceptance/checks/base_card_shown_check.gd")
const HOPS: GDScript = preload("res://acceptance/checks/base_hops_check.gd")
const ROOM_CHECK: GDScript = preload("res://acceptance/checks/hub_room_check.gd")
const SHIP_CHECK: GDScript = preload("res://acceptance/checks/fitting_ship_check.gd")
const TEAMMATE: String = "Teammate"
const LOCAL: String = "127.0.0.1"
const WALKING_PRESET: int = 3
## More frames than a message between two lobbies on this machine takes, or a change of base.
const FRAMES_MAX: int = 3000


static func judges() -> Dictionary[String, Callable]:
	return {CHECK: _judge}


static func frame_work() -> Dictionary[String, Callable]:
	return {CHECK: _start}


static func _start(step: AcceptanceStep, runner: AcceptanceRunner, frames: AcceptanceFrameHook) -> void:
	var base: AcceptanceDrawnBase = AcceptanceDrawnBase.open(CHECK, runner, frames, PROFILE_FILE, FITTING_FILE)
	var guest: CoopLobbyGuest = CoopLobbyGuest.new()
	frames.on_end(func() -> void: guest.stop())  # A Callable of its method would not keep it.
	var steps: Array[Callable] = [_host.bind(base), _join.bind(base, guest)]
	steps.append_array(_shown_and_taken(base, step.id, "hatch", _hop_to_the_hatch.bind(base, guest)))
	steps.append_array(_shown_and_taken(base, step.id, "there", _visit.bind(base, guest)))
	steps.append_array(_shown_and_taken(base, step.id, "pilots", AcceptanceBasePilots.meet.bind(base, guest)))
	steps.append_array([_go_home.bind(base, guest), AcceptanceBasePilots.parted.bind(base)] as Array[Callable])
	steps.append_array([_visit_walking.bind(base, guest), _ready.bind(base, guest)] as Array[Callable])
	steps.append_array(_shown_and_taken(base, step.id, "home", _left_alone.bind(base, guest)))
	steps.append_array([_judge_home.bind(base), _join_again.bind(base, guest), _launch_from_there.bind(base, guest)] as Array[Callable])
	base.run(frames, steps)


static func _judge(_step: AcceptanceStep, runner: AcceptanceRunner, measurements: Dictionary) -> Array:
	return AcceptanceDrawnBase.judge(CHECK, runner, measurements)


static func _shown_and_taken(base: AcceptanceDrawnBase, step_id: String, what: String, show: Callable) -> Array[Callable]:
	return AcceptancePicture.show_and_take(base, SHIP_CHECK.SHOT_FOLDER, "%s_%s.png" % [step_id, what],
		"screenshot_%s" % what, show)


static func _host(base: AcceptanceDrawnBase) -> String:
	var hub: HubWiring = base.hub
	if hub.stations == null or hub.dock.error != "":
		return "the base has no hatch: %s" % hub.dock.error
	hub.save_profile()  # So there are files whose bytes can stay as they are.
	hub.save_fitting()
	base.measured["own"] = _own()
	hub.coop.server_address = ""  # Nothing reaches the owner's room server or the network.
	hub.coop.beacon_address = LOCAL
	hub.coop.beacon_port = 9
	var refused: String = hub.coop.press(CoopStationRows.HOST)
	AcceptanceBaseWalk._frame(base.runner.main, {}, Vector2.ZERO)
	if refused != "":
		return refused
	return _hatch_says(hub, "sign_closed")


static func _join(base: AcceptanceDrawnBase, guest: CoopLobbyGuest) -> String:
	var hub: HubWiring = base.hub
	var problem: String = guest.start(LOCAL, hub.coop.lobby_host.port, TEAMMATE, hub.coop_ship())
	if problem != "":
		return problem
	guest.offer_card(BaseCardBytes.write(CARD_CHECK.made_up(hub.run.roles)), hub.coop.cards.problem)
	if not _fly(base, guest, func() -> bool: return hub.coop.lobby.cards.state(2) == CoopLobbyCards.THERE):
		return "the teammate's card never came: %s" % guest.problem
	return _hatch_says(hub, "sign_open")


## Preset 1: with the stick, a hop at a time.
static func _hop_to_the_hatch(base: AcceptanceDrawnBase, guest: CoopLobbyGuest) -> String:
	var hub: HubWiring = base.hub
	for hop: int in hub.stations.ids.size():
		if hub.stations.chosen_id() == HubDock.STATION:
			return ""
		AcceptanceBasePilots.poll(base, guest)
		var problem: String = HOPS._hop_right(base.runner.main, hub)
		if problem != "":
			return problem
	return "the stick never came to the hatch"


static func _visit(base: AcceptanceDrawnBase, guest: CoopLobbyGuest) -> String:
	var problem: String = _through(base, guest, HubDock.VISIT + "2")
	return problem if problem != "" else _there_problem(base.hub)


## Home by the hatch, which is behind him as he starts.
static func _go_home(base: AcceptanceDrawnBase, guest: CoopLobbyGuest) -> String:
	var hub: HubWiring = base.hub
	var problem: String = _through(base, guest, HubDock.HOME)
	if problem == "":
		problem = CARD_CHECK.shown_problem(hub, hub.base_card())
	return problem if problem != "" or hub.visit.card == null else "he is not at home"


static func _visit_walking(base: AcceptanceDrawnBase, guest: CoopLobbyGuest) -> String:
	(base.runner.main.get("level_start") as LevelStart).comfort.set_preset(WALKING_PRESET)
	AcceptanceBaseWalk._frame(base.runner.main, {}, Vector2.ZERO)
	if not base.hub.walking.free_for(base.hub.hop):
		return "preset %d does not walk" % WALKING_PRESET
	return _visit(base, guest)


## Ready on the Co-op board of the base he visits.
static func _ready(base: AcceptanceDrawnBase, guest: CoopLobbyGuest) -> String:
	var hub: HubWiring = base.hub
	if not AcceptanceBaseWalk.choose_station(base.runner.main, hub, "coop"):
		return "the Co-op board there was not taken into use"
	if _board_says(hub, "at_base_of") != "":
		return _board_says(hub, "at_base_of")
	if not AcceptanceBaseWalk.press_in_station(base.runner.main, hub, _row("coop", CoopStationRows.READY)):
		return "A on Ready did nothing there"
	AcceptanceBaseWalk.leave_station(base.runner.main, hub)
	var heard: bool = _fly(base, guest, func() -> bool: return guest.lobby.find(1) != null and guest.lobby.find(1).ready)
	return "" if heard else "the teammate never read that he is ready"


static func _left_alone(base: AcceptanceDrawnBase, guest: CoopLobbyGuest) -> String:
	guest.stop()
	return _watch_the_way(base, guest, func() -> bool: return base.hub.dock.host_id == 0)


static func _judge_home(base: AcceptanceDrawnBase) -> String:
	var hub: HubWiring = base.hub
	var said: String = str(hub.dock.words["teammate_left"]).format({"name": TEAMMATE})
	base.measured["sign_home"] = hub.dock.sign.text
	if not hub.dock.sign.visible or hub.dock.sign.text != said:
		return "home again the sign says \"%s\", not \"%s\"" % [hub.dock.sign.text, said]
	var problem: String = CARD_CHECK.shown_problem(hub, hub.base_card())
	if problem == "":
		problem = _hatch_says(hub, "sign_closed")
	if problem == "" and _own() != base.measured["own"]:
		problem = "the visits changed the pilot's own files"
	if problem == "" and not AcceptanceBaseWalk.choose_station(base.runner.main, hub, "coop"):
		problem = "the Co-op board at home was not taken into use"
	if problem == "":
		problem = _board_says(hub, "at_home")
	AcceptanceBaseWalk.leave_station(base.runner.main, hub)
	base.summary = "a teammate's base was visited on preset 1 and on preset %d, and the launch left from the host's base" % WALKING_PRESET
	return problem


## A teammate the pilot goes to see, ready to fly as he still is himself.
static func _join_again(base: AcceptanceDrawnBase, guest: CoopLobbyGuest) -> String:
	var hub: HubWiring = base.hub
	var problem: String = guest.start(LOCAL, hub.coop.lobby_host.port, TEAMMATE, hub.coop_ship())
	if problem != "":
		return problem
	guest.offer_card(BaseCardBytes.write(CARD_CHECK.made_up(hub.run.roles)), hub.coop.cards.problem)
	if not _fly(base, guest, func() -> bool: return hub.coop.lobby.cards.state(3) == CoopLobbyCards.THERE):
		return "the second teammate's card never came: %s" % guest.problem
	guest.set_ready(true)
	if not _fly(base, guest, func() -> bool: return hub.coop.lobby.launch_problem() == ""):
		return "the team was never ready: %s" % hub.coop.lobby.launch_problem()
	return _through(base, guest, HubDock.VISIT + "3")


static func _launch_from_there(base: AcceptanceDrawnBase, guest: CoopLobbyGuest) -> String:
	var hub: HubWiring = base.hub
	var replayed: LocalSession = base.runner.main.get("session")
	hub.level_start = base.runner.main.get("level_start") as LevelStart  # As a run's end leaves it.
	if not AcceptanceBaseWalk.choose_station(base.runner.main, hub, "coop"):
		return "the Co-op board there was not taken into use"
	if not AcceptanceBaseWalk.press_in_station(base.runner.main, hub, _row("coop", CoopStationRows.LAUNCH)):
		return "A on Launch did nothing there"
	var problem: String = _watch_the_way(base, guest, func() -> bool: return hub.visit.card == null)
	if problem == "" and not _fly(base, guest, hub.launching.is_launching):
		problem = "the launch never began"
	if problem == "" and (hub.visit.card != null or hub.dock.host_id != 0):
		problem = "the launch began in the teammate's base"
	base.measured["gather_seconds"] = snappedf(hub.gather.waited, 0.01)
	if problem == "" and hub.gather.waited > HubDock.GATHER_MAX + AcceptanceBaseWalk.FRAME:
		problem = "the launch waited %.2f s for the team" % hub.gather.waited
	if problem == "" and not _fly(base, guest, func() -> bool: return hub.level_start.coop_flown != null):
		problem = "the launch flew no co-op level"
	for flight: CoopFlight in [hub.level_start.coop, hub.level_start.coop_flown]:
		if flight != null:
			problem = flight.end_reason if problem == "" else problem
			flight.stop()  # Nobody else is coming.
	hub.level_start.coop = null
	hub.level_start.coop_flown = null
	base.runner.main.set("session", replayed)  # The runner reads from it that the replay is over.
	return problem


## Takes the hatch into use and presses the row of `action`, as the pilot does, then
## flies until the way is over.
static func _through(base: AcceptanceDrawnBase, guest: CoopLobbyGuest, action: String) -> String:
	var hub: HubWiring = base.hub
	AcceptanceBasePilots.poll(base, guest)
	if not AcceptanceBaseWalk.choose_station(base.runner.main, hub, HubDock.STATION):
		return "the hatch was not taken into use"
	var facing: float = (-hub.room.pilot_eye.basis.z).dot(-hub.hop.places.eye(hub.hop.at).basis.z)
	if not hub.walking.free_for(hub.hop) and facing < 0.99:
		return "the pilot uses the hatch with his back to it"
	var before: BaseCard = hub.visit.card
	if not AcceptanceBaseWalk.press_in_station(base.runner.main, hub, _row(HubDock.STATION, action)):
		return "the hatch offers no \"%s\": %s" % [action, hub.stations.texts()]
	return _watch_the_way(base, guest, func() -> bool: return hub.visit.card != before)


## Frames until `gone` and the room is clear again; "" or what went wrong: the room
## may move, and another base come, only under a full cover.
static func _watch_the_way(base: AcceptanceDrawnBase, guest: CoopLobbyGuest, gone: Callable) -> String:
	var hub: HubWiring = base.hub
	var seen: Transform3D = hub.room.transform
	var text: HubText = hub.text
	for frame: int in FRAMES_MAX:
		AcceptanceBasePilots.poll(base, guest)
		AcceptanceBaseWalk._frame(base.runner.main, {}, Vector2.ZERO)
		var cover: float = ROOM_CHECK.room_fade(hub.launching)
		if (hub.text != text or not hub.room.transform.is_equal_approx(seen)) and cover < 1.0:
			return "the base changed under a cover of %.2f" % cover
		seen = hub.room.transform
		text = hub.text
		if gone.call() and not hub.visit.changing() and cover <= 0.0:
			return ""
		if not hub.visit.changing():
			OS.delay_usec(100)  # Another lobby's message may still be on its way.
	return "the way took over %d frames" % FRAMES_MAX


static func _fly(base: AcceptanceDrawnBase, guest: CoopLobbyGuest, done: Callable) -> bool:
	for frame: int in FRAMES_MAX:
		AcceptanceBasePilots.poll(base, guest)
		AcceptanceBaseWalk._frame(base.runner.main, {}, Vector2.ZERO)
		if done.call():
			AcceptanceBaseWalk._frame(base.runner.main, {}, Vector2.ZERO)
			return true
		OS.delay_usec(500)
	return false


## What is wrong with the teammate's base as the pilot comes to it, or "".
static func _there_problem(hub: HubWiring) -> String:
	var problem: String = CARD_CHECK.shown_problem(hub, CARD_CHECK.made_up(hub.run.roles))
	if problem != "":
		return problem
	if not hub.room.pilot_eye.is_equal_approx(hub.hop.places.arrival_eye()):
		return "the pilot stands at %s, not at the hatch facing in" % hub.room.pilot_eye
	var sign: HubBaseSign = hub.dock.sign
	if not sign.visible or not sign.text.contains(TEAMMATE):
		return "no sign says whose base this is: \"%s\"" % sign.text
	return _hatch_says(hub, "sign_away")


static func _hatch_says(hub: HubWiring, key: String) -> String:
	var said: String = hub.stations.signs.sign_of(HubDock.STATION).text
	return "" if said == str(hub.dock.words[key]) else "the hatch's sign says \"%s\", not \"%s\"" % [said, hub.dock.words[key]]


## The pilot's own tile on the Co-op board ends with where he is, the word `key` (#3321).
static func _board_says(hub: HubWiring, key: String) -> String:
	var said: Array[String] = hub.stations.board_view("coop").item_texts("slot:0")
	var wanted: String = str(hub.coop.rows_maker.labels[key]).format({"name": TEAMMATE})
	return "" if not said.is_empty() and said[-1] == wanted else "the pilot's tile reads %s, not \"%s\"" % [said, wanted]


static func _row(station: String, action: String) -> Dictionary:
	return {"action": HubText.ACTION_OUTSIDE, "station": station, "do": action}


static func _own() -> Array[String]:
	return [FileAccess.get_file_as_string(PROFILE_FILE).sha256_text(), FileAccess.get_file_as_string(FITTING_FILE).sha256_text()]
