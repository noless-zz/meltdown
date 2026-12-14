extends RefCounted

## Rejoining a co-op game after a drop (#2393, MP-8): the Co-op station offers
## Rejoin for the five minutes the host keeps the ship, and its flight takes
## the same ship back through `NetClient.rejoin_as` with hashes matching
## after. The host and the other players mark the dropped pilot Reconnecting
## until it is back. The network tests run over 127.0.0.1 with the
## announcement sent nowhere.

const TRIES: int = 6000


func test_the_station_offers_rejoin_first_and_takes_it_away_after_five_minutes() -> String:
	var station: CoopStation = CoopStation.new(func() -> String: return "")
	station.show_ended("the host went quiet")
	station.offer_rejoin(_offer())
	var rows: Array[Dictionary] = station.rows()
	var first: Dictionary = {}
	for row: Dictionary in rows:
		if row["enabled"]:
			first = row
			break
	if first.get("action", "") != CoopStationRows.REJOIN:
		return "the first row to select is %s" % first
	if not str(first["text"]).contains("5:00"):
		return "the Rejoin row reads %s" % first["text"]
	station.poll(CoopRejoin.WINDOW_SECONDS - 1.0)
	if _rejoin_row(station.rows()).is_empty():
		return "Rejoin was gone before the five minutes passed"
	if not str(_rejoin_row(station.rows())["text"]).contains("0:01"):
		return "with a second left the row reads %s" % _rejoin_row(station.rows())["text"]
	station.poll(2.0)
	if not _rejoin_row(station.rows()).is_empty() or station.rejoin != null:
		return "Rejoin was still offered after five minutes"
	station.stop()
	return ""


func test_pressing_rejoin_leaves_a_flight_back_onto_the_same_ship() -> String:
	var station: CoopStation = CoopStation.new(func() -> String: return "")
	station.offer_rejoin(_offer())
	station.press(CoopStationRows.REJOIN)
	var flight: CoopFlight = station.take_flight()
	if flight == null or flight.rejoin == null:
		return "Rejoin left no flight back"
	if flight.is_host() or flight.rejoin.ship != 1 or flight.rejoin.token != 4242 or flight.address != "10.0.0.5":
		return "the flight goes to %s for ship %d" % [flight.address, flight.rejoin.ship]
	if flight.level_seed != 77 or station.rejoin != null:
		return "the flight flies seed %d and the offer stayed" % flight.level_seed
	station.offer_rejoin(_offer())
	station.poll(CoopRejoin.WINDOW_SECONDS + 1.0)
	station.press(CoopStationRows.REJOIN)
	if station.take_flight() != null:
		return "a Rejoin after five minutes still left a flight"
	station.stop()
	return ""


func test_a_drop_past_level_one_comes_back_into_the_same_run_and_level() -> String:
	var offer: CoopRejoin = _offer()
	offer.run = CoopRun.new(5, false)
	offer.level_index = 1
	var flight: CoopFlight = offer.flight()
	if flight.coop_run != offer.run or flight.level_index != 1:
		return "the flight back flies run %s at level %d" % [flight.coop_run, flight.level_index]
	return ""


func test_only_a_dropped_joiner_on_this_network_is_offered_rejoin() -> String:
	if CoopRejoin.after(null, 0.0) != null:
		return "nothing to rejoin made an offer"
	if CoopRejoin.after(CoopFlight.hosting(null, []), 0.0) != null:
		return "the host was offered Rejoin"
	var joiner: CoopFlight = CoopFlight.joining(CoopLaunch.new(1, 77, ["a", "b"]), "10.0.0.5", [])
	joiner.end_reason = "the host went quiet"
	if CoopRejoin.after(joiner, 0.0) != null:
		return "a joiner whose game never started was offered Rejoin"
	return ""


func test_a_dropped_joiner_rejoins_its_ship_and_hashes_match() -> String:
	var host: CoopStation = AcceptanceCoopRunPair._station()
	var joiner: CoopStation = AcceptanceCoopRunPair._station()
	var flights: Array[CoopFlight] = [null, null, null]
	var problem: String = _fly(host, joiner, flights)
	var offer: CoopRejoin = null
	if problem == "":
		flights[1].end_reason = "the host went quiet"  # As the joiner's host watch says on a drop.
		offer = CoopRejoin.after(flights[1], 0.0)
		if offer == null or offer.ship != 1:
			problem = "the dropped joiner was offered %s" % offer
	if problem == "":
		flights[1].stop()  # Its connection goes.
		if not _until(flights, func() -> bool: return flights[0].coop.others.dropped() == [true]):
			problem = "the host never marked the dropped pilot: %s" % [flights[0].coop.others.dropped()]
	if problem == "":
		flights[2] = offer.flight()
		problem = flights[2].fly(_session(flights[2]), ShipInputSource.new())
	if problem == "":
		flights[2].coop.client.heads.source = func() -> Vector3: return Vector3.FORWARD
		var back: NetClient = flights[2].coop.client
		if not _until(flights, func() -> bool: return back.rejoined_at >= 0 and back.hash_checks >= 2 \
				or not back.desyncs.is_empty() or back.error != ""):
			problem = "the rejoin never got the host's state and two hashes: %s" % flights[2].coop.problems()
		elif not back.desyncs.is_empty() or back.error != "" or back.own_ship != 1:
			problem = "after the rejoin: ship %d, %s" % [back.own_ship, flights[2].coop.problems()]
		elif flights[0].coop.host.rejoins != 1:
			problem = "the host counted %d rejoins" % flights[0].coop.host.rejoins
	if problem == "" and not _until(flights, func() -> bool: return flights[0].coop.others.dropped() == [false]):
		problem = "the host still marks the pilot as dropped after the rejoin"
	for flight: CoopFlight in flights:
		if flight != null:
			flight.stop()
	host.stop()
	joiner.stop()
	return problem


func test_a_pilot_is_marked_dropped_only_after_its_heads_stop() -> String:
	var heads: NetHeads = NetHeads.new()
	if heads.silent(1, 1000):
		return "a ship that never sent a head was marked dropped"
	heads.take(1, 600, Vector3.FORWARD)
	if heads.silent(1, 600 + NetHeads.SILENT_TICKS):
		return "a ship was marked dropped too soon"
	if not heads.silent(1, 601 + NetHeads.SILENT_TICKS):
		return "a ship whose heads stopped was not marked dropped"
	var view: OtherShipsView = OtherShipsView.new()
	view.crew = true
	var ships: Array[ShipState] = [ShipState.new(), ShipState.new()]
	view.show_ships(ships, ships, 1.0, [], [], [false, true])
	var marks: Array[String] = [view.crew_of(0).mark().state, view.crew_of(1).mark().state]
	var shown: Array[bool] = [view.crew_of(0).mark().visible, view.crew_of(1).mark().visible]
	var text: String = view.crew_of(1).mark().text
	view.free()
	if marks != ["", PilotMark.DROPPED] or shown != [false, true]:
		return "the marks are %s, shown %s" % [marks, shown]
	return "" if text == "Reconnecting" else "the mark reads %s" % text


static func _offer() -> CoopRejoin:
	var offer: CoopRejoin = CoopRejoin.new()
	offer.launch = CoopLaunch.new(1, 77, ["a", "b"])
	offer.address = "10.0.0.5"
	offer.ship = 1
	offer.token = 4242
	return offer


static func _rejoin_row(rows: Array[Dictionary]) -> Dictionary:
	for row: Dictionary in rows:
		if row["action"] == CoopStationRows.REJOIN:
			return row
	return {}


## Hosts, joins and flies until both are in, with heads going out from both.
func _fly(host: CoopStation, joiner: CoopStation, flights: Array[CoopFlight]) -> String:
	if host.press(CoopStationRows.HOST) != "":
		return "the host could not open its lobby"
	joiner.press("%s127.0.0.1:%d" % [CoopStationRows.JOIN_LAN, host.lobby_host.port])
	if not _until_stations([host, joiner], func() -> bool: return joiner.screen() == CoopStationRows.LOBBY):
		return "the joiner never got in"
	joiner.press(CoopStationRows.READY)
	host.press(CoopStationRows.READY)
	_until_stations([host, joiner], func() -> bool: return host.lobby.launch_problem() == "")
	host.press(CoopStationRows.LAUNCH)
	flights[0] = host.take_flight()
	if flights[0] == null:
		return "the host's launch left no flight"
	var problem: String = flights[0].fly(_session(flights[0]), ShipInputSource.new())
	if problem != "":
		return problem
	flights[0].coop.client.heads.source = func() -> Vector3: return Vector3.FORWARD
	var flown: bool = _until(flights, func() -> bool:
		joiner.poll(0.016)
		if flights[1] == null and joiner.flight != null:
			flights[1] = joiner.take_flight()
			problem = flights[1].fly(_session(flights[1]), ShipInputSource.new())
			if problem == "":
				flights[1].coop.client.heads.source = func() -> Vector3: return Vector3.FORWARD
		return problem != "" or (flights[1] != null and flights[1].coop != null and not flights[1].coop.waiting()
			and flights[0].coop.client.heads.directions.has(1) and flights[0].coop.others.dropped() == [false]))
	if problem != "" or not flown:
		return problem if problem != "" else "the joiner never reached the level"
	return ""


func _until(flights: Array[CoopFlight], done: Callable) -> bool:
	for tries: int in TRIES:
		for flight: CoopFlight in flights:
			if flight != null and flight.coop != null:
				flight.coop.tick()
		if done.call():
			return true
		OS.delay_msec(1)
	return false


func _until_stations(stations: Array[CoopStation], done: Callable) -> bool:
	for tries: int in TRIES:
		for station: CoopStation in stations:
			station.poll(0.016)
		if done.call():
			return true
		OS.delay_msec(1)
	return false


func _session(flight: CoopFlight) -> LocalSession:
	return LocalSession.for_level(LevelSwitch.load_level(flight.level_path()), 0, ShipInputSource.new())
