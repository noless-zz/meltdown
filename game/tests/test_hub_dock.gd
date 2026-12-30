extends "res://tests/hub_dock_checks.gd"

## The dock hatch in the main scene (#3294; COOP-7, MP-1, MP-4, CMF-3, CMF-8):
## what it offers and says, the way to a teammate's base, on to another and home
## on a hopping and on a walking preset, and home with the reason when there is
## nobody to visit any more. Over 127.0.0.1.


func test_it_is_closed_until_a_teammate_with_a_card_is_in_the_lobby() -> String:
	var problem: String = _open(1)
	if problem == "":
		problem = _shows("sign_closed", ["no_lobby"])
	_hub.coop.press(CoopStationRows.HOST)
	_frame()
	if problem == "":
		problem = _shows("sign_closed", ["nobody_else"])
	var mate: CoopLobbyGuest = _join(PackedByteArray())
	if problem == "" and not _until(func() -> bool: return _hub.coop.lobby.players.size() == 2):
		problem = "the teammate never came in"
	_frame()
	if problem == "":
		problem = _shows("sign_closed", ["on_its_way:Pilot 2"])
	mate.offer_card(_bytes_of(_card()), _hub.coop.cards.problem)
	if problem == "" and not _has_card(2):
		problem = "the teammate's card never came"
	if problem == "":
		problem = _shows("sign_open", ["visit:Pilot 2"])
	_join(CoopLobbyParty.plain(9))  # No base card.
	if problem == "" and not _until(func() -> bool: return _hub.coop.lobby.cards.state(3) == CoopLobbyCards.REFUSED):
		problem = "the broken card never came"
	_frame()
	if problem == "":
		problem = _shows("sign_open", ["visit:Pilot 2", "cannot:Pilot 3"])
	return _done(problem)


func test_from_one_base_to_the_next_and_home() -> String:
	for preset: int in [1, 3]:
		var problem: String = _open(preset)
		if problem == "":
			problem = _host_two()
		if problem == "":
			problem = _through(HubDock.VISIT + "2")
		if problem == "":
			problem = Check.shown_problem(_hub, _card(4))
		if problem == "":
			problem = _shows("sign_away", ["home", "visit:Pilot 3"], "Pilot 2")
		if problem == "":
			problem = _through(HubDock.VISIT + "3")
		if problem == "":
			problem = Check.shown_problem(_hub, _card(9))
		if problem == "":
			problem = _shows("sign_away", ["home", "visit:Pilot 2"], "Pilot 3")
		if problem == "":
			problem = _through(HubDock.HOME)
		if problem == "" and (_hub.visit.card != null or _hub.dock.sign.visible):
			problem = "home again the sign says \"%s\"" % _hub.dock.sign.text
		if problem == "":
			problem = _shows("sign_open", ["visit:Pilot 2", "visit:Pilot 3"])
		problem = _done(problem)
		if problem != "":
			return "preset %d: %s" % [preset, problem]
	return ""


func test_he_uses_the_hatch_face_to_face_after_he_came_through_it() -> String:
	for preset: int in [1, 3]:
		var problem: String = _open(preset)
		if problem == "":
			problem = _host_two()
		if problem == "":
			problem = _through(HubDock.VISIT + "2")
		var hatch: Transform3D = _hub.hop.places.eye(_hub.hop.places.arrival)
		if problem == "" and _hub.room.pilot_eye.basis.z.dot(hatch.basis.z) > -0.9:
			problem = "he comes in facing the hatch"
		var seen: Transform3D = _hub.room.pilot_eye
		_press()
		for frame: int in 200:
			_frame()
			if problem == "" and _hub.room.pilot_eye != seen and _hub.launching.alpha() < 1.0:
				problem = "he was turned under a cover of %.2f" % _hub.launching.alpha()
			seen = _hub.room.pilot_eye
		if problem == "" and (_hub.stations.in_use != HubDock.STATION or not seen.is_equal_approx(hatch)):
			problem = "with \"%s\" in use he stands at %s" % [_hub.stations.in_use, seen]
		if problem == "" and _hub.dock.sign.visible:
			problem = "the room's sign shows beside a station in use"
		problem = _done(problem)
		if problem != "":
			return "preset %d: %s" % [preset, problem]
	return ""


func test_a_teammate_who_leaves_sends_him_home_and_another_does_not() -> String:
	var problem: String = _open(3)
	if problem == "":
		problem = _host_two()
	if problem == "":
		problem = _through(HubDock.VISIT + "2")
	_mates[1].stop()
	if problem == "" and not _until(func() -> bool: return _hub.coop.lobby.players.size() == 2):
		problem = "the third pilot never left"
	for frame: int in 60:
		_frame()
	if problem == "" and (_hub.visit.card == null or _hub.visit.changing()):
		problem = "another pilot's leaving sent him home"
	_mates[0].stop()
	if problem == "":
		problem = _sent_home("teammate_left", {"name": "Pilot 2"})
	for frame: int in ceili(_hub.dock.notice_seconds * 72.0) + 5:
		_frame()
	if problem == "" and _hub.dock.sign.visible:
		problem = "the reason stays for good"
	return _done(problem)


func test_leaving_the_lobby_or_opening_another_sends_him_home() -> String:
	var problem: String = _open(1)
	if problem == "":
		problem = _host_two()
	if problem == "":
		problem = _through(HubDock.VISIT + "2")
	_hub.coop.press(CoopStationRows.LEAVE)
	_hub.coop.press(CoopStationRows.HOST)  # Before the hatch looks: it has the old ids again.
	if problem == "":
		problem = _sent_home("you_left", {})
	return _done(problem)


func test_a_lobby_that_closes_sends_the_joiner_home_with_the_reason() -> String:
	var problem: String = _open(3)
	if problem == "":
		problem = _join_a_host()
	if problem == "":
		problem = _through(HubDock.VISIT + "1")
	if problem == "":
		problem = Check.shown_problem(_hub, _card(7))
	_other.stop()
	if problem == "" and not _until(func() -> bool: return _hub.coop.lobby == null):
		problem = "the joiner never read that the lobby closed"
	if problem == "" and _hub.coop.join_problem == "":
		problem = "the lobby gives no reason; the test proves nothing"
	if problem == "":
		problem = _sent_home("lobby_closed", {"reason": _hub.coop.join_problem})
	return _done(problem)


func test_a_closed_base_opens_at_home() -> String:
	var problem: String = _open(1)
	if problem == "":
		problem = _host_two()
	if problem == "":
		problem = _through(HubDock.VISIT + "2")
	_hub.close()
	_hub.open_for(_hub.run)
	if problem == "":
		problem = ROOM_CHECK.wait_for_arrival(_main, _hub)
	if problem == "" and (_hub.dock.host_id != 0 or _hub.dock.sign.visible or _hub.visit.card != null):
		problem = "the base opens on player %d's" % _hub.dock.host_id
	if problem == "":
		problem = _shows("sign_closed", ["no_lobby"])
	return _done(problem)
