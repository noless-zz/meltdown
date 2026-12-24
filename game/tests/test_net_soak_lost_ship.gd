extends RefCounted

## A lost ship, its pod and a rejoin on a real level over a slow link (#2962,
## COOP-3, MP-8, MP-6, MP-2, ARC-2), once with the reactor alive and once with it
## already destroyed: `net_soak_lost_flight.gd` tells the story and judges it.
## `net_soak_30min.gd --lost-ship` flies more levels by hand.

const LostFlight := preload("res://tests/net_soak_lost_flight.gd")
const LostLevel := preload("res://tests/net_soak_lost_level.gd")
const LostPilot := preload("res://tests/net_soak_lost_pilot.gd")
const LINK_SEED: int = 7
## Short levels in which the player comes back while the pod is in tow.
const SEED_ALIVE: int = 20
const SEED_DESTROYED: int = 27


func test_a_ship_is_towed_home_and_a_player_rejoins_with_the_reactor_alive() -> String:
	return _fly(SEED_ALIVE, false)


func test_a_ship_is_towed_home_and_a_player_rejoins_in_the_meltdown() -> String:
	return _fly(SEED_DESTROYED, true)


func _fly(level_seed: int, after_reactor: bool) -> String:
	var flight: LostFlight = LostFlight.new(level_seed, after_reactor, LINK_SEED)
	var problem: String = flight.fly()
	print("  lost ship: %s" % flight.summary())
	if problem.is_empty() and not flight.level.towed_at_return:
		problem = "no pod was in tow when the state was sent, so a rejoin could lose a tow unseen"
	if problem.is_empty() and flight.ticks_compared < NetHost.HASH_INTERVAL:
		problem = "only %d ticks of the pod were compared" % flight.ticks_compared
	if problem.is_empty() and flight.soak.links.any(func(link: NetLink) -> bool: return link.lost == 0):
		problem = "a link lost no packet, so the loss was not exercised"
	return problem


## A level in which everything happened, for the test below to take from.
func _told(after_reactor: bool) -> LostLevel:
	var level: LostLevel = LostLevel.new(SEED_ALIVE, after_reactor)
	level.begun_at = 100
	level.meltdown_at = 90 if after_reactor else -1
	level.left_at = 110
	level.lost_at = 700
	level.towed_at = 750
	level.returned_at = 110 + LostPilot.AWAY_TICKS
	level.restored_at = 900
	level.in_play_at_return = true
	level.lost_flew_on = true
	level.leaver_flew_on = true
	return level


func test_a_flight_that_did_not_show_what_it_is_for_is_named() -> String:
	for after_reactor: bool in [false, true]:
		var whole: String = _told(after_reactor).missing()
		if not whole.is_empty():
			return "a whole flight is refused: %s" % whole
	var cases: Array[Array] = [
		[false, "lost_at", -1, "no ship was lost"],
		[false, "towed_at", -1, "no pod was towed"],
		[false, "restored_at", -1, "no pod reached the repair point"],
		[false, "lost_flew_on", false, "the repaired ship did not fly on"],
		[false, "returned_at", -1, "nobody came back"],
		[false, "returned_at", 709, "the player was away for 599 ticks, not 600"],
		[false, "in_play_at_return", false, "robots, parts, components and the alarm were not all in play at the return"],
		[false, "leaver_flew_on", false, "the ship of the player who came back did not fly on"],
		[false, "meltdown_at", 800, "the reactor was destroyed during the story"],
		[true, "meltdown_at", 720, "the reactor was not destroyed before the story"],
		[true, "meltdown_at", -1, "the reactor was not destroyed before the story"],
	]
	for case: Array in cases:
		var level: LostLevel = _told(case[0])
		level.set(case[1], case[2])
		if level.missing() != case[3]:
			return "with %s at %s it said '%s', not '%s'" % [case[1], case[2], level.missing(), case[3]]
	return ""
