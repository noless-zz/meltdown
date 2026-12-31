extends RefCounted

## A deal cut at any step loses and doubles nothing, and ends by itself when the two are
## in one lobby again (#3336, COOP-8, MP-8, decision record 0031).


## After each write of either save every app stops, starts from its save, and the three
## open the next lobby.
func test_all_apps_stop_after_each_step_of_the_host_and_a_joiner() -> String:
	return _each_step("cut_host", 0, 1)


func test_all_apps_stop_after_each_step_of_two_joiners() -> String:
	return _each_step("cut_joiners", 1, 2)


## The second pilot hears "it is set aside" together with the first one's going.
func test_the_second_never_does_a_deal_whose_pilot_has_gone() -> String:
	for sent: bool in [false, true]:
		var bases: CoopDealBases = CoopDealBases.new("gone")
		var problem: String = _to_step(bases, 1, 2, 1)
		var before: Array[String] = bases.total()
		var theirs: Array[String] = bases.goods(2)
		if sent:
			bases.step(1)
		bases.station(1).press(CoopStationRows.LEAVE)
		if problem == "" and not bases.until(func() -> bool: return bases.station(2).lobby.players.size() == 2):
			problem = "pilot 1 never left"
		bases.run(20)
		if problem == "" and (bases.goods(2) != theirs or not bases._saved(2).deals.is_empty()):
			problem = "the second did it all the same"
		if problem == "" and (bases.told(1) != ["waiting"] or bases.told(2) != ["nothing"]):
			problem = "they were told %s and %s" % [bases.told(1), bases.told(2)]
		if problem == "" and not (bases.join(1) and bases.until(bases.all_clear)):
			problem = "pilot 1 never came back"
		if problem == "" and (bases.total() != before or not bases.settled() or bases.told(1) != ["waiting", "back_later"]):
			problem = "it was not taken back: %s" % [bases.told(1)]
		if bases.done(problem) != "":
			return "%s: %s" % ["the word was sent" if sent else "the word was not sent", problem]
	return ""


## Also called off at once, so that some see only the end of it.
func test_a_gathering_called_off_takes_it_back_in_the_same_lobby() -> String:
	for steps: int in [0, 1, 10]:
		var bases: CoopDealBases = CoopDealBases.new("gather")
		var problem: String = _to_step(bases, 1, 2, 1)
		var before: Array[String] = bases.total()
		if problem == "":
			bases.station(0).lobby_host.gather(true)
			bases.run(steps)
			bases.station(0).lobby_host.gather(false, "a test")
			bases.run(5)
			if not bases.until(func() -> bool: return bases.all_clear() and bases.settled()):
				problem = "it was never settled: %s, %s" % [bases.told(1), bases.told(2)]
			elif bases.total() != before:
				problem = "goods lost or doubled"
			else:
				problem = bases.agree(1, 2)  # And they can deal again.
		if bases.done(problem) != "":
			return "called off after %d steps: %s" % [steps, problem]
	return ""


## Set aside, then launched: nothing moves in the flight, and the next lobby ends it.
func test_a_launch_is_a_cut_and_nothing_is_done_in_the_flight() -> String:
	var bases: CoopDealBases = CoopDealBases.new("launch")
	var problem: String = _to_step(bases, 1, 2, 1)
	var before: Array[String] = bases.total()
	if problem == "":
		for i: int in 3:
			bases.station(i).press(CoopStationRows.READY)
		bases.station(0).lobby.set_ready(2, true)  # Not waited for: the deal would be done.
		bases.station(0).lobby.set_ready(3, true)
		bases.station(0).press(CoopStationRows.LAUNCH)
	if problem == "" and not bases.until(func() -> bool: return bases.pilots.all(func(pilot: CoopBasePilot) -> bool:
			return pilot.flight() != null and pilot.flight().agreed_sim() != null and pilot.flight().agreed_sim().tick > 60)):
		problem = "the team never flew"
	if problem == "" and (bases._saved(1).deals.pending.size() != 1 or not bases._saved(2).deals.is_empty()):
		problem = "the deal went on in the flight"
	bases.stop_apps()
	bases.start_apps()
	if problem == "":
		problem = bases.meet()
	if problem == "" and (bases.total() != before or not bases.settled() or bases.told(1) != ["back_later"]
			or bases.told(2) != ["back_later"]):
		problem = "it was not taken back: %s, %s" % [bases.told(1), bases.told(2)]
	return bases.done(problem)


## Back in the lobby under a new number while the host still holds the lost link.
func test_a_pilot_back_before_the_old_link_is_given_up() -> String:
	var bases: CoopDealBases = CoopDealBases.new("ghost")
	var problem: String = _to_step(bases, 1, 2, 1)
	var before: Array[String] = bases.total()
	if problem == "":
		var ghost: CoopLobbyGuest = bases.station(1).guest
		bases.station(1).guest = null  # Not polled any more, and says no goodbye.
		if not bases.join(1) or not bases.until(func() -> bool: return bases.settled() \
				and bases.station(1).deals.can_deal_with(3) and bases.station(2).deals.can_deal_with(4)):
			problem = "it was never settled: %s, %s" % [bases.told(1), bases.told(2)]
		elif bases.station(0).lobby.players.size() != 4:
			problem = "the old link was given up already, so this proves nothing"
		elif bases.total() != before or bases.told(1) != ["waiting", "back_later"]:
			problem = "it was not taken back: %s" % [bases.told(1)]
		ghost.stop()
	return bases.done(problem)


## The first cannot write the last step: it stays pending, and no new list opens on it.
func test_a_save_that_cannot_be_written_waits_for_the_next_lobby() -> String:
	var bases: CoopDealBases = CoopDealBases.new("locked")
	var problem: String = _to_step(bases, 0, 1, 1)
	var before: Array[String] = bases.total()
	bases.pilots[0].level_start.run.store.locked = true
	if problem == "" and not bases.until(func() -> bool: return not bases.told(0).is_empty() and not bases.told(1).is_empty()):
		problem = "nobody was told"
	bases.run(40)
	if problem == "" and (bases.told(0) != ["waiting"] or bases.told(1) != ["done"]):
		problem = "they were told %s and %s" % [bases.told(0), bases.told(1)]
	if problem == "" and (bases.desk(0).open_with(2) or bases.desk(1).open_with(1) or not bases.desk(1).open_with(3)):
		problem = "a new list opens before the last deal is settled, or none with anybody"
	bases.stop_apps()
	bases.start_apps()
	if problem == "":
		problem = bases.meet()
	if problem == "" and (bases.total() != before or not bases.settled() or bases.told(0) != ["done_later"]):
		problem = "it was not finished: %s" % [bases.told(0)]
	return bases.done(problem)


func _each_step(tag: String, one: int, two: int) -> String:
	for writes: int in [0, 1, 2, 3, 4]:
		var bases: CoopDealBases = CoopDealBases.new(tag)
		var problem: String = _to_step(bases, one, two, writes)
		var before: Array[String] = bases.total()
		var third: int = 3 - one - two
		var others: Array[String] = bases.goods(third)
		var apart: Array[Array] = [bases.goods(one), bases.goods(two)]
		bases.stop_apps()
		bases.start_apps()
		if problem == "":
			problem = bases.meet()
		bases.run(10)
		if problem == "" and (bases.total() != before or bases.goods(third) != others):
			problem = "goods lost or doubled"
		if problem == "" and not bases.settled():
			problem = "something of the deal is left in a save"
		# The second's write decides; the last one only drops the note.
		var wanted: Array = [[], ["back_later"], ["done_later"], [], []][writes]
		if problem == "" and (bases.told(one) != wanted or bases.told(two) != wanted):
			problem = "they were told %s and %s" % [bases.told(one), bases.told(two)]
		var changed: bool = bases.goods(two) != apart[1]
		if problem == "" and changed:
			problem = "the second's goods changed after the cut"
		if problem == "" and (bases.goods(one) != apart[0]) != (writes == 1 or writes == 2):
			problem = "the first has the wrong goods"
		if bases.done(problem) != "":
			return "after write %d: %s" % [writes, problem]
	return ""


## Meets, agrees and goes on until the two saves were written `writes` times.
static func _to_step(bases: CoopDealBases, one: int, two: int, writes: int) -> String:
	var problem: String = bases.meet()
	if problem == "":
		problem = bases.agree(one, two)
	if problem != "" or writes == 0:
		return problem
	var seen: int = 0
	var last: String = _files(bases)
	for tries: int in CoopDealBases.TRIES:
		for i: int in 3:
			bases.step(i)
			var now: String = _files(bases)
			if now != last:
				last = now
				seen += 1
				if seen == writes:
					return ""
		OS.delay_msec(1)
	return "only %d writes" % seen


static func _files(bases: CoopDealBases) -> String:
	return "".join(range(3).map(func(i: int) -> String: return FileAccess.get_file_as_string(bases._path(i))))
