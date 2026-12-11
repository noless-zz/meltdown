extends "res://tests/reactor_checks.gd"

## Replays carry the level's reactor (#310, RUN-2, ARC-1, ARC-2): the same replay
## gives the same hash, its hull changes the hash, the reactor line reads back,
## and older formats are refused or read without one. Separate from
## `test_reactor.gd`, which keeps the level and simulation cases, so each file
## stays under the 300-line limit (issue #2122).


func test_the_same_replay_twice_gives_the_same_hash() -> String:
	var replay: Replay = _replay(40.0)
	var first: Sim = replay.run()
	var second: Sim = replay.run()
	if first == null or second == null:
		return replay.run_error
	if not first.reactor.destroyed:
		return "the replay never destroyed its reactor"
	if first.state_hash() != second.state_hash():
		return "two runs of one replay differ"
	var read: Replay = Replay.from_text(replay.to_text())
	if read.error != "":
		return read.error
	var third: Sim = read.run()
	if third == null or third.state_hash() != first.state_hash():
		return "the replay read back from text ends elsewhere"
	return ""


func test_changing_the_reactor_hull_in_the_replay_changes_the_hash() -> String:
	var weak: Sim = _replay(40.0).run()
	var strong: Sim = _replay(48.0).run()
	if weak.state_hash() == strong.state_hash():
		return "hull 40 and 48 end on the same hash"
	return ""


func test_the_reactor_line_follows_the_box_lines_and_reads_back() -> String:
	var replay: Replay = _replay(40.0)
	var lines: PackedStringArray = replay.to_text().split("\n")
	if lines[0] != "meltdown-replay %d" % ReplayRulesLine.PLAIN_VERSION or not lines[3].begins_with("box ") \
			or not lines[4].begins_with("reactor {"):
		return "header %s" % str(lines.slice(0, 5))
	var read: ReactorState = Replay.from_text(replay.to_text()).reactor
	if read == null or read.position_mm != Vector3i(0, 0, -30000) or read.radius_mm != 2000 \
			or read.max_hull != 40.0 or read.meltdown_seconds != 2.0:
		return "read back as %s" % ("null" if read == null else read.to_json())
	return ""


func test_a_reactor_line_in_an_older_format_names_the_line() -> String:
	var text: String = "meltdown-replay 12\nseed 1\nships 1\nbox 0 0 0 1 1 1\nreactor " \
		+ REACTOR_JSON + "\ninputs\n"
	var replay: Replay = Replay.from_text(text)
	if replay.error != "line 5: a reactor line needs format version 13 or later":
		return "got '%s'" % replay.error
	var twice: Replay = Replay.from_text(text.replace("replay 12", "replay 13")
		.replace("inputs", "reactor " + REACTOR_JSON + "\ninputs"))
	if twice.error != "line 6: 'reactor' appears twice":
		return "got '%s'" % twice.error
	return ""


func test_an_older_replay_still_reads_without_a_reactor() -> String:
	var replay: Replay = Replay.from_text(
		"meltdown-replay 12\nseed 1\nships 1\nbox -5000 -5000 -5000 5000 5000 5000\ninputs\n"
		+ "0 0 -1000 0 0 0 0 0 0 0\n")
	if replay.error != "":
		return replay.error
	var sim: Sim = replay.run()
	if sim == null or sim.reactor != null:
		return "an old replay ran with a reactor"
	return ""
