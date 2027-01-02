class_name CoopStationRelay
extends RefCounted

## The Co-op station's room-code relay (#2297), moved out of `CoopStation` to
## keep that file short (#2393): what the station shows while the relay
## registers a room or takes a seat, and when it fails.


## Shows the room's code once the server answers, and why the room or the seat
## failed. A host whose room fails keeps its lobby for this network. True when
## a joiner's seat failed and the station should show the JOINING screen.
## `now` is the station's clock, which a joined lobby is polled with.
static func follow(station: CoopStation, now: float = 0.0) -> bool:
	station.relay.poll()
	if station.hosting and station.relay.code() != station.room_code:
		station.room_code = station.relay.code()
		station.changed = true
	var problem: String = station.relay.problem()
	if problem == "":
		return false
	# The host closes the room behind its last word, which may have come in this same poll
	# and says more than that the server ended the seat (#3142).
	if station.guest != null:
		station.guest.poll(now)
		if station.guest.lobby.refusal != "":
			problem = station.guest.lobby.refusal
	print("%s room code: %s" % [CoopFlight.LOG_PREFIX, problem])
	station.relay.stop()
	station.relay = null
	station.room_code = ""
	station.changed = true
	if not station.hosting and station.joining != "":
		if station.guest != null:
			station.guest.stop()
		station.guest = null
		station.lobby = null
		station.join_problem = problem
		return true
	return false
