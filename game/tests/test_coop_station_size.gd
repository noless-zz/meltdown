extends RefCounted

## Keeps `coop_station.gd` under 250 lines (#3301, DEV-2), since every new part
## of co-op at the base passes through it. What its rows do and how it gets into
## a lobby are in `CoopStationPress` and `CoopStationJoin`; the tests in
## `test_coop_station*.gd` still reach both through `CoopStation.press`.

const FILE: String = "res://coop_station.gd"
const UNDER_LINES: int = 250


func test_coop_station_stays_under_250_lines() -> String:
	var text: String = FileAccess.get_file_as_string(FILE)
	if text == "":
		return "could not read %s" % FILE
	var lines: int = text.strip_edges(false, true).split("\n").size()
	if lines >= UNDER_LINES:
		return "%s is %d lines, not under %d" % [FILE, lines, UNDER_LINES]
	return ""
