extends RefCounted

## How long a co-op team waits for its pilots (#3151, decision record 0024,
## MP-1): until all are ready, or `wait_msec` after the first was.

const WAIT: int = 10000


func test_it_ends_when_every_pilot_is_ready() -> String:
	var wait: CoopTeamWait = CoopTeamWait.new()
	if wait.over([], [0, 1, 2], 500) or wait.left_msec != CoopTeamWait.NOT_RUNNING:
		return "the wait runs with nobody ready"
	if wait.over([1], [0, 1, 2], 1000) or wait.over([1, 0], [0, 1, 2], 1500):
		return "it ended before all were ready"
	return "" if wait.over([1, 0, 2], [0, 1, 2], 1600) else "it did not end with all ready"


func test_it_ends_its_time_after_the_first_was_ready() -> String:
	var wait: CoopTeamWait = CoopTeamWait.new()
	wait.over([], [0, 1], 0)
	if wait.wait_msec != WAIT:
		return "the shipped wait is %d ms" % wait.wait_msec
	if wait.over([1], [0, 1], 3000) or wait.left_msec != WAIT:
		return "%d ms were left at the first" % wait.left_msec
	if wait.over([1], [0, 1], 3000 + WAIT - 1) or wait.left_msec != 1:
		return "it ended early, or %d ms were left" % wait.left_msec
	return "" if wait.over([1], [0, 1], 3000 + WAIT) else "it did not end after %d ms" % WAIT


func test_a_pilot_who_left_is_not_waited_for_and_does_not_keep_the_time() -> String:
	var wait: CoopTeamWait = CoopTeamWait.new()
	wait.over([1], [0, 1, 2], 0)
	if not wait.over([1], [1], 100):
		return "it waits for pilots who left"
	wait = CoopTeamWait.new()
	wait.over([1], [0, 1, 2], 0)
	if wait.over([1], [0, 2], 9000) or wait.left_msec != CoopTeamWait.NOT_RUNNING:
		return "the time runs on for a pilot who left"
	if wait.over([0], [0, 2], 12000) or wait.left_msec != WAIT:
		return "the next pilot got %d ms" % wait.left_msec
	return "" if wait.over([0], [0, 2], 12000 + WAIT) else "the second time never ended"


func test_only_one_whole_number_in_range_is_taken() -> String:
	for text: String in ["", "[]", "{}", "{\"wait_msec\": 0}", "{\"wait_msec\": 60001}", "{\"wait_msec\": 1.5}",
			"{\"wait_msec\": true}", "{\"wait_msec\": \"5\"}", "{\"wait_msec\": 5, \"more\": 1}"]:
		if CoopTeamWait.parse(text) != -1:
			return "%s was taken" % text
	return "" if CoopTeamWait.parse("{\"wait_msec\": 60000}") == 60000 else "the longest wait was refused"
