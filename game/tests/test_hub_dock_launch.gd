extends "res://tests/hub_dock_checks.gd"

## Leaving and being interrupted at a teammate's base (#3294; COOP-7, MP-1, CMF-8,
## MP-2): Ready and the launch work as from home, with each pilot's own ship, the
## host home first (#3295), and so do the menu, a remark and the pause of a headset
## taken off.

const MENU: GDScript = preload("res://acceptance/checks/menu_at_base_check.gd")
const REMARKS: GDScript = preload("res://tests/remark_scene_checks.gd")

var _now: float = 100.0


func test_the_host_launches_from_a_teammates_base_with_every_pilots_own_ship() -> String:
	var problem: String = _open(1)
	var files: Array[PackedByteArray] = _bytes()
	if problem == "":
		problem = _host_two()
	if problem == "":
		problem = _through(HubDock.VISIT + "2")
	if problem == "" and not AcceptanceBaseWalk.choose_station(_main, _hub, "coop"):
		problem = "the Co-op board there is not taken into use"
	if problem == "" and not AcceptanceBaseWalk.press_in_station(_main, _hub, _row(CoopStationRows.READY)):
		problem = "Ready is not on the Co-op board there"
	for mate: CoopLobbyGuest in _mates:
		mate.set_ready(true)
	if problem == "" and not _until(func() -> bool: return _hub.coop.lobby.launch_problem() == ""):
		problem = "the team was never ready: %s" % _hub.coop.lobby.launch_problem()
	var own: String = _hub.coop_ship()
	var lobby: CoopLobby = _hub.coop.lobby
	if problem == "" and lobby.find(1).ship != own:
		problem = "the pilot flies another ship than his own"
	if problem == "" and own == CoopLobbyParty.ship():
		problem = "his ship is the plain one; the test proves nothing"
	if problem == "" and _hub.coop.press(CoopStationRows.LAUNCH) != "":
		problem = "the launch was refused"
	if problem == "" and not _until(func() -> bool: return _hub.launching.is_launching()):
		problem = "the launch never began"
	if problem == "" and (_hub.visit.card != null or _hub.dock.host_id != 0):
		problem = "the launch began in a teammate's base"
	if problem == "":
		problem = _leaves()
	if problem == "" and _bytes()[1] != files[1]:
		problem = "the launch changed the fitting"
	return _finish(problem)


func test_a_joiner_who_visits_is_launched_by_the_host() -> String:
	var problem: String = _open(3)
	if problem == "":
		problem = _join_a_host()
	if problem == "":
		problem = _through(HubDock.VISIT + "1")
	_hub.coop.press(CoopStationRows.READY)
	_other.set_ready(true)
	if problem == "" and not _until(func() -> bool: return _other.lobby.launch_problem() == ""):
		problem = "the team was never ready: %s" % _other.lobby.launch_problem()
	if problem == "" and _other.lobby.find(2).ship != _hub.coop_ship():
		problem = "the host has another ship for him"
	if problem == "":
		_other.lobby.launch(3294, 3294, 3)
		if not _until(func() -> bool: return _hub.launching.is_launching()):
			problem = "the host's launch never came: %s" % _hub.coop.join_problem
	if problem == "":
		problem = _leaves()
	return _finish(problem)


func test_the_menu_a_remark_and_the_headset_off_leave_the_visit_as_it_is() -> String:
	var problem: String = _open(3)
	if problem == "":
		problem = _host_two()
	if problem == "":
		problem = _through(HubDock.VISIT + "2")
	var before: Array = _visit_now()
	var menu: DevMenuWiring = _main.get("dev_menu")
	MENU.tap(_main)
	if problem == "" and not menu.is_open():
		problem = "the menu does not open there"
	MENU.frame(_main, {"buttons": {MENU.A: true}})
	MENU.frame(_main, {})
	while menu.is_open():
		menu.menu.close()
		_frame()
	if problem == "" and _visit_now() != before:
		problem = "after the menu it is %s, was %s" % [_visit_now(), before]
	var remarks: RemarkWiring = _main.get("remarks")
	REMARKS._clear()
	remarks.store = RemarkStore.new(REMARKS.FOLDER)
	remarks.recorder = ChecklistFakeRecorder.new()
	remarks.picture.grab = func() -> Variant: return Image.create(8, 8, false, Image.FORMAT_RGBA8)
	remarks.clock = func() -> float: return _now
	var kept: int = remarks.store.records.size()
	for frame: int in 78:
		_now += REMARKS.FRAME
		MENU.frame(_main, {"buttons": REMARKS.CHORD if frame < 72 else {}})
	if problem == "" and remarks.store.records.size() != kept + 1:
		problem = "no remark was kept there: %s" % remarks.error
	if problem == "" and _visit_now() != before:
		problem = "after the remark it is %s, was %s" % [_visit_now(), before]
	for frame: int in 60:
		for mate: CoopLobbyGuest in _mates:
			mate.poll()
		_hub.update(true, Transform3D.IDENTITY, 0.1)
	_frame()
	if problem == "" and _visit_now() != before:
		problem = "after the pause it is %s, was %s" % [_visit_now(), before]
	if problem == "":
		problem = _through(HubDock.HOME)
	REMARKS._clear()
	return _done(problem)


func _visit_now() -> Array:
	return [_hub.dock.host_id, _hub.visit.card, _hub.stations.chosen_id(), _hub.stations.in_use, _hub.room.pilot_eye,
		_hub.dock.sign.text, _hub.is_open(), _hub.launching.is_launching()]


## Frames until the launch has left the base; once it has begun he goes nowhere.
func _leaves() -> String:
	var there: BaseCard = _hub.visit.card
	for frame: int in ceili(AcceptanceBaseWalk.LAUNCH_SECONDS / AcceptanceBaseWalk.FRAME):
		if _hub.is_open() and (_hub.visit.card != there or _hub.visit.changing()):
			return "he was taken elsewhere during the launch"
		_other.poll(0.0)
		_frame()
		if not _hub.is_open():
			return "" if (_main.get("level_start") as LevelStart).coop_flown != null else "the base closed and no co-op level is flown"
	return "the launch never left"


func _finish(problem: String) -> String:
	var level_start: LevelStart = _main.get("level_start")
	for flight: CoopFlight in [level_start.coop, level_start.coop_flown]:
		if flight != null:
			flight.stop()
	return _done(problem)


static func _row(action: String) -> Dictionary:
	return {"action": HubText.ACTION_OUTSIDE, "station": "coop", "do": action}
