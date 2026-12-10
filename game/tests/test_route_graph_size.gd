extends RefCounted

## Keeps `net/level_route.gd` and `gen/opening_graph.gd` under 260 lines
## (#2079, DEV-1), so the next change to the bot's route or the debris guard has
## room, and checks the parts moved to `LevelRouteSegments` and
## `OpeningGraphWalk` are still reached through the original classes. A file
## of its own so the route and opening graph tests keep their tests as they were.

const MAX_LINES: int = 260
const FILES: Array[String] = ["res://net/level_route.gd", "res://gen/opening_graph.gd"]
## Two rooms joined by a 4 m overlap, as `LevelDef` wants.
const TWO_ROOMS: String = """{
	"boxes": [
		{"min": [-6.0, -3.0, -10.0], "max": [6.0, 3.0, 0.0]},
		{"min": [-6.0, -3.0, -24.0], "max": [6.0, 3.0, -6.0]}
	],
	"start": {"position": [0.0, 0.0, -2.0], "facing": [0.0, 0.0, -1.0]},
	"robots": [],
	"reactor": {"position": [0, 0, -20], "radius": 1, "hull": 40, "meltdown_seconds": 60},
	"debris": []
}"""


func test_route_and_graph_files_stay_under_260_lines() -> String:
	for path: String in FILES:
		var text: String = FileAccess.get_file_as_string(path)
		if text == "":
			return "could not read %s" % path
		var lines: int = text.split("\n").size()
		if text.ends_with("\n"):
			lines -= 1
		if lines > MAX_LINES:
			return "%s is %d lines, over %d" % [path, lines, MAX_LINES]
	return ""


func test_the_moved_parts_are_still_reached_through_the_classes() -> String:
	var level: LevelDef = LevelDef.parse_json(TWO_ROOMS)
	if level.error != "":
		return level.error
	var route: LevelRoute = LevelRoute.new(level)
	if not (route is LevelRouteSegments):
		return "LevelRoute no longer extends LevelRouteSegments"
	if LevelRoute.EPSILON != LevelRouteSegments.EPSILON:
		return "LevelRoute.EPSILON is not the base's"
	var a: BoxBounds = level.union.boxes[0]
	var b: BoxBounds = level.union.boxes[1]
	if LevelRoute.opening_centre(a, b) != Vector3(0.0, 0.0, -8.0):
		return "opening centre was %s" % LevelRoute.opening_centre(a, b)
	if not LevelRoute.segment_held(level.union, Vector3(0, 0, -2), Vector3(0, 0, -20), 1.0):
		return "the straight line down both rooms was not held"
	var graph: OpeningGraph = OpeningGraph.new(level, 1.0)
	if not (graph is OpeningGraphWalk):
		return "OpeningGraph no longer extends OpeningGraphWalk"
	if graph.opening_count() != 1:
		return "the graph has %d openings, not 1" % graph.opening_count()
	if not graph.connected([false]) or graph.connected([true]):
		return "connected did not follow the one opening"
	return ""
