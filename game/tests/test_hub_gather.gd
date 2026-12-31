extends "res://tests/hub_dock_checks.gd"

## The team's coming together before a launch, for one base and scripted teammates
## (#3295; COOP-7, MP-1, MP-8, CMF-8): how long the host waits and for whom, where a
## joiner goes when the host launches, and home with the reason when it is called off.


func test_the_host_waits_two_seconds_at_most_for_a_pilot_who_never_comes() -> String:
	var problem: String = _open(1)
	if problem == "":
		problem = _host_two()
	_mates[1].lobby.gather.with_host = false  # As one whose card of the host never came.
	if problem == "":
		problem = _all_ready()
	if problem == "":
		problem = _hub.coop.press(CoopStationRows.LAUNCH)
	if problem == "" and not _row_says("gathering"):
		problem = "the Launch row does not say that the team is coming"
	var refused: CoopLobbyGuest = _join(PackedByteArray())
	if problem == "" and not _until(func() -> bool: return refused.problem != ""):
		problem = "a newcomer was let in while the team came together"
	if problem == "" and _hub.launching.is_launching():
		problem = "the launch began without waiting"
	var waited: float = _hub.gather.waited
	var frames: int = 0
	while problem == "" and not _hub.launching.is_launching():
		_step()
		frames += 1
		if frames > 300:
			problem = "the launch never began"
	waited += frames * AcceptanceAimProbe.FRAME
	if problem == "" and (waited < HubDock.GATHER_MAX - 0.05 or waited > HubDock.GATHER_MAX + 0.05):
		problem = "the host waited %.2f s" % waited
	return _stop_flight(problem)


func test_nobody_is_waited_for_when_all_are_there() -> String:
	var problem: String = _open(1)
	if problem == "":
		problem = _host_two()
	if problem == "":
		problem = _all_ready()
	if problem == "":
		problem = _hub.coop.press(CoopStationRows.LAUNCH)
	if problem == "" and not _until(func() -> bool: return _hub.launching.is_launching()):
		problem = "the launch never began"
	if problem == "" and _hub.gather.waited > 0.5:
		problem = "the host waited %.2f s for a team that was there" % _hub.gather.waited
	return _stop_flight(problem)


func test_a_joiner_is_brought_to_the_host_and_home_again_when_it_is_off() -> String:
	for preset: int in [1, 3]:
		var problem: String = _open(preset)
		if problem == "":
			problem = _join_a_host()
		_other.gather(true)
		if problem == "" and not _until(func() -> bool: return _hub.visit.changing()):
			problem = "the host's launch did not bring him"
		if problem == "" and _other.lobby.gather.all_here(_other.lobby):
			problem = "he answered on his way"
		if problem == "":
			problem = _way_over()
		if problem == "":
			problem = Check.shown_problem(_hub, _card(7))
		if problem == "" and not _until(func() -> bool: return _other.lobby.gather.all_here(_other.lobby)):
			problem = "the host never heard that he is there"
		_hub.dock.press(HubDock.HOME)
		for frame: int in 20:
			_step()
		if problem == "" and (_hub.visit.changing() or _hub.dock.host_id != 1):
			problem = "the hatch led him away from the launch"
		_other.gather(false, "Pilot 3 is not ready")
		if problem == "":
			problem = _sent_home("no_launch", {"reason": "Pilot 3 is not ready"})
		if problem == "" and _hub.coop.screen() != CoopStationRows.LOBBY:
			problem = "he is no longer in the lobby"
		_other.gather(true)
		if problem == "" and _other.lobby.gather.all_here(_other.lobby):
			problem = "his answer to the launch before counts for the next"
		if problem == "" and not _until(func() -> bool: return _other.lobby.gather.all_here(_other.lobby)):
			problem = "the next launch waits for him in vain"
		problem = _done(problem)
		if problem != "":
			return "preset %d: %s" % [preset, problem]
	return ""


func test_a_joiner_without_the_hosts_card_stays_until_it_comes() -> String:
	var problem: String = _open(1)
	if problem == "":
		problem = _other.start("Pilot", CoopLobbyParty.ship(), 0, "127.0.0.1", "127.0.0.1", 9)
	_hub.coop.press("%s127.0.0.1:%d" % [CoopStationRows.JOIN_LAN, _other.port])
	if problem == "" and not _until(func() -> bool: return _hub.coop.lobby != null):
		problem = "he never got in"
	_other.gather(true)
	for frame: int in 40:
		_step()
		OS.delay_usec(300)
	if problem == "" and (_hub.visit.changing() or _hub.dock.host_id != 0 or _other.lobby.gather.all_here(_other.lobby)):
		problem = "without a card he went somewhere, or said that he is there"
	_other.offer_card(_bytes_of(_card(7)), Callable())
	if problem == "" and not _until(func() -> bool: return _other.lobby.gather.all_here(_other.lobby)):
		problem = "he did not come once the card was there"
	if problem == "" and _hub.dock.host_id != 1:
		problem = "he said that he is there from player %d's base" % _hub.dock.host_id
	return _done(problem)


func test_a_joiner_who_can_never_see_the_hosts_base_answers_from_home() -> String:
	var problem: String = _open(1)
	if problem == "":
		problem = _other.start("Pilot", CoopLobbyParty.ship(), 0, "127.0.0.1", "127.0.0.1", 9)
	_other.offer_card(CoopLobbyParty.plain(9), Callable())
	_hub.coop.press("%s127.0.0.1:%d" % [CoopStationRows.JOIN_LAN, _other.port])
	if problem == "" and not _until(func() -> bool:
			return _hub.coop.lobby != null and _hub.coop.lobby.cards.state(1) == CoopLobbyCards.REFUSED):
		problem = "the broken card never came"
	_other.gather(true)
	if problem == "" and not _until(func() -> bool: return _other.lobby.gather.all_here(_other.lobby)):
		problem = "the host waits for one who can never come"
	if problem == "" and (_hub.dock.host_id != 0 or _hub.visit.changing()):
		problem = "he went to a base that cannot be shown"
	return _done(problem)


func test_a_launch_that_fails_leaves_the_host_home_in_his_lobby_with_the_reason() -> String:
	for away: bool in [true, false]:
		var problem: String = _open(3)
		if problem == "":
			problem = _host_two()
		if problem == "" and away:
			problem = _through(HubDock.VISIT + "2")
		if problem == "" and not AcceptanceBaseWalk.choose_station(_main, _hub, "coop"):
			problem = "the Co-op board is not taken into use"
		if problem == "":
			problem = _all_ready()
		_mates[0].lobby.gather.with_host = false
		if problem == "":
			problem = _hub.coop.press(CoopStationRows.LAUNCH)
		for frame: int in 10:
			_step()
		_mates[1].set_ready(false)
		var reason: String = "waiting for Pilot 3 to be ready"
		if problem == "" and not _until(func() -> bool: return not _hub.coop.lobby.gather.on):
			problem = "the launch was never called off"
		for frame: int in 150:
			_step()
		if problem == "" and (_hub.launching.is_launching() or _hub.coop.lobby_host == null or not _row_says("launch")):
			problem = "the lobby is not as before the launch"
		if problem == "" and (_hub.visit.card != null or _hub.visit.changing() or _hub.dock.host_id != 0):
			problem = "the host is not at home"
		if problem == "" and _mates.any(func(mate: CoopLobbyGuest) -> bool: return mate.lobby.gather.refusal != reason):
			problem = "a teammate was told \"%s\"" % _mates[0].lobby.gather.refusal
		var read: String = _hub.dock.sign.text if away else _hub.stations.reason_text()
		if problem == "" and (not read.contains(reason) or _hub.dock.sign.visible != away):
			problem = "he reads \"%s\"" % read
		problem = _done(problem)
		if problem != "":
			return "%s: %s" % ["away" if away else "at home", problem]
	return ""


func _all_ready() -> String:
	_hub.coop.press(CoopStationRows.READY)
	for mate: CoopLobbyGuest in _mates:
		mate.set_ready(true)
	return "" if _until(func() -> bool: return _hub.coop.lobby.launch_problem() == "") else "the team was never ready"


func _row_says(label: String) -> bool:
	return _hub.coop.rows().any(func(row: Dictionary) -> bool: return row["text"] == _hub.coop.rows_maker.labels[label])


func _stop_flight(problem: String) -> String:
	var level_start: LevelStart = _main.get("level_start")
	if level_start.coop != null:
		level_start.coop.stop()
	return _done(problem)
