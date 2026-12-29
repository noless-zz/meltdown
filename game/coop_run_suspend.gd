class_name CoopRunSuspend
extends RefCounted

## The end of a co-op team's evening (#3209, RUN-8, MP-1, MP-2, MP-8, COOP-5,
## decision record 0027): at the shaft choice the host puts the run by for another
## day, and everyone comes home knowing it. `suspend` is the one call for it.
##
## It saves first (`CoopRunKeep`), so a refused save changes nothing, then tells every
## joiner. A joiner told goes home on the next frame, as after a lost host, but reads
## that the run is kept and is offered no Rejoin (`CoopRejoin.after`). The host follows
## once they have left: closing the game with the word would lose it on a bad link,
## and never pass it on through a room-code relay. What the last escape gave is
## banked on each pilot's way home, whether or not they had pressed on from the
## escape screen, and the run counts as neither won nor lost (`CoopRunStats`).
##
## Static, beside `CoopNextLevel`, whose `follow` calls it each frame. The state is
## the `CoopRun`'s; it writes no simulation state.

## What a joiner reads at the Co-op station, and one who was away when they press Rejoin.
const KEPT_REASON: String = "the host keeps the run for another day"
const HOST_REASON: String = "you kept the run for another day"
const NOT_HOSTING: String = "only the host of a team's run can suspend it"
## How long the host waits for the joiners to leave. On a good link it takes a few
## frames; this leaves a lost packet time to go again, and keeps nobody waiting for
## a headset that has frozen.
const LEAVE_MSEC: int = 2000


## Suspends the run of `flight`, the host's at its open shaft choice, into `store`.
## Returns "" or why not, and then nothing has changed. A vote decided by the time of
## the call wins; one still open is dropped.
static func suspend(flight: CoopFlight, store: CoopRunSaveStore) -> String:
	if flight == null or flight.coop_run == null or flight.end_reason != "" or flight.coop == null \
			or flight.coop.host == null:
		return NOT_HOSTING
	CoopNextLevel.follow(flight)  # Counts the votes that came since the last frame.
	var problem: String = CoopRunKeep.save(flight.coop_run, store)
	if problem != "":
		return problem
	flight.coop_run.put_by(flight.coop.host.time_msec)
	flight.coop.where = CoopLobbyMessages.encode_refused(KEPT_REASON)  # The door's answer to a Rejoin from now on.
	_tell(flight.coop_run, flight.coop.host)
	return ""


## Once per frame for the flight flown now: brings a joiner who was told home, and the
## host once every joiner has left. True while the run is suspended.
static func follow(flight: CoopFlight) -> bool:
	if not flight.is_host():
		if flight.coop.client == null or not flight.coop.client.run_suspended:
			return false
		flight.end_reason = KEPT_REASON
		return true
	var run: CoopRun = flight.coop_run
	if not run.suspended:
		return false
	var host: NetHost = flight.coop.host
	_tell(run, host)
	if host.present_ships() == [run.own_ship] or host.time_msec - run.suspended_msec >= LEAVE_MSEC:
		flight.end_reason = HOST_REASON
	return true


## Tells every joiner in the game who has not been told yet: also one whose Rejoin got in since.
static func _tell(run: CoopRun, host: NetHost) -> void:
	for ship: int in host.present_ships():
		if ship != run.own_ship and not run.suspend_told.has(ship) \
				and host.send_to_ship(ship, NetSessionMessages.encode_suspended()):
			run.suspend_told.append(ship)
