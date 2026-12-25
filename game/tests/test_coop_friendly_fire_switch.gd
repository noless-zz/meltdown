extends RefCounted

## The lobby's friendly fire switch (#2744, MP-1, MP-2, MP-11, CMB-1): off
## until the host turns it on, shown on every player's lobby, changed by the
## host alone, and carried by the launch into every level of the run and back
## to a player who rejoins. `test_coop_flow_friendly_fire.gd` flies it.

const Slots: GDScript = preload("res://tests/test_coop_slot_tiles.gd")
const RUN_SEED: int = 2744
const TILE: String = "friendly_fire"


func test_a_change_by_the_host_shows_on_every_lobby_and_no_joiner_can_make_one() -> String:
	var stations: Array[CoopStation] = []
	for _player: int in 3:
		stations.append(AcceptanceCoopRunPair._station())
	var problem: String = _switch_among(stations)
	for station: CoopStation in stations:
		station.stop()
	return problem


func _switch_among(stations: Array[CoopStation]) -> String:
	var host: CoopStation = stations[0]
	var first: Array[CoopStation] = [host, stations[1]]
	if host.press(CoopStationRows.HOST) != "" or _tile(host) != "Friendly fire off":
		return "the host's lobby opened with \"%s\"" % _tile(host)
	_join(stations[1], host)
	if not _until(first, func() -> bool: return _tile(stations[1]) == "Friendly fire off"):
		return "the joiner's lobby shows \"%s\"" % _tile(stations[1])
	if not _has_row(host) or _has_row(stations[1]):
		return "the switch is on the host's rows %s, on the joiner's %s" % [_has_row(host), _has_row(stations[1])]
	stations[1].press(CoopStationRows.FRIENDLY_FIRE)
	host.press(CoopStationRows.FRIENDLY_FIRE)
	stations[1].changed = false
	if not _until(first, func() -> bool: return stations[1].changed and _tile(stations[1]) == "Friendly fire on"):
		return "after the host's press the joiner shows \"%s\", redrawn %s" % [_tile(stations[1]), stations[1].changed]
	_join(stations[2], host)
	if not _until(stations, func() -> bool: return _tile(stations[2]) == "Friendly fire on"):
		return "a later joiner's lobby shows \"%s\"" % _tile(stations[2])
	host.press(CoopStationRows.FRIENDLY_FIRE)
	if not _until(stations, func() -> bool:
			return stations.all(func(each: CoopStation) -> bool: return _tile(each) == "Friendly fire off")):
		return "turned off again, the lobbies show %s" % [stations.map(_tile)]
	return ""


func test_a_started_run_keeps_its_choice() -> String:
	var lobby: CoopLobby = CoopLobby.new()
	lobby.set_ready(lobby.join("Noa", AcceptanceCoopRunPair._ship()), true)
	if not lobby.set_friendly_fire(true) or lobby.set_friendly_fire(true):
		return "a change was not told from none"
	var launch: CoopLaunch = lobby.launch(1, 2, 3)
	if launch == null or not launch.friendly_fire or lobby.set_friendly_fire(false) or not lobby.friendly_fire:
		return "the launch or the lobby lost the choice"
	return ""


func test_the_launch_carries_the_choice_and_only_on_sets_the_rule() -> String:
	var problem: Array[String] = []
	var source: Replay = ServerMain.header_for(7, 1, problem)
	if source == null:
		return problem[0]
	for on: bool in [false, true]:
		var sent: CoopLaunch = CoopLaunch.new(RUN_SEED, 7, _ships(), 3, on)
		var message: Dictionary = CoopLobbyMessages.decode(CoopLobbyMessages.encode_launch(sent))
		if message.has("error"):
			return message["error"]
		var got: CoopLaunch = message["launch"]
		if got.friendly_fire != on or got.levels != 3 or got.ships != sent.ships:
			return "sent %s, arrived %s with %d levels" % [on, got.friendly_fire, got.levels]
		var header: Replay = got.header(source, problem)
		if header == null:
			return problem[0]
		var sim: Sim = header.run()
		if (sim.rules.friendly_fire != null) != on:
			return "a launch with friendly fire %s flies with it %s" % [on, sim.rules.friendly_fire != null]
	return "" if source.friendly_fire == null else "the level the launch was built from was changed"


func test_a_bad_rule_file_is_refused_and_changes_nothing() -> String:
	var replay: Replay = Replay.new(1, 2)
	var missing: String = FriendlyFireFile.add_to(replay, "res://data/coop/no_such_file.json")
	var other: String = FriendlyFireFile.add_to(replay, "res://data/coop/pod.json")
	if not missing.contains("no_such_file.json") or not other.contains("pod.json"):
		return "the reasons were \"%s\" and \"%s\"" % [missing, other]
	return "" if replay.friendly_fire == null else "a refused file set the rule"


## The host's own next flight and the joiner's, whose launch is made from the
## one before: a flight that forgot the choice would fly another game.
func test_the_choice_holds_on_the_runs_next_level_for_host_and_joiner() -> String:
	var host: CoopFlight = CoopFlight.new()
	host.friendly_fire = true
	host.ships = _ships()
	host.start_run(RUN_SEED)
	var kind: String = host.coop_run.escape_for_choice({})[0]
	var launch: CoopLaunch = CoopLaunch.new(RUN_SEED, host.level_seed, _ships(), 3, true)
	var joiner: CoopFlight = CoopFlight.joining(launch, "127.0.0.1", [])
	joiner.level_terms()
	joiner.coop_run.escape_for_choice({})
	host.coop_run.choose(kind)
	var refused: String = joiner.coop_run.take_host_choice(host.coop_run.state.level_index, kind, 0)
	if refused != "":
		return refused
	joiner.next_port = 4321
	joiner.coop = HostedCoop.new()
	joiner.coop.client = NetClient.new(Sim.new(RUN_SEED, 2), ShipInputSource.new(), "test")
	var problem: Array[String] = []
	for flight: CoopFlight in [host, joiner]:
		var next: CoopFlight = CoopNextLevel.of(flight)
		if next == null or next.level_index != 1:
			return "there is no second level"
		var header: Replay = next.level_terms().header(next._host_launch() if next.is_host() else next.launched, problem)
		if header == null:
			return problem[0]
		if header.friendly_fire == null:
			return "the %s flies level 2 without friendly fire" % ("host" if flight.is_host() else "joiner")
	return ""


func test_a_launch_moved_to_another_level_keeps_all_the_host_chose() -> String:
	var launch: CoopLaunch = CoopLaunch.new(RUN_SEED, 7, _ships(), 5, true)
	launch.game_port = 1
	var moved: CoopLaunch = launch.for_level(8, 4000)
	if moved.level_seed != 8 or moved.game_port != 4000 or moved.run_seed != RUN_SEED or moved.levels != 5 \
			or moved.ships != launch.ships or not moved.friendly_fire:
		return "it moved to level %d, port %d, run %d, %d levels, friendly fire %s" % [moved.level_seed,
			moved.game_port, moved.run_seed, moved.levels, moved.friendly_fire]
	return "" if launch.level_seed == 7 and launch.game_port == 1 else "the first launch was changed"


## A full lobby with its code up, on the station's real face: the tile is
## drawn, its words fit, and it takes no room from the rows above.
func test_the_tile_fits_beside_the_code_and_leaves_the_rows_their_room() -> String:
	var lobby: CoopLobby = CoopLobby.new()
	for name: String in ["Noa", "Tal", "Dan", "Ori"]:
		lobby.join(name, AcceptanceCoopRunPair._ship())
	var rows: CoopStationRows = CoopStationRows.new()
	var layout: Dictionary = rows.labels["tiles"]
	var gap: float = layout["gap_m"]
	var two_lines: float = float(layout["bottom_m"]) + float(layout["slot_height_m"]) + float(layout["swatch_height_m"]) \
		+ gap * 1.5
	var screen: Dictionary = HubScreenLook.load_file()
	for code: String in ["ACDEF", ""]:
		var drawn: Dictionary = rows.drawing(CoopStationRows.LOBBY, null, lobby, true, code, "")
		if float(drawn["text_floor_m"]) > two_lines + 0.0001:
			return "with code '%s' the tiles reach %.3f m, over %.3f" % [code, drawn["text_floor_m"], two_lines]
		var view: HubBoardView = HubBoardView.new(HubIcons.load_file(), screen, HubRoom.LAYER_BIT)
		view.show_drawing(drawn, [], 0, Slots.FACE)
		var words: Array[String] = view.item_texts(TILE)
		var problem: String = Slots._words_fit(view, screen)
		view.free()
		if words != ["Friendly fire off"] or problem != "":
			return "with code '%s' the tile reads %s: %s" % [code, words, problem]
	return ""


static func _ships() -> Array[String]:
	return [AcceptanceCoopRunPair._ship(), AcceptanceCoopRunPair._ship()]


static func _join(joiner: CoopStation, host: CoopStation) -> void:
	joiner.press("%s127.0.0.1:%d" % [CoopStationRows.JOIN_LAN, host.lobby_host.port])


static func _has_row(station: CoopStation) -> bool:
	return station.rows().any(func(row: Dictionary) -> bool: return row["action"] == CoopStationRows.FRIENDLY_FIRE)


## What the friendly fire tile on `station`'s screen says; "" when there is none.
static func _tile(station: CoopStation) -> String:
	for item: Dictionary in station.drawing().get("items", []):
		if item["id"] == TILE:
			return item["lines"][0]
	return ""


static func _until(stations: Array[CoopStation], done: Callable) -> bool:
	for tries: int in 3000:
		for station: CoopStation in stations:
			station.poll(0.016)
		if done.call():
			return true
		OS.delay_msec(1)
	return false
