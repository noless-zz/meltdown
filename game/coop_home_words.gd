class_name CoopHomeWords
extends RefCounted

## Which of the Co-op station's words tell a pilot who came home early how the
## game ended for them (#3208, COOP-5, MP-8, CRF-2): nothing of the level was
## banked, what the team brought out is kept, or the game never started. The words
## themselves are the station's data (`CoopStationRows`, ARC-4).
##
## It looks at the last level the pilot was in, not at the last flight: a run's
## next level that never opened, or a Rejoin that never got in, comes after a level
## already banked or lost. So the base keeps one of these from flight to flight. It
## only reads the flights and writes no simulation state (MP-2).

## The run the two levels below are of; null for a launch of one level.
var _run: CoopRun = null
## The last level this pilot was in, and the last one banked for them; -1 for none.
var _flown: int = -1
var _banked: int = -1


## Call once `flight`'s end was banked, as far as it could be, and before its game closes.
func follow(flight: CoopFlight) -> void:
	if flight.rejoin == null and (flight.coop_run == null or flight.coop_run != _run):
		_flown = -1
		_banked = -1
	_run = flight.coop_run
	if flight.coop != null and not flight.coop.waiting():
		_flown = flight.level_index
	if flight.banked:
		_banked = flight.level_index


## The key of the station's words for the flight last followed.
func key() -> String:
	if _flown < 0:
		return CoopStationRows.NOT_STARTED
	return CoopStationRows.ENDED_KEPT if _banked >= _flown else CoopStationRows.ENDED_EARLY
