extends "res://tests/hub_visit_checks.gd"

## At another pilot's base nothing can be used or changed (#3293; COOP-7, MP-2,
## CMF-8): not by the stick, the aim, the walk or the hop, and whatever is
## pressed the pilot's own profile, fitting and waiting run stay byte for byte.
## The Co-op station, his own lobby, stays in use. Closing ends a visit.


## Every action a row of the hub has.
static func _actions() -> Array[Dictionary]:
	return [{"action": HubText.ACTION_CRAFT, "id": "ember_coil"}, {"action": HubText.ACTION_FIT, "slot": "primary[0]", "id": ""},
		{"action": HubText.ACTION_FIT, "slot": "primary[1]", "id": "needle_gun"},
		{"action": HubText.ACTION_MOVE, "slot": "primary[1]", "id": "needle_gun"}, {"action": HubText.ACTION_STRIP},
		{"action": HubText.ACTION_LAUNCH}, {"action": HubText.ACTION_LAUNCH_ASK}, {"action": HubText.ACTION_RESUME},
		{"action": HubText.ACTION_FACE, "face": HubLocker.LOCKER}, HubDoor.fly_action(""),
		{"action": HubFitBay.ACTION_SLOT, "slot": "primary[0]"}]


func test_the_stick_and_the_aim_offer_only_the_co_op_station_and_the_hatch() -> String:
	var problem: String = _open(1)
	var points: Dictionary[String, Vector3] = _hub.room.station_points()
	var all: Array[String] = _hub.stations.ids.duplicate()
	if problem == "":
		problem = _go(_card())
	for turn: int in all.size() + 2:
		_frame(Vector2.RIGHT)
		for frame: int in 150:
			_frame()
		if problem == "" and not (HubVisit.OFFERED + [_hub.hop.places.stand.id]).has(_hub.stations.chosen_id()):
			problem = "the stick chose %s" % _hub.stations.chosen_id()
		if problem == "" and _hub.hop.at != _hub.hop.places.index_of(_hub.stations.chosen_id()):
			problem = "the pilot was hopped to place %d" % _hub.hop.at
	while _hub.stations.at_stand:
		_frame(Vector2.RIGHT)
		_frame()
	points["launch"] = HubScreenMeasure.in_space_of(_hub.stations.door, _hub.room).origin
	for id: String in all:
		var before: String = _hub.stations.chosen_id()
		_aim(points[id])
		_frame()
		if problem == "" and _hub.stations.chosen_id() != (id if HubVisit.OFFERED.has(id) else before):
			problem = "pointing at %s chose %s" % [id, _hub.stations.chosen_id()]
		_press()
		if problem == "" and _hub.stations.in_use != "" and not HubVisit.OFFERED.has(_hub.stations.in_use):
			problem = "pointing at %s and A took %s into use" % [id, _hub.stations.in_use]
		if problem == "" and (not _hub.is_open() or _hub.launching.is_launching()):
			problem = "pointing at %s and A left the base" % id
		_hub.stations.in_use = ""
		_hub.text.leave_station()
		for frame: int in 200:
			_frame()  # Any hop is over.
	if problem == "" and not _hub.stations.door.texts().is_empty():
		problem = "the door offers %s" % [_hub.stations.door.texts()]
	if problem == "" and _hub.stations.signs.sign_of("launch").visible:
		problem = "the door's sign says %s" % _hub.stations.signs.sign_of("launch").text
	return _done(problem)


func test_walking_up_to_a_station_there_chooses_only_what_is_offered() -> String:
	var problem: String = _open(3)
	if problem == "":
		problem = _go(_card())
	for place: Dictionary in _hub.hop.places.places:
		var chosen: String = place["station"] if HubVisit.OFFERED.has(place["station"]) else _hub.stations.chosen_id()
		_hub.hop.walk.stand_at(_hub.hop.places.eye(_hub.hop.places.index_of(place["station"])))
		var eye: Transform3D = _hub.hop.eye()
		for frame: int in 3:
			_frame()
		if problem == "" and (_hub.stations.chosen_id() != chosen or _hub.hop.eye() != eye):
			problem = "by %s's spot %s is chosen" % [place["station"], _hub.stations.highlighted_id()]
	return _done(problem)


func test_nothing_pressed_there_changes_the_pilots_own_files() -> String:
	var problem: String = _open(1)
	var before: Array[PackedByteArray] = _bytes()
	var own: Array[String] = [_hub.run.profile.to_json(), _hub.fitting.to_json()]
	if problem == "" and before.any(func(each: PackedByteArray) -> bool: return each.is_empty()):
		problem = "a file is missing; the test proves nothing"
	var card: BaseCard = _card()
	var sent: BaseCard = _card()
	if problem == "":
		problem = _go(card)
	for id: String in HubStationPages.STATIONS:
		if HubVisit.OFFERED.has(id):
			continue
		_hub.text.choose_station(id)
		_hub.stations.in_use = "coop"
		_press()
		if problem == "" and (_hub.text.station != "" or not _hub.text.selected().is_empty() or _hub.text.press() != ""):
			problem = "station %s can be used" % id
		_hub.stations.in_use = ""
	for page: int in _hub.text.model.pages().size():
		_hub.text.turn_page(1)
		for row: int in _hub.text.rows().size():
			_hub.text.row = row
			if problem == "" and not _hub.text.selected().is_empty():
				problem = "page %s offers %s" % [_hub.text.page_id(), _hub.text.selected()]
	for action: Dictionary in _actions():
		HubPress.act(_hub.text, action)  # Even forced, it reaches only what was made from the card.
		_frame()
	if problem == "" and not card.equals(sent):
		problem = "the card itself was changed"
	if problem == "" and (not _hub.is_open() or _hub.launching.is_launching()):
		problem = "an action left the base"
	if problem == "":
		problem = _go(null)
	if problem == "" and [_hub.run.profile.to_json(), _hub.fitting.to_json()] != own:
		problem = "the pilot's profile or fitting changed"
	_hub.close()
	if problem == "" and _bytes() != before:
		problem = "a file on disk changed"
	return _done(problem)


func test_the_co_op_station_is_used_there_as_at_home() -> String:
	var problem: String = _open(1)
	_hub.coop.beacon_address = "127.0.0.1"
	_hub.coop.beacon_port = 9
	if problem == "":
		problem = _go(_card())
	_frame(Vector2.LEFT)  # From the hatch to the Co-op board.
	for frame: int in 200:
		_frame()
	_press()
	if problem == "" and _hub.stations.in_use != "coop":
		problem = "A took \"%s\" into use" % _hub.stations.in_use
	if problem == "" and (_hub.text.selected().is_empty() or _hub.stations.texts().size() < 2):
		problem = "the Co-op station offers nothing: %s" % [_hub.stations.texts()]
	if problem == "" and _hub.coop_ship() == "":
		problem = "the lobby gets no ship"
	var ship: String = _hub.coop_ship()
	_hub.coop.press(CoopStationRows.HOST)
	for frame: int in 5:
		_frame()
	if problem == "" and _hub.coop.screen() != CoopStationRows.LOBBY:
		problem = "no lobby was opened there: %s" % _hub.coop.screen()
	if problem == "":
		problem = _go(null)
	if problem == "" and (_hub.coop.screen() != CoopStationRows.LOBBY or _hub.coop_ship() != ship):
		problem = "going home left the lobby or changed the ship"
	return _done(problem)


func test_what_cannot_be_shown_is_refused_and_changes_nothing() -> String:
	var problem: String = _open(1, false)
	if _hub.show_base(_card()) == "":
		problem = "a visit began while the base still opened"
	if problem == "":
		problem = ROOM_CHECK.wait_for_arrival(_main, _hub)
	if problem == "" and _hub.show_base(BaseCard.failed("no card")) != "no card":
		problem = "a refused card was shown"
	if problem == "" and _hub.show_base(null) == "":
		problem = "a pilot at home was sent home"
	if problem == "" and (_hub.visit.changing() or _hub.launching.alpha() > 0.0):
		problem = "a refusal began a fade"
	if problem == "":
		problem = _hub.show_base(_card())
	if problem == "" and _hub.show_base(_card(2)) == "":
		problem = "a second visit began during the first one's fade"
	_hub.close()
	if problem == "" and _hub.show_base(_card()) == "":
		problem = "a closed base went visiting"
	return _done(problem)


func test_a_base_closed_on_a_visit_opens_as_the_pilots_own() -> String:
	var problem: String = _open(1)
	var before: Dictionary = _seen()
	for frames: int in [1000, 40]:  # Closed there, and on the way back.
		if problem == "":
			problem = _go(_card())
		if problem == "" and frames == 40:
			problem = _hub.show_base(null)
			for frame: int in frames:
				_frame()
		_hub.close()
		if problem == "" and (_hub.visit.card != null or _hub.visit.changing()):
			problem = "the visit outlived the base"
		_hub.open_for(_hub.run)
		if problem == "":
			problem = ROOM_CHECK.wait_for_arrival(_main, _hub)
		if problem == "" and _seen() != before:
			problem = "opened again it is %s, was %s" % [_seen(), before]
	return _done(problem)


func test_paused_it_holds_still_under_its_cover() -> String:
	var problem: String = _open(1)
	if problem == "":
		problem = _hub.show_base(_card())
	while not _hub.visit.working():
		_frame()
	var left: int = _hub.visit._steps.size()
	for frame: int in 30:
		_hub.update(true, Transform3D.IDENTITY, 0.1)
	if problem == "" and (_hub.visit._steps.size() != left or _hub.launching.alpha() < 1.0):
		problem = "the change went on while the game was paused"
	return _done(problem)
