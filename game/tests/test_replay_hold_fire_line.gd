extends RefCounted

## A replay's hold fire line (#3098, ARC-2, MP-2): it round-trips in its own
## format version, a replay without it has the rule off and is written as
## before, and a bad line is refused.

const LINE: String = "hold_fire {\"seconds\":2.5}"


func _text(version: int, extra: String) -> String:
	return "meltdown-replay %d\nseed 1\nships 1\n%sinputs\n0 0 0 0 0 0 0 0 0 0 0 0\n" % [version, extra]


func test_the_line_round_trips() -> String:
	var replay: Replay = Replay.from_text(_text(34, LINE + "\n"))
	if replay.error != "":
		return replay.error
	if replay.hold_fire == null or replay.hold_fire.seconds != 2.5:
		return "the line was not read"
	var text: String = replay.to_text()
	if not text.begins_with("meltdown-replay 34\n") or not text.contains("\n" + LINE + "\n"):
		return "written back as:\n%s" % text
	var sim: Sim = replay.run()
	if sim == null or sim.rules.hold_fire == null or sim.rules.hold_fire.ticks() != 150:
		return "the run flew without the replay's rule"
	return ""


func test_without_the_line_it_is_off_and_written_as_before() -> String:
	var replay: Replay = Replay.from_text(_text(34, ""))
	if replay.error != "" or replay.hold_fire != null or replay.run().rules.hold_fire != null:
		return "a replay without the line has the rule on, or '%s'" % replay.error
	if replay.to_text().begins_with("meltdown-replay 34") or replay.to_text().contains("hold_fire"):
		return "a replay without the rule was written with it"
	return ""


func test_bad_lines_are_refused() -> String:
	var cases: Dictionary[String, String] = {
		_text(33, LINE + "\n"): "line 4: a hold_fire line needs format version 34 or later",
		_text(34, LINE + "\n" + LINE + "\n"): "line 5: 'hold_fire' appears twice",
		_text(34, "hold_fire {}\n"): "line 4: hold_fire: missing key \"seconds\"",
		LINE + "\n" + _text(34, ""): "line 1: the first line must be 'meltdown-replay <version>'",
	}
	for text: String in cases:
		var replay: Replay = Replay.from_text(text)
		if replay.error != cases[text]:
			return "%s: got '%s'" % [text.c_escape(), replay.error]
	return ""
