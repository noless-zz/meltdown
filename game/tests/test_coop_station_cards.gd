extends RefCounted

## From one base to the other (#3292, COOP-7, CRW-2): the Co-op station gives the
## lobby the card of the pilot's own base and reads the teammate's out of it.


func test_two_bases_read_each_others_card() -> String:
	var pilots: Array[CoopBasePilot] = [_pilot(3), _pilot(1000)]
	var problem: String = _meet(pilots)
	for player: int in 2:
		var there: CoopStation = pilots[1 - player].hub.coop
		if problem != "":
			break
		var card: BaseCard = there.cards.of(there.lobby, player + 1)
		var home: BaseCard = pilots[player].hub.base_card()
		if card == null or home.error != "" or not card.equals(home):
			problem = "pilot %d reads another base than pilot %d has: %s" % [2 - player, player + 1,
				"none" if card == null else card.error]
		elif card.crew_roles.size() != [3, 1000][player]:
			problem = "the card has %d miners" % card.crew_roles.size()
	_stop(pilots)
	return problem


func test_a_base_without_a_card_still_plays_along() -> String:
	var pilots: Array[CoopBasePilot] = [_pilot(3), _pilot(3)]
	# As a save from a build with more roles would have it.
	pilots[1].level_start.run.profile.crew[1][Profile.CREW_ROLE] = "nobody_knows"
	var problem: String = _meet(pilots)
	var host: CoopStation = pilots[0].hub.coop
	var joiner: CoopStation = pilots[1].hub.coop
	if problem == "":
		var card: BaseCard = host.cards.of(host.lobby, 2)
		if card == null or card.error == "":
			problem = "the host can visit a base without a card"
		elif joiner.cards.of(joiner.lobby, 1).error != "":
			problem = "the joiner cannot visit the host: %s" % joiner.cards.of(joiner.lobby, 1).error
		elif host.cards.of(host.lobby, 3) != null:
			problem = "a player who is not there has a card"
	if problem == "":
		joiner.press(CoopStationRows.READY)
		if not CoopBasePilot.until(pilots, func() -> bool: return host.lobby.find(2).ready):
			problem = "the joiner lost their place"
	_stop(pilots)
	return problem


func test_bytes_that_are_no_card_are_refused_with_a_reason() -> String:
	var pilots: Array[CoopBasePilot] = [_pilot(3)]
	var cards: CoopStationCards = pilots[0].hub.coop.cards
	var good: PackedByteArray = BaseCardBytes.write(pilots[0].hub.base_card())
	var problem: String = cards.problem(good)
	if problem == "" and (cards.problem(good.slice(0, good.size() - 1)) == "" or cards.problem(CoopLobbyParty.plain(9)) == ""):
		problem = "a broken card was taken"
	if problem == "" and CoopStationCards.new().problem(good) == "":
		problem = "a station that knows no roles read a card"
	_stop(pilots)
	return problem


## A pilot at their base with `miners` miners.
static func _pilot(miners: int) -> CoopBasePilot:
	var pilot: CoopBasePilot = CoopBasePilot.new(3292 + miners)
	var run: RunWiring = pilot.level_start.run
	for index: int in miners:
		run.profile.crew.append({Profile.CREW_ID: "own-%d" % index, Profile.CREW_ROLE: run.roles.pick(index),
			Profile.CREW_RANK: index % 3 + 1})
	run.profile.stats.runs_won = miners
	return pilot


## Has the first host and the second join, until both have both cards.
static func _meet(pilots: Array[CoopBasePilot]) -> String:
	var host: CoopStation = pilots[0].hub.coop
	var joiner: CoopStation = pilots[1].hub.coop
	if host.press(CoopStationRows.HOST) != "":
		return "the lobby did not open"
	joiner.press("%s127.0.0.1:%d" % [CoopStationRows.JOIN_LAN, host.lobby_host.port])
	var met: Callable = func() -> bool:
		return joiner.lobby != null and host.cards.of(host.lobby, 2) != null and joiner.cards.of(joiner.lobby, 1) != null
	return "" if CoopBasePilot.until(pilots, met) else "the cards never came: %s" % joiner.join_problem


static func _stop(pilots: Array[CoopBasePilot]) -> void:
	for pilot: CoopBasePilot in pilots:
		pilot.stop()
