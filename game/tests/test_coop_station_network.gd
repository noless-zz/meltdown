extends RefCounted

## Two Co-op stations on one network (#2297 part 3, MP-4, MP-5): one hosts,
## the other lists it, joins it from the list and shows its lobby, and the
## host's screen shows the joiner without a press. When the host leaves, the
## joiner is told why. Over 127.0.0.1, with the announcement sent to the
## joiner's listener only.

const SHIP_PATH: String = "res://data/ships/default_ship.json"
const TRIES: int = 400


func test_a_station_joins_another_from_the_network_list() -> String:
	var listener: LanListener = LanListener.new()
	if listener.start(0, "127.0.0.1") != OK:
		return listener.error
	var host: CoopStation = CoopStation.new(_ship)
	host.beacon_address = "127.0.0.1"
	host.beacon_port = listener.port()
	var joiner: CoopStation = CoopStation.new(_ship, listener)
	if host.press(CoopStationRows.HOST) != "":
		return "the host could not open its lobby"
	var row: Array[Dictionary] = [{}]
	if not _until([host, joiner], func() -> bool:
			row[0] = _lan_row(joiner.rows())
			return not row[0].is_empty()):
		return "the joiner never listed the host: %s" % [joiner.rows()]
	if row[0]["text"] != "Pilot  1/4" or not row[0]["enabled"]:
		return "the host was listed as %s" % row[0]
	joiner.press(row[0]["action"])
	if joiner.screen() != CoopStationRows.JOINING:
		return "joining showed %s" % joiner.screen()
	host.changed = false
	if not _until([host, joiner], func() -> bool: return joiner.screen() == CoopStationRows.LOBBY):
		return "the joiner never got in: %s" % [joiner.rows()]
	_until([host, joiner], func() -> bool: return _texts(host).has("Pilot 2  not ready"))
	var host_rows: Array[String] = _texts(host)
	var joiner_rows: Array[String] = _texts(joiner)
	var problem: String = ""
	if not host.changed or not host_rows.has("Pilot 2  not ready") or not host_rows.has("Mute Pilot 2"):
		problem = "the host shows %s" % [host_rows]
	elif joiner_rows != ["Pilot  not ready", "Mute Pilot", "Pilot 2 (you)  not ready", "I'm ready", "Leave"]:
		problem = "the joiner shows %s" % [joiner_rows]
	if problem == "":
		joiner.press(CoopStationRows.READY)
		if not _until([host, joiner], func() -> bool: return _texts(host).has("Pilot 2  ready")):
			problem = "the joiner's ready never reached the host: %s" % [_texts(host)]
	if problem == "":
		host.press(CoopStationRows.LEAVE)
		if not _until([host, joiner], func() -> bool: return joiner.screen() == CoopStationRows.JOINING):
			problem = "the host leaving left the joiner on %s" % joiner.screen()
		elif not _texts(joiner)[0].ends_with("the host closed the game"):
			problem = "the joiner was told %s" % [_texts(joiner)]
	host.stop()
	joiner.stop()
	return problem


func test_joining_by_code_with_no_server_says_so() -> String:
	var station: CoopStation = CoopStation.new(_ship)
	station.press(CoopStationRows.TYPE_CODE)
	for key: String in CoopCodePad.keys_for("ACDEF"):  # Typed as its colours (#2702).
		station.press(CoopStationRows.KEY + key)
	var reason: String = station.press(CoopStationRows.JOIN_CODE)
	if not reason.contains("room-code server") or station.screen() != CoopStationRows.TYPING:
		return "a code with no server gave '%s' on %s" % [reason, station.screen()]
	return "" if station.guest == null else "a code with no server started a join"


static func _lan_row(rows: Array[Dictionary]) -> Dictionary:
	for row: Dictionary in rows:
		if str(row["action"]).begins_with(CoopStationRows.JOIN_LAN):
			return row
	return {}


static func _texts(station: CoopStation) -> Array[String]:
	var texts: Array[String] = []
	for row: Dictionary in station.rows():
		texts.append(str(row["text"]))
	return texts


func _until(stations: Array[CoopStation], done: Callable) -> bool:
	for tries: int in TRIES:
		for station: CoopStation in stations:
			station.poll(0.02)
		if done.call():
			return true
		OS.delay_msec(2)
	return false


func _ship() -> String:
	var tuning: ShipTuning = ShipTuning.parse_json(FileAccess.get_file_as_string(SHIP_PATH))
	return ReplayShipLines.ship_text(tuning, ShipLoadout.from_data({"primary": []}))
