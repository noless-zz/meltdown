extends RefCounted

## Any co-op player picks the next shaft (#2700, decision record 0019, RUN-1,
## MP-1, MP-2): a joiner's pick is held and sent to the host, the host takes
## the first valid pick for an open choice, and the whole team flies it. The
## last test is a co-op flow checker flow: a host and a joiner over 127.0.0.1,
## where the joiner picks and both go on to level 2 on its shaft.

const RUN_SEED: int = 2700
const TRIES: int = 3000


func test_a_shaft_pick_message_reads_back() -> String:
	var bytes: PackedByteArray = NetSessionMessages.encode_shaft_pick(2, "deep_shaft")
	var message: Dictionary = NetMessages.decode(bytes)
	if message.has("error"):
		return "the pick did not read back: %s" % message["error"]
	if message["type"] != NetSessionMessages.TYPE_SHAFT_PICK or message["level_index"] != 2 \
			or message["kind"] != "deep_shaft":
		return "read back as %s" % message
	if not NetSessionMessages.encode_shaft_pick(2, "").is_empty() \
			or not NetSessionMessages.encode_shaft_pick(256, "x").is_empty():
		return "a pick with no shaft or a level past 255 was encoded"
	var cut: PackedByteArray = bytes.slice(0, bytes.size() - 1)
	if not NetMessages.decode(cut).has("error"):
		return "a cut pick was read"
	return ""


func test_a_joiners_pick_is_held_and_the_host_takes_it() -> String:
	var host: CoopRun = CoopRun.new(RUN_SEED, true)
	var joiner: CoopRun = CoopRun.new(RUN_SEED, false)
	var offered: Array[String] = host.escape_for_choice({})
	joiner.escape_for_choice({})
	if offered.size() < 2:
		return "only %d shafts offered" % offered.size()
	var kind: String = offered[1]
	if joiner.choose(kind) or joiner.requested != kind or joiner.chose != "":
		return "the joiner's pick was not held for the host (requested '%s')" % joiner.requested
	if joiner.choose("no-such-shaft") or joiner.requested != kind:
		return "a shaft not on offer replaced the joiner's pick"
	if host.take_pick(1, host.state.level_index + 1, kind):
		return "the host took a pick for another level"
	if host.take_pick(1, host.state.level_index, "no-such-shaft"):
		return "the host took a shaft not on offer"
	var level_index: int = host.state.level_index
	if not host.take_pick(1, level_index, kind) or host.chose != kind or host.chosen_by != 1:
		return "the host did not take the joiner's pick"
	if not host.chosen_elsewhere():
		return "the host's panel would not close on the joiner's pick"
	if host.choose(offered[0]) or host.take_pick(2, level_index, offered[0]) or host.chose != kind:
		return "a later pick replaced the first one"
	if joiner.take_host_choice(level_index, kind) != "" or joiner.state.current_level_seed() \
			!= host.state.current_level_seed():
		return "the joiner did not follow the host to the picked shaft"
	return ""


func test_the_host_takes_no_pick_before_its_choice_opens() -> String:
	var host: CoopRun = CoopRun.new(RUN_SEED, true)
	if host.take_pick(1, host.state.level_index, "any") or host.chose != "":
		return "the host took a pick before its escape"
	return ""


func test_the_host_closing_its_own_panel_is_not_chosen_elsewhere() -> String:
	var host: CoopRun = CoopRun.new(RUN_SEED, true)
	var offered: Array[String] = host.escape_for_choice({})
	if not host.choose(offered[0]) or host.chosen_elsewhere() or host.chosen_by != 0:
		return "the host's own pick read as chosen elsewhere"
	return ""


## Flow: both reach the shaft choice, the joiner picks the second shaft, the
## host takes it as its next-level message goes out, and both fly level 2 on
## the joiner's shaft with matching seeds.
func test_a_joiners_pick_takes_both_players_to_its_shaft() -> String:
	var pair: AcceptanceCoopRunPair = AcceptanceCoopRunPair.new()
	var problem: String = pair.start(RUN_SEED)
	if problem == "":
		problem = _joiner_picks(pair)
	pair.stop()
	return problem


func _joiner_picks(pair: AcceptanceCoopRunPair) -> String:
	var offered: Array[String] = pair.host.coop_run.escape_for_choice({})
	if offered.size() < 2 or pair.bot.coop_run.escape_for_choice({}) != offered:
		return "host and joiner were not offered the same two or more shafts"
	var kind: String = offered[1]
	pair.bot.coop_run.choose(kind)
	var taken: bool = false
	for tries: int in TRIES:
		CoopNextLevel.follow(pair.bot)
		pair.tick()
		CoopNextLevel.follow(pair.host)
		if pair.host.coop_run.chose != "":
			taken = true
			break
		OS.delay_msec(1)
	if not taken:
		return "the host never took the joiner's pick"
	if pair.host.coop_run.chose != kind or pair.host.coop_run.chosen_by != pair.bot.coop.client.own_ship:
		return "the host took %s from ship %d, the joiner picked %s" % [pair.host.coop_run.chose,
			pair.host.coop_run.chosen_by, kind]
	var seed: int = pair.host.coop_run.state.current_level_seed()
	var problem: String = pair.move_on()
	if problem != "":
		return problem
	if pair.host.level_seed != seed or pair.bot.level_seed != seed or pair.bot.level_index != 1:
		return "level 2 flies seed %d on the host and %d on the joiner, the picked shaft's is %d" % [
			pair.host.level_seed, pair.bot.level_seed, seed]
	return ""
