class_name CoopFlightEnd
extends RefCounted

## When a co-op level ends early for this pilot, and what a joiner reads while that
## is not yet certain (MP-8, #2930), split out of `CoopFlight` to keep it under 250
## lines (#3253). The scene asks once per frame through `CoopFlight.ended_early`.
##
## Static; the reason and the watch on the host are kept on the flight, and it
## writes no simulation state.


## True from the frame the level ends early for this pilot, with the reason
## in `CoopFlight.end_reason`. Before the game starts: on the host, a launched
## player left or never reached the first level within
## `CoopFlight.START_WAIT_MSEC`, or its room-code relay failed (a next
## level starts without them, `CoopHandoff`); on a joiner, it was refused, or
## the host closed the game or never started it. Once the game
## is under way, only a joiner's host can be lost (MP-8): its connection
## dropped or it went silent (`CoopHostWatch`). There is no host migration,
## so the level ends for this pilot. `now_msec` is the scene's clock.
static func early(flight: CoopFlight, start_wait: CoopStartWait, now_msec: int) -> bool:
	if flight.end_reason != "":
		return true
	var coop: HostedCoop = flight.coop
	if coop == null or coop.client == null:
		return false
	if coop.waiting():
		flight.end_reason = start_wait.problem(flight, now_msec)
	elif not flight.is_host() and coop.client.next_level.is_empty() and not CoopEscapeTogether.leaving(flight):
		# Once the host moved on, its new game answers.
		if flight.watch == null:
			flight.watch = CoopHostWatch.new()
			flight.watch.start(coop.client, now_msec)
		elif flight.watch.observe(coop.client, now_msec, _level_ended(flight)):
			flight.end_reason = flight.watch.reason
	return flight.end_reason != ""


## What a joiner reads while the host is quiet in flight (#2930), or "": the
## host itself, a game that has not started and one that has ended wait for no one.
static func waiting_words(flight: CoopFlight) -> String:
	if flight.watch == null or flight.end_reason != "" or flight.coop == null \
			or not flight.coop.client.next_level.is_empty():
		return ""
	return flight.watch.silence.sign_text if flight.watch.sign_due() else ""


## Whether the agreed level has ended: from then on the host may be choosing
## the shaft and loading the next level, and be quiet for long (#2699), whether
## or not this pilot has pressed on from the escape screen yet.
static func _level_ended(flight: CoopFlight) -> bool:
	var agreed: Sim = flight.agreed_sim()
	return (agreed != null and agreed.outcome() != ExitRule.Outcome.RUNNING) \
		or (flight.coop_run != null and flight.coop_run.escape_taken)
