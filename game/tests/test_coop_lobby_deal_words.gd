extends RefCounted

## What the host does with the words two headsets say about their saves, and who may hand
## in a new ship and card (#3336, COOP-8, MP-11).


func test_a_word_goes_to_the_one_it_is_for_and_says_who_said_it() -> String:
	var rig: CoopDealRig = CoopDealRig.new()
	rig.begin()
	rig.desks[2].post.say(3, CoopLobbyDealPost.STATE, 7, 0, 5, [8, 9])
	rig.flow()
	var heard: Array[Dictionary] = rig.desks[3].post.take()
	if heard.size() != 1 or not rig.desks[1].post.take().is_empty() or not rig.desks[2].post.take().is_empty():
		return "%d words came to player 3" % heard.size()
	var word: Dictionary = heard[0]
	if word["id"] != 2 or word["word"] != CoopLobbyDealPost.STATE or word["value"] != 7 or word["ask"] != 5 \
			or word["numbers"] != [8, 9]:
		return "it came as %s" % word
	return "" if rig.desks[3].post.take().is_empty() else "it came twice"


func test_words_for_nobody_after_the_launch_or_without_end_are_dropped() -> String:
	var rig: CoopDealRig = CoopDealRig.new()
	rig.begin()
	for to: int in [2, 9]:  # Themselves, and nobody.
		rig.desks[2].post.say(to, CoopLobbyDealPost.WHO, 7)
	rig.flow()
	if rig.table.dropped != 2:
		return "%d words were dropped" % rig.table.dropped
	rig.now += 1.0
	rig.table_steps()
	for _word: int in 500:
		rig.desks[2].post.say(3, CoopLobbyDealPost.WHO, 7)
	rig.send(2)
	rig.hear_all(2)
	rig.desks[1].post.say(3, CoopLobbyDealPost.WHO, 7)  # Another's words still pass.
	rig.flow()
	var passed: int = rig.desks[3].post.take().size()
	if passed != CoopLobbyDealTable.WORDS_PER_SECOND + 1:
		return "%d words were passed on in one moment" % passed
	rig.now += 1.0
	rig.lobby.launched = CoopLaunch.new(1, 2, ["a"])
	rig.desks[2].post.say(3, CoopLobbyDealPost.DONE, 7)
	rig.flow()
	return "" if rig.desks[3].post.take().is_empty() else "a word was passed on in the flight"


func test_a_word_no_build_says_is_refused() -> String:
	var many: Array[int] = []
	many.resize(CoopLobbyDealPost.MOST_NUMBERS + 5)
	many[-1] = 6
	var whole: Dictionary = CoopLobbyMessages.decode(CoopLobbyDealPost.encode(0, 1, CoopLobbyDealPost.NO, 0, 1, many))
	if whole.has("error") or whole["numbers"].size() != CoopLobbyDealPost.MOST_NUMBERS or whole["numbers"][-1] != 6:
		return "the newest numbers were not sent: %s" % whole
	var unknown: Dictionary = CoopLobbyMessages.decode(CoopLobbyDealPost.encode(0, 1, CoopLobbyDealPost.NO + 1, 0, 1, []))
	return "" if unknown.has("error") else "word %d was read" % unknown["word"]


func test_no_list_opens_with_an_unsettled_pilot() -> String:
	var rig: CoopDealRig = CoopDealRig.new()
	rig.begin()
	rig.desks[1].unsettled[2] = true
	if rig.desks[1].open_with(2):
		return "it was asked for"
	return "" if rig.desks[1].open_with(3) else "no list opens with anyone else"


func test_an_agreed_list_is_given_to_the_terminal_and_to_the_saves() -> String:
	var rig: CoopDealRig = CoopDealRig.new()
	rig.open_list()
	rig.desks[1].approve()
	rig.desks[2].approve()
	rig.flow()
	for id: int in [1, 2]:
		var agreed: Array[CoopLobbyDeal] = rig.desks[id].take_agreed()
		if agreed.size() != 1 or agreed[0] != rig.desks[id].take_ended() or not rig.desks[id].take_agreed().is_empty():
			return "player %d has %d agreed lists" % [id, agreed.size()]
	for id: int in [1, 2, 3]:
		var may: int = 0
		while rig.table.renewals.take(id):
			may += 1
		if may != (0 if id == 3 else CoopLobbyRenewals.PER_LIST):
			return "player %d may renew %d times" % [id, may]
	rig.desks[1].open_with(2)
	rig.flow()
	rig.desks[1].close()
	rig.flow()
	return "" if rig.desks[1].take_agreed().is_empty() else "a closed list counts as agreed"


## A joiner who hands in card after card: only the ones the host lets count, and the
## newest of them goes round, not each.
func test_nobody_has_cards_sent_round_without_end() -> String:
	var party: CoopLobbyParty = CoopLobbyParty.new()
	party.step_s = 0.02
	var problem: String = party.open()
	for joiner: int in 2:
		party.join(CoopLobbyParty.plain(5 + joiner))
	if problem == "" and not party.until(func() -> bool: return party.guests[1].lobby.cards.bytes_of(2) == CoopLobbyParty.plain(5)):
		problem = "the first card never came"
	# Two other pilots: each may have ended an old deal with this one.
	for mark: int in range(20, 30):
		party.guests[0].renew(CoopLobbyParty.ship(), CoopLobbyParty.plain(mark))
	var seen: Dictionary[int, bool] = {}
	party.until(func() -> bool:
		seen[party.guests[1].lobby.cards.bytes_of(2)[0]] = true
		return party.now > 5.0)
	if problem == "" and (seen.keys() != [5, 21] or party.host.lobby.cards.bytes_of(2) != CoopLobbyParty.plain(21)):
		problem = "the other joiner saw cards %s" % [seen.keys()]
	party.stop()
	return problem


func test_a_renewed_card_waits_its_turn_and_only_the_newest_goes() -> String:
	var cards: CoopLobbyCards = CoopLobbyCards.new()
	var sent: Array[int] = []
	cards.put(1, CoopLobbyParty.plain(1))
	for tenth: int in 21:
		cards.pass_time(tenth * 0.1)
		if tenth in [0, 1, 2]:
			cards.renew(1, CoopLobbyParty.plain(2 + tenth))
		if not cards.take_due(2).is_empty():
			sent.append(tenth)
	if sent != [0, 20] or cards.bytes_of(1) != CoopLobbyParty.plain(4):
		return "it was sent at tenths %s" % [sent]
	return ""


func test_a_ship_that_cannot_join_is_not_taken_later() -> String:
	var lobby: CoopLobby = CoopLobby.new()
	lobby.join("Pilot", CoopLobbyParty.ship())
	lobby.cards.put(1, CoopLobbyParty.plain(1))
	if lobby.renew(1, "no ship", CoopLobbyParty.plain(2)) or lobby.renew(4, CoopLobbyParty.ship(), CoopLobbyParty.plain(2)):
		return "a bad ship or an unknown pilot was taken"
	if lobby.players[0].ship != CoopLobbyParty.ship() or lobby.cards.bytes_of(1) != CoopLobbyParty.plain(1):
		return "the refused one changed something"
	lobby.launched = CoopLaunch.new(1, 2, ["a"])
	return "" if not lobby.renew(1, CoopLobbyParty.ship(), CoopLobbyParty.plain(2)) else "taken after the launch"


func test_the_words_are_data_and_each_end_has_its_own() -> String:
	var text: String = FileAccess.get_file_as_string(CoopDealWords.FILE)
	var words: Dictionary = CoopDealWords.parse(text)
	if words.is_empty():
		return "the file was refused"
	var said: Dictionary[String, bool] = {}
	for end: String in CoopDealWords.ENDS:
		var line: String = CoopDealWords.of(end, "Noa")
		if not line.contains("Noa") or line.contains("{") or said.has(line):
			return "\"%s\" says \"%s\"" % [end, line]
		said[line] = true
	for bad: String in ["", "[]", text.replace("\"done\"", "\"dun\""), text.replace("{name}", "them")]:
		if not CoopDealWords.parse(bad).is_empty():
			return "a bad file was taken: %s" % bad
	return ""
