extends RefCounted

## Keeps `core/replay.gd` under 260 lines (#2074), so the hold's actions
## (LOT-4) and M5's per-client inputs start from room to grow, and checks that
## the walls moved to `ReplayBoxes` are still reached through the replay. A
## file of its own so `test_replay.gd` keeps its tests as they were.

const REPLAY_FILE: String = "res://core/replay.gd"
const REPLAY_MAX_LINES: int = 260


func test_replay_gd_stays_under_260_lines() -> String:
	var text: String = FileAccess.get_file_as_string(REPLAY_FILE)
	if text == "":
		return "could not read %s" % REPLAY_FILE
	var lines: int = text.split("\n").size()
	if text.ends_with("\n"):
		lines -= 1
	if lines > REPLAY_MAX_LINES:
		return "%s is %d lines, over %d" % [REPLAY_FILE, lines, REPLAY_MAX_LINES]
	return ""


func test_the_replay_is_its_boxes_and_round_trips_them() -> String:
	var replay: Replay = Replay.new(7, 1)
	if not (replay is ReplayBoxes):
		return "Replay no longer extends ReplayBoxes"
	if replay.walls() != null or replay.bounds() != null:
		return "a replay without boxes has walls"
	replay.set_box(Vector3i(-5000, -5000, -40000), Vector3i(5000, 5000, 5000))
	replay.add_box(Vector3i(-2000, -2000, -60000), Vector3i(2000, 2000, -39000))
	if not replay.has_box or replay.box_min_mm != Vector3i(-5000, -5000, -40000):
		return "the first box is not kept as the run's bounds"
	var back: Replay = Replay.from_text(replay.to_text())
	if back.error != "":
		return "the written replay does not load: %s" % back.error
	if back.box_mins_mm != replay.box_mins_mm or back.box_maxs_mm != replay.box_maxs_mm:
		return "the boxes changed on the way through text"
	if back.to_text() != replay.to_text():
		return "the replay text changed after loading it back"
	return ""
