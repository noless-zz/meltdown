extends "res://tests/hub_visit_checks.gd"

## Another pilot's base shown in the home base's room (#3293; COOP-7, CRW-2,
## CRW-5, CMF-3, CMF-8, PRF-2): his miners, ship and logbook under one fade, the
## pilot's own again as it was, a step a frame, and nothing left behind.

const VISITS: int = 20
const FULL_HALL: int = 1000


func test_a_visit_shows_the_card_and_home_is_as_it_was() -> String:
	var problem: String = _open(1)
	_at_the_dock()
	var own: HubText = _hub.text
	var before: Dictionary = _seen()
	if problem == "":
		problem = _go(_card())
	if problem == "":
		problem = Check.shown_problem(_hub, _card())
	if problem == "" and (_hub.visit.card == null or _hub.text == own):
		problem = "the visit does not say whose base it is"
	if problem == "" and _hub.stations.board_view("crew").items.keys() == before["crew"]:
		problem = "the Crew board still shows the pilot's own crew"
	if problem == "":
		problem = _go(null)
	if problem == "" and (_hub.text != own or _hub.visit.card != null):
		problem = "home again it is not the pilot's own text"
	var after: Dictionary = _seen()
	for key: String in before:
		if problem == "" and before[key] != after[key]:
			problem = "%s was %s and is %s" % [key, before[key], after[key]]
	return _done(problem)


func test_from_one_visit_straight_to_another_and_home() -> String:
	var problem: String = _open(3)
	_at_the_dock()
	var before: Dictionary = _seen()
	for miners: int in [40, 0]:
		if problem == "":
			problem = _go(_card(miners))
		if problem == "":
			problem = Check.shown_problem(_hub, _card(miners))
		if problem == "" and _hub.hop.eye() != before["eye"]:
			problem = "a pilot who walks stands at %s" % _hub.hop.eye()
	if problem == "":
		problem = _go(null)
	if problem == "" and _seen() != before:
		problem = "home is %s, was %s" % [_seen(), before]
	return _done(problem)


func test_the_pilot_comes_to_the_hatch_facing_in_there_and_home() -> String:
	var problem: String = ""
	for preset: int in [1, 3]:
		problem = _open(preset)
		_frame(Vector2.LEFT if preset == 1 else Vector2.ZERO)  # To the tavern, where he can hop.
		for frame: int in 200:
			_frame()
		var hatch: Transform3D = _hub.hop.places.eye(_hub.hop.places.index_of(HubDock.STATION))
		if problem == "" and _hub.stations.chosen_id() == HubDock.STATION:
			problem = "he is at the hatch already; the test proves nothing"
		for card: BaseCard in [_card(), null] as Array[BaseCard]:
			if problem == "":
				problem = _go(card)
			var eye: Transform3D = _hub.room.pilot_eye
			if problem == "" and _hub.stations.chosen_id() != HubDock.STATION:
				problem = "%s is chosen" % _hub.stations.chosen_id()
			elif problem == "" and (not eye.origin.is_equal_approx(hatch.origin) or eye.basis.z.dot(hatch.basis.z) > -0.9):
				problem = "he stands at %s, the hatch's place is %s" % [eye, hatch]
		if problem != "":
			return _done("preset %d: %s" % [preset, problem])
		_done("")
	return ""


func test_a_miner_there_tells_his_own_story_to_the_visitor() -> String:
	var problem: String = _open(1)
	var card: BaseCard = _card()
	if problem == "":
		problem = _go(card)
	for stop: int in 2:  # From the hatch past the transfer terminal to the tavern's stand.
		_frame(Vector2.RIGHT)
		for frame: int in 200:
			_frame()
	if problem == "" and not _hub.stations.at_stand:
		problem = "the tavern is no stop at another base"
	var told: int = 0
	var words: Array[String] = card.stories(CrewStories.shipped(_hub.run.roles))
	for miner: int in _hub.room.crowd.shown():
		_aim(_hub.stories.finder.chest(miner))
		for frame: int in 72:
			_frame()
		var shown: int = _hub.stories.shown
		if shown >= 0:
			told += 1
			if problem == "" and _hub.stories.sign.words() != words[shown]:
				problem = "miner %d tells \"%s\"" % [shown, _hub.stories.sign.words()]
	if problem == "" and told == 0:
		problem = "no miner could be asked"
	return _done(problem)


## The longest frames themselves are measured by the acceptance check.
func test_the_change_is_a_step_a_frame_under_a_full_cover() -> String:
	var problem: String = _open(1)
	if problem == "":
		problem = _hub.show_base(_card(FULL_HALL))
	var crowd: HubTavernCrowd = _hub.room.crowd
	var steps: int = _hub.visit._steps.size()
	var written: int = crowd.writes.written_total
	var changes: int = 0
	while problem == "" and _hub.visit.changing() and changes < Check.FRAMES_MAX:
		var left: int = _hub.visit._steps.size()
		var before: Array = [crowd.shown_roles, _hub.stories.told, _hub.stations.billboard.shown, _hub.text]
		var was_working: bool = _hub.visit.working()
		_frame()
		var now: Array = [crowd.shown_roles, _hub.stories.told, _hub.stations.billboard.shown, _hub.text]
		var differ: int = 0
		for i: int in now.size():
			differ += 0 if now[i] == before[i] else 1
		if left - _hub.visit._steps.size() > 1 or differ > 1:
			problem = "one frame did %d steps and changed %d things" % [left - _hub.visit._steps.size(), differ]
		elif crowd.writes.written_total - written > crowd.spec.hall.instances_per_frame:
			problem = "one frame drew %d miners" % (crowd.writes.written_total - written)
		elif (differ > 0 or was_working and _hub.visit.working()) and _hub.launching.alpha() < 1.0:
			problem = "the base changed under a cover of %.2f" % _hub.launching.alpha()
		elif _hub.launching.alpha() < 1.0 and not crowd.settled():
			problem = "the room shows before its miners are drawn"
		written = crowd.writes.written_total
		changes += 1
	if problem == "" and (steps < 5 or crowd.shown() != FULL_HALL or changes < steps):
		problem = "%d steps in %d frames showed %d miners" % [steps, changes, crowd.shown()]
	return _done(problem)


## The view goes dark over the fade's own time, never at a stroke (CMF-8).
func test_the_view_goes_dark_little_by_little_and_comes_back_so() -> String:
	var problem: String = _open(1)
	if problem == "":
		problem = _hub.show_base(_card())
	var fade: LaunchFade = _hub.launching.fade
	var most: Dictionary[HubVisit.Phase, float] = {
		HubVisit.Phase.OUT: AcceptanceAimProbe.FRAME / fade.fade_out_seconds,
		HubVisit.Phase.IN: AcceptanceAimProbe.FRAME / fade.fade_in_seconds}
	var between: Dictionary[HubVisit.Phase, int] = {HubVisit.Phase.OUT: 0, HubVisit.Phase.IN: 0}
	var cover: float = _hub.launching.alpha()
	for frame: int in Check.FRAMES_MAX:
		if problem != "" or not _hub.visit.changing():
			break
		var phase: HubVisit.Phase = _hub.visit.phase
		_frame()
		var now: float = _hub.launching.alpha()
		if now > 0.0 and now < 1.0 and between.has(phase):
			between[phase] += 1
		if absf(now - cover) > float(most.get(phase, 0.0)) + 0.001:
			problem = "one frame took the cover from %.2f to %.2f" % [cover, now]
		cover = now
	for phase: HubVisit.Phase in between:
		if problem == "" and between[phase] < int(1.0 / most[phase]) - 2:
			problem = "phase %d was partly dark for %d frames" % [phase, between[phase]]
	return _done(problem)


func test_twenty_visits_leave_no_node_and_no_picture() -> String:
	var problem: String = _open(1)
	var before: Dictionary = HubCensus.take(_hub.room)
	var nodes: int = 0
	for visit: int in VISITS:
		for card: BaseCard in [_card(5 + visit * 3), null] as Array[BaseCard]:
			if problem == "":
				problem = _go(card)
		var after: Dictionary = HubCensus.take(_hub.room)
		for kind: String in HubCensus.KINDS:
			var had: int = (before[kind] as Dictionary).size()
			var has: int = (after[kind] as Dictionary).size()
			if problem == "" and has != had:
				problem = "after visit %d there are %d %s, before there were %d" % [visit + 1, has, kind, had]
		var all: int = _main.find_children("*", "", true, false).size()
		if problem == "" and visit > 0 and all != nodes:
			problem = "visit %d left %d nodes more in the scene" % [visit + 1, all - nodes]
		nodes = all
	var opened: Dictionary = HubCensus.take(_hub.room)
	if problem == "" and not HubStationSelect.select(_hub.stations, "crew"):
		problem = "the Crew station is not used again"
	for frame: int in 60:
		_frame()
	if problem == "" and HubCensus.total(HubCensus.made(opened, HubCensus.take(_hub.room))) > 0:
		problem = "a station used after the visits makes its pictures anew"
	return _done(problem)
