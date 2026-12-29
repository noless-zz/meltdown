extends RefCounted

## The Co-op station's choice between a new team run and the one kept on the
## host's headset (#3211, RUN-8, MP-1, MP-4, CRW-2): offered to the host with its
## next level, read by every player, a new run by default, and refused with words
## when this build cannot fly it. `test_coop_run_relaunch_flight.gd` flies it.

const Switch: GDScript = preload("res://tests/test_coop_friendly_fire_switch.gd")
const Slots: GDScript = preload("res://tests/test_coop_slot_tiles.gd")
const PATH: String = "user://t3211_coop_run.json"
const TEAM_SEED: int = 3211
const LEVELS: int = 5
## The kept run's next level.
const NEXT: int = 3
const NEW_RUN: String = "New run"
const KEPT_RUN: String = "Kept run: level 3 of 5"


func test_the_host_chooses_between_the_kept_run_and_a_new_one() -> String:
	var host: CoopStation = _host(_kept_store())
	var problem: String = ""
	if _row(host).get("text", "") != "Fly the kept run: level 3 of 5" or _tile(host) != NEW_RUN:
		problem = "the lobby opened with row %s, tile \"%s\"" % [_row(host), _tile(host)]
	host.press(CoopStationRows.KEPT_RUN)
	if problem == "" and (_row(host).get("text", "") != "Start a new run instead" or _tile(host) != KEPT_RUN):
		problem = "the kept run chosen shows row %s, tile \"%s\"" % [_row(host), _tile(host)]
	host.press(CoopStationRows.KEPT_RUN)
	if problem == "" and _tile(host) != NEW_RUN:
		problem = "a second press shows \"%s\"" % _tile(host)
	host.press(CoopStationRows.KEPT_RUN)
	host.press(CoopStationRows.LEAVE)
	host.press(CoopStationRows.HOST)
	if problem == "" and _tile(host) != NEW_RUN:
		problem = "the next lobby opened with \"%s\"" % _tile(host)
	return _done(host, problem)


func test_without_a_kept_run_the_host_has_no_such_choice() -> String:
	var store: CoopRunSaveStore = CoopRunSaveStore.new(PATH)
	store.discard()
	var host: CoopStation = _host(store)
	host.press(CoopStationRows.KEPT_RUN)
	return _done(host, "" if _row(host).is_empty() and _tile(host) == NEW_RUN else
		"row %s, tile \"%s\"" % [_row(host), _tile(host)])


func test_every_player_reads_which_run_will_be_launched() -> String:
	var stations: Array[CoopStation] = [_host(_kept_store()), AcceptanceCoopRunPair._station(),
		AcceptanceCoopRunPair._station()]
	var problem: String = _read_by_all(stations)
	for joiner: CoopStation in stations.slice(1):
		joiner.stop()
	return _done(stations[0], problem)


func _read_by_all(stations: Array[CoopStation]) -> String:
	var host: CoopStation = stations[0]
	var first: Array[CoopStation] = [host, stations[1]]
	Switch._join(stations[1], host)
	if not Switch._until(first, func() -> bool: return _tile(stations[1]) == NEW_RUN):
		return "the joiner reads \"%s\"" % _tile(stations[1])
	host.press(CoopStationRows.KEPT_RUN)
	stations[1].changed = false
	if not Switch._until(first, func() -> bool: return stations[1].changed and _tile(stations[1]) == KEPT_RUN):
		return "after the choice the joiner reads \"%s\", redrawn %s" % [_tile(stations[1]), stations[1].changed]
	stations[1].press(CoopStationRows.KEPT_RUN)
	if not _row(stations[1]).is_empty() or _tile(host) != KEPT_RUN:
		return "a joiner could change the host's choice"
	Switch._join(stations[2], host)
	if not Switch._until(stations, func() -> bool: return _tile(stations[2]) == KEPT_RUN):
		return "a later joiner reads \"%s\"" % _tile(stations[2])
	host.press(CoopStationRows.KEPT_RUN)
	return "" if Switch._until(stations, func() -> bool:
		return stations.all(func(each: CoopStation) -> bool: return _tile(each) == NEW_RUN)) else "the choice did not go back"


func test_a_new_run_leaves_the_kept_one_and_the_kept_one_is_launched_when_chosen() -> String:
	for chosen: bool in [false, true]:
		var store: CoopRunSaveStore = _kept_store()
		var before: String = FileAccess.get_file_as_string(PATH)
		var host: CoopStation = _host(store)
		if chosen:
			host.press(CoopStationRows.KEPT_RUN)
		host.press(CoopStationRows.READY)
		var refused: String = host.press(CoopStationRows.LAUNCH)
		var run: CoopRun = host.flight.coop_run if host.flight != null else null
		var problem: String = refused
		if host.flight == null or FileAccess.get_file_as_string(PATH) != before:
			problem = "no flight, or the launch changed the file: %s" % refused
		elif (run != null) != chosen:
			problem = "chosen %s, but the flight has the run %s" % [chosen, run]
		elif chosen and (host.flight.run_seed != TEAM_SEED or host.flight.level_index != NEXT - 1 or run.kept != store):
			problem = "the flight is run %d, level index %d" % [host.flight.run_seed, host.flight.level_index]
		problem = _done(host, problem)
		if problem != "":
			return problem
	return ""


func test_a_run_this_build_cannot_fly_is_not_offered_and_says_why() -> String:
	var whole: String = _kept_text()
	var files: Dictionary[String, String] = {
		"It is from a newer version": "{\"version\": %d}" % (CoopRunSave.VERSION + 1),
		"Its file is damaged": whole.left(20),
		"It does not fit this version": whole.replace("\"chosen\": [", "\"chosen\": [\"no_such_shaft\", ").replace(
			"\"next_level\": 3", "\"next_level\": 4"),
	}
	for words: String in files:
		_write(files[words])
		var host: CoopStation = _host(CoopRunSaveStore.new(PATH))
		host.press(CoopStationRows.KEPT_RUN)
		var row: Dictionary = _row(host)
		var problem: String = ""
		if row.get("text", "") != "The kept run cannot be flown on" or row.get("detail", "") != words:
			problem = "expected \"%s\", the row is %s" % [words, row]
		elif _tile(host) != NEW_RUN or FileAccess.get_file_as_string(PATH) != files[words]:
			problem = "\"%s\": the run was chosen all the same, or its file changed" % words
		_write(whole)  # A newer build's file is not discarded.
		problem = _done(host, problem)
		if problem != "":
			return problem
	return ""


## The file goes between the choice and the launch: the lobby stays, set to a new run.
func test_a_kept_run_gone_by_the_launch_keeps_the_lobby_open() -> String:
	var store: CoopRunSaveStore = _kept_store()
	var host: CoopStation = _host(store)
	host.press(CoopStationRows.KEPT_RUN)
	host.press(CoopStationRows.READY)
	store.discard()
	var refused: String = host.press(CoopStationRows.LAUNCH)
	var problem: String = ""
	if refused == "" or host.flight != null or host.lobby_host == null or _tile(host) != NEW_RUN or not _row(host).is_empty():
		problem = "\"%s\", flight %s, tile \"%s\", row %s" % [refused, host.flight, _tile(host), _row(host)]
	elif host.press(CoopStationRows.LAUNCH) != "" or host.flight == null:
		problem = "a new run could not be launched after it"
	return _done(host, problem)


func test_the_lobbys_state_carries_the_choice() -> String:
	var players: Array[CoopLobbyPlayer] = [CoopLobbyPlayer.new(1, "Noa")]
	for sent: Array in [[0, 0], [2, 3], [8, 8]]:
		var got: Dictionary = CoopLobbyMessages.decode(CoopLobbyMessages.encode_state(players, 1, true, sent[0], sent[1]))
		if [got.get("kept_level"), got.get("kept_levels")] != sent or not got["friendly_fire"] or got["players"].size() != 1:
			return "%s arrived as %s" % [sent, got]
	if not CoopLobbyMessages.decode(CoopLobbyMessages.encode_state(players, 1, true, 4, 3)).has("error"):
		return "level 4 of 3 was read"
	var lobby: CoopLobby = CoopLobby.new()
	lobby.set_ready(lobby.join("Noa", AcceptanceCoopRunPair._ship()), true)
	if not lobby.set_kept_run(2, 3) or lobby.set_kept_run(2, 3):
		return "a change was not told from none"
	lobby.launch(1, 2, 3)
	return "" if not lobby.set_kept_run(0, 0) and lobby.kept_level == 2 else "a started run changed"


## On the station's real face: the tiles' words fit, take no room from the rows,
## and each row and reason is one line, as the lobby has room for two.
func test_the_words_fit_the_station() -> String:
	var lobby: CoopLobby = CoopLobby.new()
	for name: String in ["Noa", "Tal", "Dan", "Ori"]:
		lobby.join(name, AcceptanceCoopRunPair._ship())
	var rows: CoopStationRows = CoopStationRows.new()
	var screen: Dictionary = HubScreenLook.load_file()
	for code: String in ["ACDEF", ""]:
		for level: int in [0, 8]:
			lobby.set_kept_run(level, level)
			var drawn: Dictionary = rows.drawing(CoopStationRows.LOBBY, null, lobby, true, code, "")
			var view: HubBoardView = HubBoardView.new(HubIcons.load_file(), screen, HubRoom.LAYER_BIT)
			view.show_drawing(drawn, [], 0, Slots.FACE)
			var problem: String = Slots._words_fit(view, screen)
			var gap: float = view.items["run"].position.distance_to(view.items["friendly_fire"].position)
			view.free()
			if problem != "" or gap < 0.012:
				return "code '%s', level %d: %s, the tiles %.3f m apart" % [code, level, problem, gap]
	var width: float = Slots.FACE.x - HubStationScreen.MARGIN_M * 2.0
	for key: String in ["launch_kept_run", "launch_new_run", "kept_refused", CoopStationKept.NEWER_BUILD,
			CoopStationKept.DAMAGED, CoopStationKept.DOES_NOT_FIT]:
		var words: String = "> " + rows._text(key, {"level": 8, "levels": 8})
		if not rows.labels.has(key) or HubCardWords.width(words, screen, int(screen["row_font_size"])) > width:
			return "\"%s\" is missing or wider than the face" % words
	return ""


## A host's lobby over the run `store` keeps.
static func _host(store: CoopRunSaveStore) -> CoopStation:
	var station: CoopStation = AcceptanceCoopRunPair._station()
	station.kept.store = store
	station.press(CoopStationRows.HOST)
	return station


## Stops `host`, removes the kept file and gives `problem` back.
static func _done(host: CoopStation, problem: String) -> String:
	host.stop()
	host.kept.store.discard()
	return problem


static func _row(station: CoopStation) -> Dictionary:
	for row: Dictionary in station.rows():
		if row["action"] == CoopStationRows.KEPT_RUN:
			return row
	return {}


## What the tile naming the run to launch says; "" when there is none.
static func _tile(station: CoopStation) -> String:
	for item: Dictionary in station.drawing().get("items", []):
		if item["id"] == "run":
			return item["lines"][0]
	return ""


## A run suspended before level `NEXT` of `LEVELS`.
static func _kept_store() -> CoopRunSaveStore:
	var store: CoopRunSaveStore = CoopRunSaveStore.new(PATH)
	store.discard()
	var run: CoopRun = CoopRun.new(TEAM_SEED, true, LEVELS)
	while run.state.current_depth() < NEXT - 1:
		run.choose(run.escape_for_choice({})[0])
		run.begin_level()
	run.escape_for_choice({})
	CoopRunKeep.save(run, store)
	return store


static func _kept_text() -> String:
	_kept_store()
	return FileAccess.get_file_as_string(PATH)


static func _write(text: String) -> void:
	var file: FileAccess = FileAccess.open(PATH, FileAccess.WRITE)
	file.store_string(text)
	file.close()
