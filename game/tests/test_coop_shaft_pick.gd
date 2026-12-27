extends RefCounted

## Every co-op player votes for the next shaft (#2700, #3151, decision record
## 0024, RUN-1, MP-1, MP-2): the messages, a vote held for the team, and the
## host's count in `CoopRun`. The rule alone is in `test_coop_shaft_vote`, the
## team over a network in `test_coop_flow_shaft_vote`.

const RUN_SEED: int = 2700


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


func test_the_votes_message_reads_back() -> String:
	var votes: Dictionary[int, String] = {2: "chute", 0: "deep_shaft"}
	var bytes: PackedByteArray = NetSessionMessages.encode_shaft_votes(3, votes, 10)
	var message: Dictionary = NetMessages.decode(bytes)
	if message.get("type", -1) != NetSessionMessages.TYPE_SHAFT_VOTES or message["level_index"] != 3 \
			or message["votes"] != votes or message["seconds_left"] != 10:
		return "read back as %s" % message
	var none: Dictionary[int, String] = {}
	if NetMessages.decode(NetSessionMessages.encode_shaft_votes(3, none, 0)).get("votes", votes) != none:
		return "a vote with nobody left did not read back"
	for size: int in bytes.size():
		if size > 0 and not NetMessages.decode(bytes.slice(0, size)).has("error"):
			return "the votes cut to %d bytes were read" % size
	bytes.append(0)
	if not NetMessages.decode(bytes).has("error"):
		return "votes with a byte too many were read"
	var nameless: Dictionary[int, String] = {1: ""}
	if not NetSessionMessages.encode_shaft_votes(3, nameless, 1).is_empty() \
			or not NetSessionMessages.encode_shaft_votes(256, votes, 1).is_empty() \
			or not NetSessionMessages.encode_shaft_votes(3, votes, 256).is_empty():
		return "votes with a field that does not fit were encoded"
	return ""


func test_the_host_counts_the_votes_and_the_joiner_follows() -> String:
	var host: CoopRun = CoopRun.new(RUN_SEED, true)
	var joiner: CoopRun = CoopRun.new(RUN_SEED, false)
	var offered: Array[String] = host.escape_for_choice({})
	joiner.escape_for_choice({})
	var level_index: int = host.state.level_index
	if offered.size() < 2:
		return "only %d shafts offered" % offered.size()
	host.count_votes([0, 1, 2], 0)
	for kind: String in [offered[0], offered[1]]:
		if joiner.choose(kind) or not joiner.holds(kind) or joiner.chose != "":
			return "the joiner's vote was not held (requested '%s')" % joiner.requested
	if joiner.choose("no-such-shaft") or joiner.requested != offered[1]:
		return "a shaft not on offer replaced the joiner's vote"
	if host.take_vote(1, level_index + 1, offered[1]) or host.take_vote(1, level_index, "no-such-shaft"):
		return "the host took a vote for another level or for a shaft not on offer"
	if host.choose(offered[0]) or not host.holds(offered[0]) or host.chosen_elsewhere():
		return "the host's own vote chose for the team"
	if not host.take_vote(1, level_index, offered[1]) or host.count_votes([0, 1, 2], 100) or host.chose != "":
		return "two votes of three chose"
	host.take_vote(2, level_index, offered[1])
	if not host.count_votes([0, 1, 2], 200) or host.chose != offered[1] or host.chosen_by != 1 or host.vote.tied:
		return "two votes to one took \"%s\", ship %d's" % [host.chose, host.chosen_by]
	if not host.chosen_elsewhere() or host.holds(offered[0]):
		return "the host's panel would not close on the team's choice"
	if host.choose(offered[0]) or host.take_vote(2, level_index, offered[0]) or host.count_votes([0, 1, 2], 300):
		return "a vote was taken after the choice"
	if joiner.take_host_choice(level_index, host.chose, 1, true) != "" or not joiner.vote.tied \
			or joiner.state.current_level_seed() != host.state.current_level_seed():
		return "the joiner did not follow the host to the chosen shaft"
	return "" if joiner.chosen_by == 1 else "the joiner keeps ship %d as the picker" % joiner.chosen_by


func test_the_host_takes_no_vote_before_its_choice_opens() -> String:
	var host: CoopRun = CoopRun.new(RUN_SEED, true)
	if host.take_vote(1, host.state.level_index, "any") or host.choose("any") or host.count_votes([0], 0) or host.chose != "":
		return "the host took a vote before its escape"
	return ""


func test_a_host_alone_takes_its_shaft_on_the_press() -> String:
	var host: CoopRun = CoopRun.new(RUN_SEED, true)
	var offered: Array[String] = host.escape_for_choice({})
	host.count_votes([0], 0)
	if not host.choose(offered[1]) or host.chose != offered[1] or host.chosen_by != 0 or host.vote.tied:
		return "alone, the press took \"%s\"" % host.chose
	return ""


## A joiner's confirm through the panel's wiring is held for the host: it plays
## the select sound, not the refusal, and the panel stays open. A confirm the
## run neither takes nor holds still sounds refused.
func test_a_joiners_held_pick_sounds_selected_and_keeps_the_panel_open() -> String:
	var joiner: CoopRun = CoopRun.new(RUN_SEED, false)
	var wiring: ShaftChoiceWiring = ShaftChoiceWiring.new()
	if not wiring.open(joiner, {}) or wiring.model.kinds.size() < 2:
		return "the joiner's panel did not open on two shafts"
	var kind: String = wiring.model.kinds[1]
	var heard: Array[String] = _confirm(wiring, joiner, 1)
	var result: String = ""
	if not wiring.is_open() or joiner.requested != kind:
		result = "held pick: panel open %s, requested '%s'" % [wiring.is_open(), joiner.requested]
	elif not heard.has(ShaftSoundTable.SELECT) or heard.has(ShaftSoundTable.REFUSED):
		result = "a held pick sounded %s" % [heard]
	else:
		joiner.requested = ""
		joiner.escape_taken = false  # No choice open now, so the confirm is neither taken nor held.
		heard = _confirm(wiring, joiner, 0)
		if not heard.has(ShaftSoundTable.REFUSED) or joiner.requested != "":
			result = "a refused pick sounded %s (requested '%s')" % [heard, joiner.requested]
	wiring.sounds.free()
	return result


## Presses confirm on row `row` (a release frame, then the press) and returns
## the sounds that frame asked for.
static func _confirm(wiring: ShaftChoiceWiring, run: CoopRun, row: int) -> Array[String]:
	if wiring.sounds == null:
		wiring.sounds = ShaftChoiceSounds.new()
		wiring.sounds.enabled = false
	wiring.model.highlight = row
	wiring.set("_actions", {DevMenuModel.CONFIRM: false})
	wiring.update(run, false, Transform3D.IDENTITY, false, 0.016)
	wiring.sounds.opened()
	wiring.set("_actions", {DevMenuModel.CONFIRM: true})
	wiring.update(run, false, Transform3D.IDENTITY, false, 0.3)
	return wiring.sounds.requested.duplicate()
