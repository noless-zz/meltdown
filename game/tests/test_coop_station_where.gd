extends RefCounted

## Whose base each pilot is in, on the lobby's tiles (#3321, COOP-7, MP-1, CRW-2):
## three Co-op stations over 127.0.0.1 tell it alike and are drawn again as it
## changes, and the longest names of a full lobby fit beside a room code.

const Slots: GDScript = preload("res://tests/test_coop_slot_tiles.gd")
const TRIES: int = 1500
const HEAD: Transform3D = Transform3D(Basis.IDENTITY, Vector3(0.0, 1.6, 0.0))

var _stations: Array[CoopStation] = []


## The second pilot goes to the first's base and home, the third to the second's,
## and is home by the host's word when that one leaves. Each way takes a pose sent
## after the last one, which a joiner's lobby without the time never sends.
func test_every_headset_reads_where_each_pilot_is() -> String:
	var problem: String = _gather()
	if problem == "":
		problem = _all_read("in the lobby", [["at home", "at home", "at home"], ["at home", "at home", "at home"],
			["at home", "at home", "at home"]])
	if problem == "":
		_stand(1, 1)
		problem = _all_read("the second at the first's", [["at home", "at your base", "at home"],
			["at home", "at Pilot's", "at home"], ["at home", "at Pilot's", "at home"]])
	if problem == "":
		_stand(1, 0)
		_stand(2, 2)
		problem = _all_read("the second home, the third at the second's", [["at home", "at home", "at Pilot 2's"],
			["at home", "at home", "at your base"], ["at home", "at home", "at Pilot 2's"]])
	if problem == "":
		_stand(0, 3)
		problem = _all_read("the host at the third's", [["at Pilot 3's", "at home", "at Pilot 2's"],
			["at Pilot 3's", "at home", "at your base"], ["at your base", "at home", "at Pilot 2's"]])
	if problem == "":
		_stations[1].press(CoopStationRows.LEAVE)
		_stations.remove_at(1)
		problem = _all_read("the second gone", [["at Pilot 3's", "at home"], ["at your base", "at home"]])
	for station: CoopStation in _stations:
		station.stop()
	return problem


func test_the_longest_names_of_four_pilots_fit_beside_the_code() -> String:
	var screen: Dictionary = HubScreenLook.load_file()
	var rows: CoopStationRows = CoopStationRows.new()
	for names: Array in [["Tal Ben Ari", "Pilot 2", "Pilot 3", "Pilot 4"],
			["W", "M", "m", "Q"].map(func(letter: String) -> String: return letter.repeat(CoopLobbyMessages.MAX_NAME_BYTES))]:
		var lobby: CoopLobby = CoopLobby.new()
		for name: String in names:
			if lobby.join(name, AcceptanceCoopRunPair._ship()) == 0:
				return lobby.refusal
		for id: int in [2, 3, 4]:
			lobby.set_base(id, id - 1)
		for reader: int in [1, 4]:
			lobby.my_id = reader
			for code: String in ["ACDEF", ""]:
				var drawn: Dictionary = rows.drawing(CoopStationRows.LOBBY, null, lobby, true, code, "")
				if float(drawn["text_floor_m"]) > _second_line_bottom(screen):
					return "the tiles reach %.4f m and leave the rows one line" % drawn["text_floor_m"]
				var view: HubBoardView = HubBoardView.new(HubIcons.load_file(), screen, HubRoom.LAYER_BIT)
				view.show_drawing(drawn, [], 0, Slots.FACE)
				var said: String = view.item_texts("slot:2")[-1]
				# Names nobody has today only have to stay on their tile, as they did.
				var problem: String = Slots._words_fit(view, screen, Slots.SMALLEST_FONT if names[1] == "Pilot 2" else 1)
				view.free()
				if problem != "" or said != "at %s's" % names[1]:
					return "code '%s', read by %d: \"%s\", %s" % [code, reader, said, problem]
	return ""


## How low the second line of rows comes: the lobby shows the selected row and its reason.
static func _second_line_bottom(screen: Dictionary) -> float:
	return HubScreenWords.first_top(screen) - float(screen["row_step_m"]) - HubScreenWords.line_m(screen)


## The first station hosts, two more join it from the network list, in this order.
func _gather() -> String:
	_stations.clear()
	for index: int in 3:
		var station: CoopStation = CoopStation.new(AcceptanceCoopRunPair._ship)
		station.beacon_address = "127.0.0.1"
		station.beacon_port = 9  # Nothing reaches the real network.
		_stations.append(station)
		if index == 0:
			var refused: String = station.press(CoopStationRows.HOST)
			if refused != "":
				return refused
		else:
			station.press("%s127.0.0.1:%d" % [CoopStationRows.JOIN_LAN, _stations[0].lobby_host.port])
			if not _until(func() -> bool: return station.screen() == CoopStationRows.LOBBY):
				return "station %d never got in: %s" % [index + 1, station.join_problem]
	return ""


## Station `index`'s pilot stands in the base of player `base`, as `HubPilots` says it; 0 for his own.
func _stand(index: int, base: int) -> void:
	for station: CoopStation in _stations:
		station.changed = false
	_stations[index].lobby.poses.stand(base, HEAD, HEAD, HEAD)


## Polls until each station's tiles read its line of `wanted` and each that has other
## words than before asked to be drawn again; else what they read `when`.
func _all_read(when: String, wanted: Array) -> String:
	var before: Array = _stations.map(_read)
	var read: Callable = func() -> bool: return _stations.map(_read) == wanted
	if not _until(read):
		return "%s the boards read %s" % [when, _stations.map(_read)]
	for index: int in _stations.size():
		if before[index] != wanted[index] and not _stations[index].changed:
			return "%s board %d is not drawn again" % [when, index + 1]
	return ""


## The last line of each player's tile on `station`.
static func _read(station: CoopStation) -> Array:
	var lines: Array = []
	for item: Dictionary in station.drawing().get("items", []):
		if str(item["id"]).begins_with("slot:") and (item["lines"] as Array).size() > 1:
			lines.append(item["lines"][-1])
	return lines


func _until(done: Callable) -> bool:
	for tries: int in TRIES:
		for station: CoopStation in _stations:
			station.poll(0.02)
		if done.call():
			return true
		OS.delay_msec(1)
	return false
