extends RefCounted

## Keeps `coop_flight.gd` under 250 lines (#3253, DEV-2), since nearly every co-op
## change passes through it. Opening the game on the network and the early end are
## in `CoopFlightOpening` and `CoopFlightEnd`; the co-op tests still reach both
## through `CoopFlight.fly`, `ended_early` and `waiting_words`.

const FILE: String = "res://coop_flight.gd"
const UNDER_LINES: int = 250


func test_coop_flight_stays_under_250_lines() -> String:
	var text: String = FileAccess.get_file_as_string(FILE)
	if text == "":
		return "could not read %s" % FILE
	var lines: int = text.strip_edges(false, true).split("\n").size()
	if lines >= UNDER_LINES:
		return "%s is %d lines, not under %d" % [FILE, lines, UNDER_LINES]
	return ""
