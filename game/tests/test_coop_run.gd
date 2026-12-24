extends RefCounted

## A co-op run's shaft choice between levels (#2391, RUN-1, MP-1, MP-2): every
## peer builds the same `CoopRun` from the run seed, so after an escape every
## peer offers the same shafts. Any player may pick, and the host takes the first
## valid pick it hears (decision record 0019). A client's own `choose` changes
## nothing: it takes the choice from the host's next-level message, and its panel
## then closes.

const RUN_SEED: int = 2391


func test_host_and_client_offer_the_same_shafts_after_an_escape() -> String:
	var host: CoopRun = CoopRun.new(RUN_SEED, true)
	var client: CoopRun = CoopRun.new(RUN_SEED, false)
	if not host.active() or not client.active():
		return "a co-op run did not start: %s" % host.error
	if host.state.current_level_seed() != client.state.current_level_seed():
		return "the first levels differ"
	if not client.starts_at(host.state.current_level_seed()) or client.starts_at(host.state.current_level_seed() + 1):
		return "a client cannot tell the host's first level from another"
	var offered: Array[String] = host.escape_for_choice({})
	if offered.is_empty() or offered != client.escape_for_choice({}):
		return "the peers offer %s and %s" % [offered, client.state.offer()]
	return ""


func test_a_clients_pick_is_ignored_and_only_the_hosts_is_taken() -> String:
	var host: CoopRun = CoopRun.new(RUN_SEED, true)
	var client: CoopRun = CoopRun.new(RUN_SEED, false)
	var offered: Array[String] = host.escape_for_choice({})
	client.escape_for_choice({})
	var kind: String = offered[offered.size() - 1]
	if client.choose(offered[0]) or not client.state.needs_choice() or client.chose != "":
		return "a client's own pick changed its run"
	if not client.awaits_choice() or client.chosen_elsewhere():
		return "the client does not wait for the host"
	if not host.choose(kind) or host.chose != kind or host.chosen_elsewhere():
		return "the host's pick was not taken"
	if client.take_host_choice(host.state.level_index, "no-such-shaft", 0) == "" or client.chose != "":
		return "a client took a shaft its run does not offer"
	var problem: String = client.take_host_choice(host.state.level_index, kind, 0)
	if problem != "":
		return "the client refused the host's choice: %s" % problem
	if client.state.current_level_seed() != host.state.current_level_seed() or not client.chosen_elsewhere():
		return "the client flies seed %d, the host %d" % [client.state.current_level_seed(),
			host.state.current_level_seed()]
	if client.awaits_choice():
		return "the client still waits after the host chose"
	return ""


func test_a_clients_shaft_panel_closes_once_the_host_chose() -> String:
	var host: CoopRun = CoopRun.new(RUN_SEED, true)
	var client: CoopRun = CoopRun.new(RUN_SEED, false)
	var wiring: ShaftChoiceWiring = ShaftChoiceWiring.new()
	host.escape_for_choice({})
	if not wiring.open(client, {}):
		return "the client's panel did not open on its escape"
	if wiring.update(client, false, Transform3D.IDENTITY, false, 0.016):
		return "the client's panel closed before the host chose"
	host.choose(host.state.offer()[0])
	client.take_host_choice(host.state.level_index, host.chose, 0)
	if not wiring.update(client, false, Transform3D.IDENTITY, false, 0.016) or wiring.choosing():
		return "the client's panel still takes picks after the host chose"
	wiring.update(client, false, Transform3D.IDENTITY, false, float(wiring.look["picks"]["taken_seconds"]))
	if wiring.is_open():
		return "the client's panel stayed open after it said who picked"
	return ""


func test_the_escape_screen_reads_the_co_op_run_while_a_co_op_level_flies() -> String:
	var escape: EscapeEndWiring = EscapeEndWiring.new()
	escape.run = RunWiring.new(RUN_SEED + 1)
	var coop: CoopRun = CoopRun.new(RUN_SEED, true)
	escape.in_coop = true
	escape.coop_run = coop
	if escape.flown() != coop:
		return "the escape screen does not read the co-op run"
	escape.coop_run = null
	if escape.flown() != null:
		return "a co-op level of no run used the solo run's shaft choice"
	escape.in_coop = false
	return "" if escape.flown() == escape.run else "flying alone, the escape screen lost the run"


func test_the_next_level_message_round_trips_and_refuses_bad_bytes() -> String:
	var bytes: PackedByteArray = NetSessionMessages.encode_next(1, "flooded", -1234567890123, 40123, 2)
	var message: Dictionary = NetMessages.decode(bytes)
	if message.has("error") or message["type"] != NetSessionMessages.TYPE_NEXT:
		return "next did not decode: %s" % [message]
	if message["level_index"] != 1 or message["kind"] != "flooded" or message["level_seed"] != -1234567890123 \
			or message["port"] != 40123 or message["picker"] != 2:
		return "next decoded as %s" % [message]
	if not NetSessionMessages.encode_next(1, "", 5, 1, 0).is_empty() or not NetSessionMessages.encode_next(256, "a", 5, 1, 0).is_empty() \
			or not NetSessionMessages.encode_next(1, "a", 5, 70000, 0).is_empty() \
			or not NetSessionMessages.encode_next(1, "a", 5, 1, -1).is_empty() \
			or not NetSessionMessages.encode_next(1, "a", 5, 1, 256).is_empty():
		return "a next message with a field that does not fit was encoded"
	if not NetMessages.decode(bytes.slice(0, 10)).has("error") or not NetMessages.decode(bytes.slice(0, bytes.size() - 1)).has("error"):
		return "a cut next message decoded"
	return ""


func test_a_flight_starts_the_teams_run_at_its_first_level() -> String:
	var flight: CoopFlight = CoopFlight.new()
	flight.start_run(RUN_SEED)
	var run: CoopRun = CoopRun.new(RUN_SEED, false)
	if flight.coop_run == null or not flight.coop_run.is_host or flight.level_index != 0:
		return "the host's flight has no run of its own"
	if flight.level_seed != run.state.current_level_seed() or flight.run_seed != RUN_SEED:
		return "the host flies seed %d, the run's first level is %d" % [flight.level_seed, run.state.current_level_seed()]
	if CoopNextLevel.of(flight) != null:
		return "a next level was offered before any choice"
	return ""
