extends "res://tests/hub_transfer_checks.gd"

## The transfer terminal in the main scene, used with the stick and A beside another pilot
## over 127.0.0.1 (#3337; COOP-8, COOP-7, CRW-2, CMF-3, CMF-8): closed without company, a
## deal from the first row to both saves on a hopping and on a walking preset, and what
## takes an approval back.


func test_it_says_why_it_is_closed() -> String:
	var problem: String = _open(1)
	if problem == "":
		problem = _use()
	if problem == "":
		problem = _reads([_words("no_lobby")])
	AcceptanceBaseWalk.leave_station(_main, _hub)
	if problem == "" and _hub.stations.signs.sign_of(HubTransfer.STATION).text != _words("sign_closed"):
		problem = "its sign says \"%s\"" % _hub.stations.signs.sign_of(HubTransfer.STATION).text
	if problem == "":
		problem = _meet(1)
	_stand(0, 2)  # Pilot 2 goes home.
	_run(60)
	if problem == "":
		problem = _use()
	if problem == "":
		problem = _reads([_words("nobody_here")])
	return _done(problem)


func test_a_deal_from_the_first_row_to_both_saves() -> String:
	for preset: int in [1, 3]:
		var problem: String = _whole_deal(preset)
		if problem != "":
			return "preset %d: %s" % [preset, problem]
	return ""


func _whole_deal(preset: int) -> String:
	var problem: String = _open(preset)
	var mine: Profile = _hub.run.profile
	var role: String = mine.crew[1][Profile.CREW_ROLE]
	if problem == "":
		problem = _meet(1)
	if problem == "" and _hub.stations.signs.sign_of(HubTransfer.STATION).text != _words("sign_open"):
		problem = "its sign says \"%s\"" % _hub.stations.signs.sign_of(HubTransfer.STATION).text
	if problem == "":
		problem = _use()  # Opens the list by itself: there is nobody to choose.
	if problem == "":
		problem = _reads([_words("you_give"), _words("they_give", {"name": "Pilot 2"}), _words("not_approved")])
	if problem == "":
		problem = _tell([HubTransfer.COMPONENTS, "kind:scrap_alloy:0", HubTransfer.TEN_MORE, HubTransfer.LESS, HubTransfer.BACK])
	if problem == "" and _hub.text.selected().get("do", "") != "kind:scrap_alloy:0":
		problem = "back from a kind he is on %s" % _hub.text.selected()
	if problem == "":
		problem = _tell([HubTransfer.BACK, HubTransfer.MINERS, "kind:%s:1" % role, HubTransfer.MORE, HubTransfer.BACK, HubTransfer.BACK])
	var other: HubTransfer = _terminal(0)
	if problem == "" and (other.screen() != HubTransfer.LIST or not other.sign_words().contains("waits")):
		problem = "the other terminal shows %s, its sign \"%s\"" % [other.screen(), other.sign_words()]
	if problem == "":
		for action: String in [HubTransfer.MINERS, "kind:surveyor:1", HubTransfer.ALL]:
			problem += other.press(action)
	if problem == "" and not _settled(0):
		problem = "the two never read one list"
	if problem == "" and (_hub.transfer.list().own.components != {"scrap_alloy": 9} or _hub.transfer.list().others.miners.size() != 3):
		problem = "on the list are %s and %s" % [_hub.transfer.list().own.components, _hub.transfer.list().others.miners]
	_run(100)
	if problem == "":
		problem = _tell([HubTransfer.APPROVE])
	if problem == "":
		problem = _reads([_words("waiting", {"name": "Pilot 2"}), _words("approved"), _words("not_approved")])
	if problem == "" and (mine.crew.size() != 3 or mine.banked["scrap_alloy"] != 30):
		problem = "one approval moved goods"
	if problem == "":
		problem = other.press(HubTransfer.APPROVE)
	if problem == "":
		problem = _reads([CoopDealWords.of(CoopDealWords.DONE, "Pilot 2")])
	var theirs: Profile = _others[0].level_start.run.profile
	if problem == "" and (mine.crew.size() != 5 or theirs.crew.size() != 4 or mine.banked["scrap_alloy"] != 21 \
			or theirs.banked["scrap_alloy"] != 29):
		problem = "after it they have %s and %s, crews of %d and %d" % [mine.banked, theirs.banked, mine.crew.size(), theirs.crew.size()]
	if problem == "" and mine.to_json() != FileAccess.get_file_as_string(PROFILE_PATH):
		problem = "the save on disk is another one"
	if problem == "" and not _until(func() -> bool: return _hub.room.crowd.shown() == 5 and not _hub.visit.changing()):
		problem = "the tavern was not drawn again"  # He presses nothing in the dark (#3338).
	if problem == "":
		problem = _tell([HubTransfer.READ])
	if problem == "":
		problem = _reads([_words("deal_with", {"name": "Pilot 2"})])
	return _done(problem)


func test_a_change_takes_both_approvals_back_and_says_who_made_it() -> String:
	var problem: String = _open(1)
	if problem == "":
		problem = _meet(1)
	if problem == "":
		problem = _use()
	var other: HubTransfer = _terminal(0)
	if problem == "":
		problem = _tell([HubTransfer.APPROVE])
	if problem == "":
		problem = _reads([_words("empty_list")])
	if problem == "":
		problem = _tell([HubTransfer.COMPONENTS, "kind:scrap_alloy:0", HubTransfer.MORE, HubTransfer.BACK, HubTransfer.BACK])
	_settled(0)
	if problem == "":
		problem = _tell([HubTransfer.APPROVE])
	if problem == "":
		problem = _reads([_words("waiting", {"name": "Pilot 2"})])
	for action: String in [HubTransfer.COMPONENTS, "kind:core_glass:0", HubTransfer.MORE]:
		other.press(action)
	if problem == "":
		problem = _reads([_words("they_changed"), _words("approve")])
	if problem == "":  # Too soon after the other side changed to have seen it.
		problem = _tell([HubTransfer.APPROVE])
	if problem == "" and not _hub.stations.screen(HubTransfer.STATION).texts().has(_words("just_changed", {"name": "Pilot 2"})):
		problem = "an approval right after a change reads %s" % [_shown()]
	_run(100)
	if problem == "":
		problem = other.press(HubTransfer.APPROVE)
	if problem == "":
		problem = _reads([_words("approved")])
	if problem == "":
		problem = _tell([HubTransfer.COMPONENTS, "kind:scrap_alloy:0", HubTransfer.MORE])
	if problem == "":
		problem = _reads([_words("you_changed")])
	if problem == "" and not _until(func() -> bool: return other.approvals.own_undone == HubTransferApprovals.BY_THE_OTHER):
		problem = "the other terminal says \"%s\"" % other.approvals.own_undone
	if problem == "" and (_hub.run.profile.banked["scrap_alloy"] != 30 or not _hub.run.profile.deals.is_empty()):
		problem = "something moved"
	return _done(problem)


func test_closing_the_list_is_told_to_the_other_one_only() -> String:
	var problem: String = _open(1)
	if problem == "":
		problem = _meet(1)
	if problem == "":
		problem = _use()
	if problem == "":
		problem = _tell([HubTransfer.CLOSE])
	if problem == "":
		problem = _reads([_words("deal_with", {"name": "Pilot 2"})])
	if problem == "" and not _terminal(0).news().begins_with("Pilot closed"):
		problem = "the other reads \"%s\"" % _terminal(0).news()
	_run(40)
	if problem == "":
		problem = _tell([HubTransfer.DEAL + "2"])
	if problem == "":
		problem = _reads([_words("you_give")])
	_others[0].hub.coop.press(CoopStationRows.LEAVE)
	if problem == "":
		problem = _reads([_hub.transfer.words.ended(CoopLobbyDeal.GONE, "Pilot 2")])
	return _done(problem)
