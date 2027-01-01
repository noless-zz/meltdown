extends "res://tests/hub_renewal_checks.gd"

## The base after a deal at the transfer terminal (#3338; COOP-8, COOP-7, CRW-1, CRW-2,
## CRW-5, PRF-2, CMF-8): at home and on a visit it shows who came and not who went, in the
## dark and without closing, and every station reads what there is now.

const FULL_HALL: int = 1000
## More than the steps a deal leaves, one a call: only after the last of them is the tavern due.
const FOLLOWS: int = 10
const GET_TWO: Array[String] = [HubTransfer.MINERS, "kind:reactor_hand:3", HubTransfer.MORE, HubTransfer.MORE,
	HubTransfer.BACK, HubTransfer.BACK, HubTransfer.COMPONENTS, "kind:core_glass:0", HubTransfer.TEN_MORE]


func _give_one() -> Array[String]:
	return [HubTransfer.MINERS, "kind:%s:1" % _hub.run.roles.ids[2], HubTransfer.MORE, HubTransfer.BACK, HubTransfer.BACK]


func test_at_home_the_base_has_who_came_and_not_who_went() -> String:
	for preset: int in [1, 3]:
		var problem: String = _at_home(preset)
		if problem != "":
			return "preset %d: %s" % [preset, problem]
	return ""


func _at_home(preset: int) -> String:
	var problem: String = _open(preset)
	var profile: Profile = _hub.run.profile
	if problem == "":
		problem = _stale()
	var board: String = _board()
	if problem == "":
		problem = _meet(1)
	if problem == "":
		problem = _agree(_give_one(), GET_TWO)
	if problem == "":
		problem = _until_shown(4)
	if problem == "":
		problem = _reads([CoopDealWords.of(CoopDealWords.DONE, "Pilot 2")])
	if problem == "" and _hub.room.crowd.shown_roles != CrewRoster.roles_of(profile):
		problem = "in the tavern are %s" % [_hub.room.crowd.shown_roles]
	if problem == "" and _hub.room.crowd.shown_ranks != CrewRoster.ranks_of(profile):
		problem = "their ranks are %s" % [_hub.room.crowd.shown_ranks]
	if problem == "" and _hub.stories.told[3] != str(profile.crew[3].get(Profile.CREW_STORY, "none")):
		problem = "who came tells \"%s\"" % _hub.stories.told[3]
	if problem == "" and _board() == board:
		problem = "the Crew board shows the crew from before"
	if problem == "":
		problem = _stale()
	return _done(problem)


func test_a_visitor_sees_the_hosts_base_change_and_his_own_at_home() -> String:
	var problem: String = _open(1)
	if problem == "":
		problem = _meet(1)
	_stand(0, 2)  # He is at home, and the scene's pilot visits him.
	if problem == "" and not _has_card(2):
		problem = "his card never came"
	if problem == "":
		problem = _through(HubDock.VISIT + "2")
	if problem == "" and not _until(func() -> bool: return _hub.transfer.others().size() == 1):
		problem = "the lobby never had them in one base"
	_run(40)
	var theirs: Profile = _others[0].level_start.run.profile
	if problem == "":
		problem = _agree(_give_one(), GET_TWO)
	if problem == "":
		problem = _until_shown(5)
	if problem == "":
		problem = Check.shown_problem(_hub, _others[0].hub.base_card())
	if problem == "" and _hub.room.crowd.shown_roles != CrewRoster.roles_of(theirs):
		problem = "in the tavern there are %s" % [_hub.room.crowd.shown_roles]
	if problem == "":
		problem = _stale()
	AcceptanceBaseWalk.leave_station(_main, _hub)
	if problem == "" and not AcceptanceBaseWalk.choose_station(_main, _hub, HubDock.STATION):
		problem = "the hatch was not taken into use"
	_hub.dock.press(HubDock.HOME)
	var fades: int = 0
	for frame: int in AFTER_MAX:
		var was: HubVisit.Phase = _hub.visit.phase
		_step()
		fades += 1 if _hub.visit.phase == HubVisit.Phase.OUT and was != HubVisit.Phase.OUT else 0
	if problem == "" and fades != 1:
		problem = "the view went dark %d times on the way home" % fades
	if problem == "":
		problem = Check.shown_problem(_hub, _hub.base_card())
	if problem == "" and _hub.room.crowd.shown() != 4:
		problem = "at home are %d miners" % _hub.room.crowd.shown()
	return _done(problem)


func test_a_deal_of_components_alone_covers_nothing() -> String:
	var problem: String = _open(1)
	if problem == "":
		problem = _meet(1)
	if problem == "":
		problem = _agree([], [HubTransfer.COMPONENTS, "kind:core_glass:0", HubTransfer.TEN_MORE] as Array[String])
	for frame: int in 300:
		_step()
		OS.delay_usec(200)
		if problem == "" and _hub.launching.alpha() > 0.0:
			problem = "the view went dark"
	if problem == "" and _hub.run.profile.count_of("core_glass") != 10:
		problem = "nothing was handed over"
	if problem == "":
		problem = _stale()
	return _done(problem)


func test_a_press_in_the_dark_does_nothing() -> String:
	var problem: String = _open(1)
	if problem == "":
		problem = _meet(1)
	if problem == "":
		problem = _agree(_give_one(), [])
	if problem == "" and not _until(_hub.visit.changing):
		problem = "the tavern is never drawn again"
	var changing: bool = true
	while changing:  # Held from the first dark frame until after the last.
		changing = _hub.visit.changing()
		_frame(Vector2.ZERO, true)
	_frame(Vector2.ZERO, true)
	if problem == "" and _hub.transfer.screen() != HubTransfer.NEWS:
		problem = "the press in the dark read the news"
	_frame()
	_press()
	if problem == "" and _hub.transfer.screen() == HubTransfer.NEWS:
		problem = "a press after it does nothing"
	return _done(problem)


## The longest frames themselves are in the pull request.
func test_a_full_hall_is_drawn_a_part_a_frame() -> String:
	var problem: String = _open(1, false)
	for i: int in FULL_HALL - 3:
		_hub.run.profile.crew.append({Profile.CREW_ID: "crew-%d" % (i + 10), Profile.CREW_ROLE: _hub.run.roles.ids[i % 4],
			Profile.CREW_RANK: 1})
	_hub.close()
	if problem == "" and not _hub.open_for(_hub.run):
		problem = "the base did not open"
	_hub.room.crowd.settle()
	if problem == "":
		problem = ROOM_CHECK.wait_for_arrival(_main, _hub)
	if problem == "":
		problem = _meet(1)
	if problem == "":
		problem = _agree(_give_one(), [])
	var crowd: HubTavernCrowd = _hub.room.crowd
	var written: int = crowd.writes.written_total
	while problem == "" and not _hub.visit.changing():
		_step()
	var most: int = 0
	while problem == "" and _hub.visit.changing():
		var steps: int = _hub.visit._steps.size()
		_step()
		if steps - _hub.visit._steps.size() > 1:
			problem = "one frame did %d steps" % (steps - _hub.visit._steps.size())
		most = maxi(most, crowd.writes.written_total - written)
		written = crowd.writes.written_total
	if problem == "" and most > crowd.spec.hall.instances_per_frame:
		problem = "one frame drew %d miners" % most
	if problem == "" and crowd.shown() != FULL_HALL - 1:
		problem = "the hall shows %d" % crowd.shown()
	if problem == "":
		problem = _stale()
	return _done(problem)


func test_a_team_called_together_does_not_wait_for_the_tavern() -> String:
	var problem: String = _open(1)
	if problem == "":
		problem = _meet(1)
	if problem == "":
		problem = _agree(_give_one(), [])
	if problem == "" and not _until(func() -> bool: return _hub.run.profile.crew.size() == 2 and _hub.transfer.news() != ""):
		problem = "nothing was handed over"
	_hub.coop.lobby.gather.on = true
	for call: int in FOLLOWS:
		_hub.renewal.follow(_hub)
	if problem == "" and _hub.visit.changing():
		problem = "the view goes dark as the team leaves"
	if problem == "" and (not _hub.renewal._steps.is_empty() or _hub.renewal._seated):
		problem = "the tavern was not yet due, so this shows nothing"
	_hub.coop.lobby.gather.on = false
	if problem == "":
		problem = _until_shown(2)
	return _done(problem)
