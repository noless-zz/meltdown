extends RefCounted

## The Rejoin offer goes when it can no longer work, with a reason read at a
## glance (#2963, MP-8, MP-5): the five minutes are up, the team's game has
## closed, the team let the ship go, or the player's run no longer matches the
## team's. Also the run's door and its messages (`CoopRunDoor`, WHERE and
## RUN_AT) and a run brought up to the team's (`CoopRunCatchUp`, RUN-1). The
## network parts run over 127.0.0.1.

const TRIES: int = 3000
const RUN_SEED: int = 2965


func test_the_offer_goes_with_a_reason_when_the_five_minutes_are_up() -> String:
	var station: CoopStation = CoopStation.new(func() -> String: return "")
	station.offer_rejoin(_offer(4000))
	station.poll(CoopRejoin.WINDOW_SECONDS + 1.0)
	var problem: String = _gone_reads(station, CoopStationRejoin.TIME_UP)
	if problem == "" and station.rejoin != null:
		problem = "the offer stayed after five minutes"
	if problem == "":
		station.press(CoopStationRows.TYPE_CODE)
		if station.rejoin_gone != "":
			problem = "the reason stayed after the pilot did something else"
	station.stop()
	return problem


func test_the_offer_goes_when_the_teams_game_has_closed() -> String:
	var gone: ENetConnection = ENetConnection.new()
	gone.create_host_bound("127.0.0.1", 0, 1, 1)
	var port: int = gone.get_local_port()
	gone.destroy()  # Nothing answers on this port any more.
	var station: CoopStation = CoopStation.new(func() -> String: return "")
	station.offer_rejoin(_offer(port))
	station.press(CoopStationRows.REJOIN)
	for _second: int in int(CoopRunAsk.ANSWER_SECONDS) + 2:
		station.poll(1.0)
	var problem: String = _gone_reads(station, CoopRunAsk.CLOSED)
	if problem == "" and (station.rejoin != null or station.flight != null or station.rejoining != null):
		problem = "the offer or a flight stayed after the game closed"
	station.stop()
	return problem


func test_the_offer_goes_when_the_team_let_the_ship_go() -> String:
	var slots: NetSlots = NetSlots.new(2)
	slots.drop(1, 0)
	slots.expire(NetSlots.REJOIN_TICKS)
	var where: PackedByteArray = _where(0, 0)
	var problem: String = _press_at_door(slots, slots.token(1), where, CoopRunDoor.LOST)
	if problem == "":
		var held: NetSlots = NetSlots.new(2)
		held.drop(1, 0)
		problem = _press_at_door(held, held.token(1) ^ 1, where, CoopRunDoor.OTHER_GAME)
	return problem


func test_the_offer_goes_when_the_run_no_longer_matches_the_teams() -> String:
	var slots: NetSlots = NetSlots.new(2)
	slots.drop(1, 0)
	var shafts: Array[String] = ["nowhere", "nowhere"]
	var where: PackedByteArray = CoopRunDoorMessages.encode_run_at(1, shafts, 77, 4000)
	return _press_at_door(slots, slots.token(1), where, CoopRejoinWay.OUT_OF_STEP)


func test_the_door_answers_where_the_run_stands_for_a_ship_still_held() -> String:
	var slots: NetSlots = NetSlots.new(3)
	slots.drop(2, 0)
	var where: PackedByteArray = _where(1, 4321)
	var asked: Dictionary = CoopLobbyMessages.decode(CoopRunDoorMessages.encode_where(2, slots.token(2)))
	if CoopRunDoor.answer(asked, slots, 3, where) != where:
		return "the door did not answer with where the run stands"
	var joined: Dictionary = CoopLobbyMessages.decode(CoopLobbyMessages.encode_join("late", ""))
	var refused: Dictionary = CoopLobbyMessages.decode(CoopRunDoor.answer(joined, slots, 3, where))
	if int(refused.get("type", -1)) != CoopLobbyMessages.REFUSED or refused["reason"] != CoopRunDoor.STARTED:
		return "a JOIN at the door got %s" % refused
	var stranger: Dictionary = CoopLobbyMessages.decode(CoopRunDoorMessages.encode_where(7, 1))
	refused = CoopLobbyMessages.decode(CoopRunDoor.answer(stranger, slots, 3, where))
	return "" if refused.get("reason", "") == CoopRunDoor.OTHER_GAME else "ship 7 got %s" % refused


func test_where_and_run_at_round_trip_and_reject_junk() -> String:
	var asked: Dictionary = CoopLobbyMessages.decode(CoopRunDoorMessages.encode_where(3, 4000000000))
	if asked.get("type", -1) != CoopLobbyMessages.WHERE or asked["ship"] != 3 or asked["token"] != 4000000000:
		return "WHERE came back as %s" % asked
	var shafts: Array[String] = ["calm", "hot"]
	var bytes: PackedByteArray = CoopRunDoorMessages.encode_run_at(1, shafts, -5, 51234)
	var at: Dictionary = CoopLobbyMessages.decode(bytes)
	if at.get("type", -1) != CoopLobbyMessages.RUN_AT or at["level_index"] != 1 or at["level_seed"] != -5 \
			or at["port"] != 51234 or at["shafts"] != shafts:
		return "RUN_AT came back as %s" % at
	var short: Array[String] = ["calm"]
	if not CoopLobbyMessages.decode(CoopRunDoorMessages.encode_run_at(1, short, 5, 1)).has("error"):
		return "a RUN_AT with too few shafts was taken"
	if not CoopLobbyMessages.decode(bytes.slice(0, bytes.size() - 1)).has("error"):
		return "a cut RUN_AT was taken"
	return ""


func test_a_run_left_behind_is_brought_up_to_the_teams() -> String:
	var host: CoopRun = CoopRun.new(RUN_SEED, true)
	var behind: CoopRun = CoopRun.new(RUN_SEED, false)
	if not host.active() or host.state.plan.level_count() < 2:
		return "the run has fewer than two levels"
	host.escape_for_choice({})
	var kind: String = host.state.offer()[host.state.offer().size() - 1]
	if not host.choose(kind):
		return "the host's pick was refused"
	host.begin_level()
	var flight: CoopFlight = CoopFlight.new()
	flight.coop_run = host
	flight.level_index = 1
	flight.level_seed = host.state.current_level_seed()
	flight.coop = HostedCoop.new()
	var answer: Dictionary = CoopLobbyMessages.decode(CoopRunCatchUp.where(flight))
	var problem: String = CoopRunCatchUp.take(behind, answer)
	if problem != "":
		return "the run was not brought up: %s" % problem
	if behind.state.level_index != 1 or behind.state.chosen != host.state.chosen \
			or behind.state.current_level_seed() != host.state.current_level_seed() or behind.escape_taken:
		return "the run stands at %d with %s; the host's at %d with %s" % [behind.state.level_index,
			behind.state.chosen, host.state.level_index, host.state.chosen]
	var wrong: Dictionary = answer.duplicate()
	wrong["level_seed"] = int(answer["level_seed"]) + 1
	if CoopRunCatchUp.take(CoopRun.new(RUN_SEED, false), wrong) == "":
		return "a run on another seed was taken as the team's"
	if CoopRunCatchUp.take(null, answer) == "":
		return "no run at all was taken as the team's"
	return ""


static func _offer(port: int) -> CoopRejoin:
	var offer: CoopRejoin = CoopRejoin.new()
	offer.launch = CoopLaunch.new(RUN_SEED, 77, ["a", "b"])
	offer.address = "127.0.0.1"
	offer.lobby_port = port
	offer.ship = 1
	offer.token = 4242
	offer.run = CoopRun.new(RUN_SEED, false)
	return offer


static func _where(level_index: int, port: int) -> PackedByteArray:
	var shafts: Array[String] = []
	for index: int in level_index + 1:
		shafts.append("")
	return CoopRunDoorMessages.encode_run_at(level_index, shafts, 77, port)


## A station presses Rejoin for ship 1 with `token` at a door on this machine
## answering from `slots` and `where`; "" when the offer goes reading `reason`.
func _press_at_door(slots: NetSlots, token: int, where: PackedByteArray, reason: String) -> String:
	var connection: ENetConnection = ENetConnection.new()
	if connection.create_host_bound("127.0.0.1", 0, 4, 1) != OK:
		return "the door could not open"
	var door: CoopRunDoor = CoopRunDoor.new(connection)
	var offer: CoopRejoin = _offer(connection.get_local_port())
	offer.token = token
	var station: CoopStation = CoopStation.new(func() -> String: return "")
	station.offer_rejoin(offer)
	station.press(CoopStationRows.REJOIN)
	for tries: int in TRIES:
		door.poll(slots, 2, where)
		station.poll(0.001)
		if station.rejoining == null:
			break
		OS.delay_msec(1)
	var problem: String = _gone_reads(station, reason)
	if problem != "":
		problem += " (still asking: %s, flight: %s)" % [station.rejoining != null, station.flight != null]
	if problem == "" and (station.rejoin != null or station.flight != null):
		problem = "the offer or a flight stayed"
	station.stop()
	door.stop()
	return problem


static func _gone_reads(station: CoopStation, reason: String) -> String:
	if station.rejoin_gone != reason:
		return "the offer went with \"%s\", not \"%s\"" % [station.rejoin_gone, reason]
	for row: Dictionary in station.rows():
		if str(row["text"]) == "Rejoin is gone: %s." % reason:
			return ""
	return "the first screen does not say why Rejoin went: %s" % [station.rows()]
