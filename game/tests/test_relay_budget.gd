extends RefCounted

## `RelayBudget` alone (#2295 review): a joiner at a client's real rate always
## passes, a burst over the rate is dropped, a quiet second forgives, and only
## dropping that lasts `ABUSE_SECONDS` cuts a connection off.


func test_a_joiner_at_game_rate_always_passes() -> String:
	var budget: RelayBudget = RelayBudget.new()
	var joiner: RefCounted = RefCounted.new()
	# Two packets a tick at the worst-case input size, for a minute.
	for tick: int in 3600:
		for _packet: int in 2:
			if budget.check(joiner, 120, false, tick / 60.0) != RelayBudget.PASS:
				return "a game-rate packet was refused at tick %d" % tick
	return ""


func test_packets_over_the_rate_are_dropped_and_a_quiet_second_forgives() -> String:
	var budget: RelayBudget = RelayBudget.new()
	var joiner: RefCounted = RefCounted.new()
	var passed: int = 0
	for _packet: int in RelayBudget.JOINER_PACKETS_PER_SECOND * 2:
		if budget.check(joiner, 10, false, 0.0) == RelayBudget.PASS:
			passed += 1
	if passed != RelayBudget.JOINER_PACKETS_PER_SECOND or budget.dropped != passed:
		return "at one instant %d passed and %d were dropped" % [passed, budget.dropped]
	# Four seconds of dropping, a quiet second, then five more: never cut off.
	var now: float = 0.0
	for second: int in 10:
		for step: int in 100:
			now = second + step / 100.0
			if second == 4:
				continue
			for _packet: int in 10:
				if budget.check(joiner, 10, false, now) == RelayBudget.CUT and second < 9:
					return "cut off at %.2f s, though a quiet second ended the first run" % now
	return ""


func test_dropping_for_the_abuse_time_cuts_off() -> String:
	var budget: RelayBudget = RelayBudget.new()
	var host: RefCounted = RefCounted.new()
	var now: float = 0.0
	while now < RelayBudget.ABUSE_SECONDS + 1.0:
		if budget.check(host, RelayBudget.HOST_BYTES_PER_SECOND, true, now) == RelayBudget.CUT:
			return "" if now >= RelayBudget.ABUSE_SECONDS else "cut off after only %.2f s" % now
		now += 0.01
	return "a host sending a second's bytes every 10 ms was never cut off"
