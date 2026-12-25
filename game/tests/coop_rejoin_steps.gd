extends RefCounted

## Steps the rejoin flow tests share (#2963, MP-8): a player of a
## `CoopTeamFlights` team drops with the offer the hub reads, and later presses
## Rejoin on their own Co-op station and flies the flight it leaves. Loaded
## with `preload`.


## Player `player` drops, the offer read first as the hub reads it (#2393);
## the offer goes into `offers`. "" or what went wrong.
static func drop(team: CoopTeamFlights, player: int, offers: Array[CoopRejoin]) -> String:
	var flight: CoopFlight = team.flights[player]
	flight.end_reason = "the host went quiet"  # As the joiner's host watch says on a drop.
	var offer: CoopRejoin = CoopRejoin.after(flight, 0.0)
	if offer == null:
		return "player %d was offered no Rejoin" % player
	offers.append(offer)
	return team.drop(player)


## Player `player` presses Rejoin with `offer`, flies the flight it leaves and
## has their ship and the host's state back. "" or what went wrong.
static func rejoin(team: CoopTeamFlights, player: int, offer: CoopRejoin) -> String:
	var station: CoopStation = team.stations[player]
	station.offer_rejoin(offer)
	station.press(CoopStationRows.REJOIN)
	if not team._until(func() -> bool:
			station.poll(0.016)
			return station.flight != null or station.rejoin_gone != ""):
		return "player %d's Rejoin never got an answer" % player
	if station.flight == null:
		return "player %d's Rejoin is gone: %s" % [player, station.rejoin_gone]
	var flight: CoopFlight = station.take_flight()
	team.idle.erase(player)
	team.flights[player] = flight
	var problem: String = team._fly(player, flight)
	if problem != "":
		return "player %d's flight back did not start: %s" % [player, problem]
	var client: NetClient = flight.coop.client
	if not team._until(func() -> bool: return client.rejoined_at >= 0 or client.disconnected or client.error != ""):
		return "player %d never got the host's state back: %s %s" % [player, client.refusal, flight.coop.problems()]
	if client.own_ship != player or client.error != "":
		return "player %d came back on ship %d: %s" % [player, client.own_ship, flight.coop.problems()]
	return ""


## "" when player `player`'s run stands where the host's does: the same level
## index, shafts and seed, on the flight and in the run.
static func same_run(team: CoopTeamFlights, player: int) -> String:
	var host: CoopFlight = team.flights[0]
	var mine: CoopFlight = team.flights[player]
	if mine.coop_run == null or mine.coop_run == host.coop_run:
		return "player %d flies no run of their own" % player
	var theirs: RunState = host.coop_run.state
	var own: RunState = mine.coop_run.state
	if own.level_index != theirs.level_index or own.chosen != theirs.chosen \
			or own.current_level_seed() != theirs.current_level_seed():
		return "player %d's run is at level index %d with %s, seed %d; the host's at %d with %s, seed %d" % [
			player, own.level_index, own.chosen, own.current_level_seed(), theirs.level_index, theirs.chosen,
			theirs.current_level_seed()]
	if mine.level_index != host.level_index or mine.level_seed != host.level_seed:
		return "player %d flies level index %d seed %d, the host %d seed %d" % [player, mine.level_index,
			mine.level_seed, host.level_index, host.level_seed]
	return ""
