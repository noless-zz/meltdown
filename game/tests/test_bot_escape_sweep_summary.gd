extends "res://tests/bot_escape_sweep_checks.gd"

## The bot escape sweep's summary and lost lines (#377, #495, #534, DEV-6 gate G3,
## RUN-3, RUN-5): the summary line has the agreed shape, losses fall into three time
## buckets, the awake median is the middle value, and a robot summary carries the
## losses. Separate from `test_bot_escape_sweep.gd` (issue #2129): these cases build
## their results by hand and fly no seed, so they stay apart from the flown sweeps.

const Losses := preload("res://tests/bot_sweep_losses.gd")


func test_the_summary_line_has_the_agreed_shape() -> String:
	var result: Dictionary = {"seeds": 7, "cleared": 6, "escaped": 5, "looped": 2,
			"robots": false, "robots_destroyed": 0, "rate": 5.0 / 6.0}
	var line: String = Sweep.summary(result)
	var expected: String = 'MELTDOWN_BOT_ESCAPE {"seeds":7,"cleared":6,"escaped":5,"looped":2,"rate":0.8333}'
	if line != expected:
		return "summary \"%s\", expected \"%s\"" % [line, expected]
	var problem: String = _parses_with(line, ["seeds", "cleared", "escaped", "looped", "rate"])
	if problem != "":
		return problem
	if line.contains("robots"):
		return "a run without robots names robots: %s" % line
	var line_without_robots: String = line
	# The counts of uncleared seeds stay off a line without robots (#495).
	result["lost_before_reactor"] = 0
	result["timed_out"] = 1
	if Sweep.summary(result) != line_without_robots:
		return "the uncleared counts changed a line without robots: %s" % Sweep.summary(result)
	result["robots"] = true
	result["robots_destroyed"] = 31
	line = Sweep.summary(result)
	expected = 'MELTDOWN_BOT_ESCAPE {"seeds":7,"cleared":6,"escaped":5,"looped":2,"rate":0.8333,"robots_destroyed":31,"lost_before_reactor":0,"timed_out":1,"robots":true,"lost_under_10_s":0,"lost_10_to_60_s":0,"lost_over_60_s":0,"lost_awake_median":null}'
	if line != expected:
		return "robot summary \"%s\", expected \"%s\"" % [line, expected]
	return _parses_with(line, ["looped", "robots_destroyed", "lost_before_reactor", "timed_out",
			"robots", "lost_under_10_s", "lost_10_to_60_s", "lost_over_60_s",
			"lost_awake_median"])


## Hand-built lost seeds: `[seed, tick, awake]` each.
static func _lost(entries: Array) -> Array[Dictionary]:
	var lost: Array[Dictionary] = []
	for entry: Array in entries:
		lost.append({"seed": entry[0], "tick": entry[1], "awake": entry[2]})
	return lost


func test_losses_fall_into_three_time_buckets() -> String:
	# 10 s is 600 ticks and 60 s is 3600: the edges belong to the middle bucket.
	var cases: Dictionary[int, String] = {0: "lost_under_10_s", 599: "lost_under_10_s",
			600: "lost_10_to_60_s", 3600: "lost_10_to_60_s", 3601: "lost_over_60_s",
			36000: "lost_over_60_s"}
	for tick: int in cases:
		if Losses.bucket(tick) != cases[tick]:
			return "tick %d in %s, expected %s" % [tick, Losses.bucket(tick), cases[tick]]
	var counts: Dictionary[String, int] = Losses.buckets(_lost([[1, 30, 0], [2, 599, 0],
			[3, 1200, 0], [4, 4000, 0], [5, 9000, 0], [6, 20000, 0]]))
	var expected: Dictionary[String, int] = {"lost_under_10_s": 2, "lost_10_to_60_s": 1,
			"lost_over_60_s": 3}
	if counts != expected:
		return "buckets %s, expected %s" % [counts, expected]
	return ""


func test_the_awake_median_is_the_middle_value() -> String:
	if Losses.awake_median(_lost([[1, 10, 7], [2, 10, 0], [3, 10, 3]])) != 3.0:
		return "odd count: %.1f, expected 3.0" % Losses.awake_median(
				_lost([[1, 10, 7], [2, 10, 0], [3, 10, 3]]))
	var even: float = Losses.awake_median(_lost([[1, 10, 5], [2, 10, 1], [3, 10, 2], [4, 10, 3]]))
	if even != 2.5:
		return "even count: %.1f, expected 2.5" % even
	if Losses.awake_median(_lost([])) >= 0.0:
		return "nothing lost gave a median"
	return ""


func test_a_robot_summary_carries_the_losses_and_lost_lines() -> String:
	var result: Dictionary = {"seeds": 10, "cleared": 5, "escaped": 5, "looped": 0,
			"robots": true, "robots_destroyed": 12, "lost_before_reactor": 3, "timed_out": 0,
			"rate": 1.0, "debris": true,
			"lost": _lost([[2, 300, 4], [5, 1500, 1], [9, 5000, 2]])}
	var line: String = Sweep.summary(result)
	var expected: String = 'MELTDOWN_BOT_ESCAPE {"seeds":10,"cleared":5,"escaped":5,"looped":0,"rate":1.0000,"robots_destroyed":12,"lost_before_reactor":3,"timed_out":0,"robots":true,"lost_under_10_s":1,"lost_10_to_60_s":1,"lost_over_60_s":1,"lost_awake_median":2.0,"debris":true}'
	if line != expected:
		return "summary \"%s\", expected \"%s\"" % [line, expected]
	var lines: Array[String] = Losses.lines(result["lost"])
	var expected_lines: Array[String] = [
			'MELTDOWN_BOT_LOST {"seed":2,"seconds":5.00,"awake":4}',
			'MELTDOWN_BOT_LOST {"seed":5,"seconds":25.00,"awake":1}',
			'MELTDOWN_BOT_LOST {"seed":9,"seconds":83.33,"awake":2}']
	if lines != expected_lines:
		return "lost lines %s, expected %s" % [lines, expected_lines]
	# A run without robots keeps its line exactly as before (#534).
	result["robots"] = false
	result["debris"] = false
	if Sweep.summary(result).contains("lost"):
		return "a line without robots names losses: %s" % Sweep.summary(result)
	return ""
