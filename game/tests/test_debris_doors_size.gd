extends RefCounted

## Keeps `gen/debris_doors.gd` under 260 lines (#2151), since each theme brings
## its own failed doors (RUN-4, GEN-4), and checks that the geometry moved to
## `DebrisDoorBoxes` is still reached through `DebrisDoors`. A file of its own
## so `test_generated_doors.gd` keeps its tests as they were.

const MAX_LINES: int = 260
const PATH: String = "res://gen/debris_doors.gd"


func test_debris_doors_stays_under_260_lines() -> String:
	var text: String = FileAccess.get_file_as_string(PATH)
	if text == "":
		return "could not read %s" % PATH
	var lines: int = text.split("\n").size()
	if text.ends_with("\n"):
		lines -= 1
	if lines > MAX_LINES:
		return "%s is %d lines, over %d" % [PATH, lines, MAX_LINES]
	return ""


func test_debris_doors_still_answers_for_its_geometry() -> String:
	var doors: DebrisDoors = DebrisDoors.new()
	if not (doors is DebrisDoorBoxes):
		return "DebrisDoors no longer extends DebrisDoorBoxes"
	if doors.thickness_mm != 500:
		return "a new door's thickness is %d mm, not 500" % doors.thickness_mm
	# A point 3 m out along x and 4 m along y from a 2 m cube's corner.
	var gap: int = DebrisDoors._gap_squared(Vector3i.ZERO, Vector3i(1000, 1000, 1000),
			Vector3i(4000, 5000, 0))
	if gap != 25000000:
		return "DebrisDoors._gap_squared gave %d, not 25000000" % gap
	if DebrisDoors._squared(-7) != 49:
		return "DebrisDoors._squared(-7) is not 49"
	return ""
