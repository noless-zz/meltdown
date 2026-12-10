extends RefCounted

## Keeps `net/local_session.gd` under 260 lines (#2073), so M5's host and
## server modes (MP-2, MP-3) start from room to grow, and checks that the
## view's copies moved to `LocalSessionFrames` are still reached through the
## session. A file of its own so `test_local_session.gd` keeps its tests as
## they were.

const SESSION_FILE: String = "res://net/local_session.gd"
const SESSION_MAX_LINES: int = 260


func test_local_session_gd_stays_under_260_lines() -> String:
	var text: String = FileAccess.get_file_as_string(SESSION_FILE)
	if text == "":
		return "could not read %s" % SESSION_FILE
	var lines: int = text.split("\n").size()
	if text.ends_with("\n"):
		lines -= 1
	if lines > SESSION_MAX_LINES:
		return "%s is %d lines, over %d" % [SESSION_FILE, lines, SESSION_MAX_LINES]
	return ""


func test_the_session_is_its_frames_and_rolls_them_each_tick() -> String:
	var session: LocalSession = LocalSession.new(7)
	if not (session is LocalSessionFrames):
		return "LocalSession no longer extends LocalSessionFrames"
	if session.previous_ship() == session.current_ship():
		return "the two start snapshots of the ship are one copy"
	var before: ShipState = session.current_ship()
	if session.advance(ShipState.TICK_DT) != 1:
		return "one tick of time ran %d ticks" % session.ticks_last_advance
	if session.previous_ship() != before:
		return "the current ship copy did not become the previous one"
	if session.current_ship() == before or session.current_ship() == session.sim.ships[0]:
		return "the new current ship is not a fresh copy"
	return ""
