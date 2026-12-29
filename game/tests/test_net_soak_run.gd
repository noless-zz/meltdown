extends RefCounted

## A host and two joiners fly a run's three levels at 150 ms and 2% loss, on one
## link seed (#3022, MP-6, MP-8, RUN-1, MP-1): `net_soak_run_flight.gd` flies and
## judges it. To stay well under a minute of CI it flies 300 ticks a level and cuts the
## game's waits short; `net_soak_run.gd` flies 600 and sits them out, by hand.

const RunFlight := preload("res://tests/net_soak_run_flight.gd")
const LINK_SEED: int = 1


func test_a_team_goes_on_from_level_to_level_over_slow_links() -> String:
	var flight: RunFlight = RunFlight.new(LINK_SEED, false, true)
	var problem: String = _fly(flight)
	if problem == "" and flight.team.changes.max() > 3 * NetMeter.TICKS_PER_SECOND:
		problem = "a level change with everyone there took %s ticks" % flight.team.changes.max()
	return problem


func test_the_team_flies_on_when_a_joiner_is_cut_off_while_the_level_loads() -> String:
	var flight: RunFlight = RunFlight.new(LINK_SEED, true, true)
	var problem: String = _fly(flight)
	if problem == "" and flight.team.idle != [RunFlight.CUT]:
		problem = "players %s were cut off" % flight.team.idle
	return problem


## The links must hold back and lose as they say, or the two above show nothing.
func test_every_level_has_a_link_at_each_end_and_none_holds_the_hosts_own_player() -> String:
	var team: RunFlight.Team = RunFlight.Team.new(LINK_SEED)
	var problem: String = team.start(2, RunFlight.RUN_SEED)
	if problem == "" and (team.links.size() != 2 or team.flights[0].coop.host.link != team.links[0]
			or team.flights[1].coop.client.link != team.links[1] or team.flights[0].coop.client.link != null):
		problem = "level 1 is flown with %d links" % team.links.size()
	for link: NetLink in team.links:
		if problem == "" and (link.latency_msec != 150 or link.loss != 0.02 or not link.resend):
			problem = "a link holds %d ms and loses %.2f" % [link.latency_msec, link.loss]
	if problem == "" and (int(team.links[0].fate(0, 0)["delay_msec"]) != 0
			or int(team.links[0].fate(1, 0)["delay_msec"]) < 150):
		problem = "the host's own player is held back, or a joiner is not"
	team.stop()
	return problem


func _fly(flight: RunFlight) -> String:
	var problem: String = flight.fly()
	print("  run soak: %s" % flight.summary())
	return problem
