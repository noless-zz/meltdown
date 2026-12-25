extends RefCounted

## The host's state through the room server (#3030, MP-8, MP-4, MP-2): it is
## larger than one relayed packet, so it goes as parts (#3047) and is joined
## again in order with the ticks round it. A player who came in by room code is
## put out of step by hand; they ask for the host's state, take it and agree
## again, and never ask twice.

const PARTS: GDScript = preload("res://tests/test_relay_parts.gd")
const RUN_SEED: int = 3030
const TICKS_BEFORE: int = 60
const TICKS_AFTER: int = 120


func test_a_code_joined_player_out_of_step_takes_the_hosts_state_through_the_relay() -> String:
	var team: CoopCodeTeam = CoopCodeTeam.new()
	team.by_code = [1]
	team.ship_text = PARTS.armed_ship()
	var problem: String = team.start(2, RUN_SEED)
	if problem == "":
		problem = _put_out_of_step_and_back(team)
	team.stop()
	return problem


static func _put_out_of_step_and_back(team: CoopCodeTeam) -> String:
	var problem: String = team.fly_in_step(TICKS_BEFORE)
	if problem != "":
		return "before the change: " + problem
	var host_sim: Sim = team.flights[0].coop.host.sim
	var state_bytes: int = NetSessionMessages.encode_state(host_sim.tick, SimWire.encode(host_sim)).size()
	if state_bytes <= RoomRelay.MAX_PACKET_BYTES:
		return "the host's state is %d bytes, which one relayed packet holds: the test proves nothing" % state_bytes
	var client: NetClient = team.flights[1].coop.client
	client.sim.ships[0].hull -= 7.0
	if not team._until(func() -> bool: return client.resync.answers > 0):
		return "the code-joined player asked %d times and got no answer, desyncs %s: %s" % [
			client.resync.asked, client.desyncs, team.flights[1].coop.problems()]
	var found: int = client.desyncs.size()
	var matched: int = client.hash_checks
	var until: int = host_sim.tick + TICKS_AFTER
	if not team._until(func() -> bool: return client.sim.tick >= until):
		return "after the state the player did not fly on: %s" % team.flights[1].coop.problems()
	if client.resync.asked != 1 or client.desyncs.size() != found or client.hash_checks <= matched:
		return "after the state: asked %d times, %d more hashes matched, desyncs %s" % [
			client.resync.asked, client.hash_checks - matched, client.desyncs]
	if client.error != "" or team.flights[0].coop.problems() != "":
		return "after the state: '%s' '%s'" % [client.error, team.flights[0].coop.problems()]
	return ""

