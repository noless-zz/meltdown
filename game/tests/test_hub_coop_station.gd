extends RefCounted

## The Co-op station in the base (#2297 part 2, MP-4, MP-5, CRW-2): the hub
## text takes its title and rows from `CoopStation` (`HubOutside`), A on its
## rows works its screens, letter pad and lobby, a change from the network is
## shown without a press, and none of it fires the solo launch or changes the
## profile, the fitting or the simulation (MP-2, ARC-3).

const ROLES_PATH: String = "res://data/crew/roles.json"
const SHIP_PATH: String = "res://data/ships/default_ship.json"
const WEAPON_DIR: String = "res://data/weapons"


func test_the_station_shows_the_co_op_rows_and_its_screens() -> String:
	var hub: HubText = _hub()
	var coop: CoopStation = _station()
	hub.outside["coop"] = coop
	hub.choose_station("coop")
	if hub.lines() != ["Co-op", "Host a game", "Join with a room code", "On this network",
			"No games heard on this network yet"]:
		return "the first screen reads %s" % [hub.lines()]
	if hub.selected() != {"action": HubText.ACTION_OUTSIDE, "station": "coop", "do": CoopStationRows.HOST}:
		return "the first row does %s" % hub.selected()
	hub.move(1)
	hub.press()
	if coop.screen() != CoopStationRows.TYPING or hub.selected()["do"] != CoopStationRows.BACK:
		return "the pad opened on %s, %s" % [coop.screen(), hub.selected()]
	hub.move(1)  # The first key, the first colour.
	hub.press()
	var first: String = coop.rows_maker.colours.names_of([0] as Array[int])
	var want: Array[int] = [0]
	if coop.pad.typed != want:
		return "typed %s on %s" % [coop.pad.typed, hub.selected()]
	if not hub.lines()[1].begins_with("Code %s, _" % first):
		return "the pad shows %s" % hub.lines()[1]
	hub.move(-1)
	hub.press()
	if coop.screen() != CoopStationRows.MENU:
		return "back went to %s" % coop.screen()
	hub.press()  # Host.
	if coop.screen() != CoopStationRows.LOBBY or not coop.hosting:
		return "host showed %s" % coop.screen()
	if hub.lines() != ["Co-op", "Players on this network can join", "Pilot (you)  not ready", "I'm ready",
			"Turn friendly fire on", "Launch", "Leave"]:
		coop.stop()
		return "the host's lobby reads %s" % [hub.lines()]
	var on: Dictionary = hub.selected()
	coop.stop()
	return "" if on["do"] == CoopStationRows.READY else "the lobby opened on %s" % on


func test_a_player_joining_shows_without_a_press_and_can_be_muted() -> String:
	var hub: HubText = _hub()
	var coop: CoopStation = _station()
	hub.outside["coop"] = coop
	hub.choose_station("coop")
	hub.press()  # Host.
	hub.press()  # Ready.
	var tal: int = coop.lobby.join("Tal", _ship.call())
	hub.outside_changed(coop.screen())
	if not hub.lines().has("Tal  not ready") or hub.selected()["do"] != CoopStationRows.MUTE + str(tal):
		return "after Tal joined: %s, on %s" % [hub.lines(), hub.selected()]
	hub.press()
	var shown: Array[String] = hub.lines()
	var muted: bool = coop.muted.get(tal, false)
	coop.stop()
	return "" if muted and shown.has("Unmute Tal") else "mute left %s" % [shown]


func test_the_co_op_launch_never_fires_the_solo_launch() -> String:
	var hub: HubText = _hub()
	var profile_before: String = hub.model.profile.to_json()
	var fitting_before: String = hub.model.fitting.to_json()
	var sim: Sim = Sim.new(2297, 2)
	var sim_before: int = sim.state_hash()
	var coop: CoopStation = _station()
	hub.outside["coop"] = coop
	hub.choose_station("coop")
	hub.press()  # Host.
	var launch_reason: String = ""
	for step: int in 8:
		if hub.selected().get("do", "") == CoopStationRows.LAUNCH:
			launch_reason = hub.press()
		elif hub.selected().get("do", "") == CoopStationRows.READY:
			hub.press()
		hub.move(1)
	var flight: CoopFlight = coop.take_flight()
	var hosting: bool = flight != null and flight.is_host()
	if flight != null:
		flight.stop()
	coop.stop()
	if not hosting or not hub.launched.is_empty() or hub.model.launch_asking:
		return "the co-op launch row gave '%s', left %s and launched %s" % [launch_reason, flight, hub.launched]
	if hub.model.profile.to_json() != profile_before or hub.model.fitting.to_json() != fitting_before:
		return "the co-op station changed the profile or the fitting"
	return "" if sim.state_hash() == sim_before else "the simulation changed"


func test_an_outside_station_with_nothing_behind_it_shows_no_rows() -> String:
	var hub: HubText = _hub()
	hub.choose_station("coop")
	if hub.lines() != [""] or hub.selected_line() != -1 or hub.read_ahead("coop"):
		return "an empty co-op station reads %s" % [hub.lines()]
	return "" if hub.press() == "" else "pressing nothing did something"


func test_the_station_hears_games_on_this_network() -> String:
	var listener: LanListener = LanListener.new()
	if listener.start(0, "127.0.0.1") != OK:
		return listener.error
	var coop: CoopStation = _station(listener)
	var sender: PacketPeerUDP = PacketPeerUDP.new()
	sender.set_dest_address("127.0.0.1", listener.port())
	sender.put_packet(LanAnnouncement.encode("Noa's room", 24750, 1, 4))
	var heard: bool = false
	for tries: int in 50:
		coop.poll(0.02)
		if coop.changed:
			heard = true
			break
		OS.delay_msec(10)
	var rows: Array[Dictionary] = coop.rows()
	coop.stop()
	if not heard:
		return "the announcement never showed"
	for row: Dictionary in rows:
		if str(row["text"]).begins_with("Noa's room") and str(row["action"]).begins_with(CoopStationRows.JOIN_LAN):
			return ""
	return "the first screen lists %s" % [rows]


## A station whose host announces only to this machine's discard port, so tests
## put nothing on the real network.
func _station(listener: LanListener = null) -> CoopStation:
	var coop: CoopStation = CoopStation.new(_ship, listener)
	coop.beacon_address = "127.0.0.1"
	coop.beacon_port = 9
	return coop


func _ship() -> String:
	var tuning: ShipTuning = ShipTuning.parse_json(FileAccess.get_file_as_string(SHIP_PATH))
	var loadout: ShipLoadout = ShipLoadout.from_data({"primary": ["pulse_cannon"]})
	loadout.resolve({"pulse_cannon": FileAccess.get_file_as_string("%s/pulse_cannon.json" % WEAPON_DIR)})
	return ReplayShipLines.ship_text(tuning, loadout)


static func _hub() -> HubText:
	var profile: Profile = Profile.new()
	return HubText.new(HubModel.create(
		HubConfig.load_shipped(),
		profile,
		CrewRoles.parse_json(FileAccess.get_file_as_string(ROLES_PATH)),
		ComponentList.parse(_texts(ComponentList.COMPONENTS_DIR)),
		UpgradeTree.parse(_texts(UpgradeTree.UPGRADES_DIR)),
		Fitting.new(),
		JSON.parse_string(FileAccess.get_file_as_string(SHIP_PATH))))


static func _texts(dir: String) -> Dictionary:
	var texts: Dictionary = {}
	for file: String in DirAccess.get_files_at(dir):
		if file.ends_with(".json"):
			texts[file] = FileAccess.get_file_as_string(dir.path_join(file))
	return texts
