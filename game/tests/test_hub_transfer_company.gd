extends "res://tests/hub_transfer_checks.gd"

## Who a pilot deals with at the transfer terminal and what is left of a deal that was cut
## (#3337; COOP-8, COOP-7, decision record 0031): the choice among two, a visitor at the
## terminal in the other's base, goods set aside, a full list, and a deal put right in the
## next lobby.


func test_with_two_others_he_picks_and_two_guests_cannot_deal() -> String:
	var problem: String = _open(1)
	if problem == "":
		problem = _meet(2)
	if problem == "":
		problem = _use()
	if problem == "":
		problem = _reads([_words("deal_with", {"name": "Pilot 2"}), _words("deal_with", {"name": "Pilot 3"})])
	if problem == "" and _hub.transfer.list() != null:
		problem = "a list opened with nobody chosen"
	var rows: Array = _terminal(0).rows().map(func(row: Dictionary) -> Array: return [row["text"], row["enabled"]])
	if problem == "" and rows != [[_words("deal_with", {"name": "Pilot"}), true], [_words("elsewhere", {"name": "Pilot 3"}), false]]:
		problem = "a guest is offered %s" % [rows]
	if problem == "":
		problem = _tell([HubTransfer.DEAL + "3"])
	if problem == "":
		problem = _reads([_words("they_give", {"name": "Pilot 3"})])
	_terminal(0).press(HubTransfer.DEAL + "1")
	if problem == "" and not _until(func() -> bool: return _terminal(0).news() == _hub.transfer.words.ended(CoopLobbyDeal.BUSY, "Pilot")):
		problem = "a third pilot reads \"%s\"" % _terminal(0).news()
	return _done(problem)


func test_a_visitor_deals_at_the_terminal_there() -> String:
	var problem: String = _open(1)
	if problem == "":
		problem = _meet(1)
	_stand(0, 2)  # He is at home, and the scene's pilot visits him.
	if problem == "" and not _has_card(2):
		problem = "his card never came"
	if problem == "":
		problem = _through(HubDock.VISIT + "2")
	if problem == "" and _hub.stations.ids != (["coop", "dock", "transfer"] as Array[String]):
		problem = "there he is offered %s" % [_hub.stations.ids]
	if problem == "" and not _until(func() -> bool: return _hub.transfer.others().size() == 1):
		problem = "the lobby never had them in one base"
	_run(40)
	if problem == "":
		problem = _use()
	if problem == "":
		problem = _tell([HubTransfer.COMPONENTS, "kind:cell_salts:0", HubTransfer.MORE, HubTransfer.BACK, HubTransfer.BACK])
	_settled(0)
	_run(100)
	if problem == "":
		problem = _tell([HubTransfer.APPROVE]) + _terminal(0).press(HubTransfer.APPROVE)
	if problem == "":
		problem = _reads([CoopDealWords.of(CoopDealWords.DONE, "Pilot 2")])
	if problem == "" and _others[0].level_start.run.profile.count_of("cell_salts") != 1:
		problem = "the host of the base got nothing"
	return _done(problem)


func test_what_is_set_aside_shows_and_cannot_be_given() -> String:
	var problem: String = _open(1)
	var profile: Profile = _hub.run.profile
	profile.deals.pending.append(PilotDeal.of(777, 999, DealGoods.of({"core_glass": 4, "scrap_alloy": 2},
		[{"role": "reactor_hand", "rank": 3, "story": "A. B."}]), DealGoods.new()))
	if problem == "":
		problem = _use()
	if problem == "":
		problem = _reads([_words("no_lobby"), _words("aside_title"), "4"])
	if problem == "":
		problem = _meet(1)
	_hub.transfer.ask(2)
	if problem == "":
		problem = _reads([_words("you_give")])
	if problem == "":
		problem = _tell([HubTransfer.COMPONENTS])
	if problem == "":
		problem = _reads(["Core Glass: 0 of 0, 4 set aside", "Scrap Alloy: 0 of 30, 2 set aside"])
	if problem == "" and _tell(["kind:core_glass:0"]) == "":
		problem = "what is set aside can be chosen"
	if problem == "":
		problem = _tell([HubTransfer.BACK, HubTransfer.MINERS])
	if problem == "":
		problem = _reads(["Reactor Hand, rank 3: 0 of 0, 1 set aside"])
	return _done(problem)


func test_a_side_takes_no_more_than_it_shows() -> String:
	var problem: String = _open(1)
	var profile: Profile = _hub.run.profile
	profile.bank({"core_glass": 5})
	for i: int in 120:
		profile.crew.append({Profile.CREW_ID: "crew-%d" % (i + 10), Profile.CREW_ROLE: _hub.run.roles.ids[i % 4],
			Profile.CREW_RANK: 1 if i < 100 else 2})
	if problem == "":
		problem = _meet(1)
	_hub.transfer.ask(2)
	_until(func() -> bool: return _hub.transfer.desk.is_open())
	var terminal: HubTransfer = _hub.transfer
	var kinds: Array[String] = ["cell_salts:0", "circuit_shards:0", "core_glass:0", "scrap_alloy:0", "surveyor:1", "shield_tech:1",
		"cargo_rigger:1", "reactor_hand:1"]
	for kind: String in kinds:
		terminal.press(HubTransfer.KIND + kind)
		if problem == "":
			problem = terminal.press(HubTransfer.MORE)
	terminal.press(HubTransfer.KIND + "surveyor:2")
	var refused: String = terminal.press(HubTransfer.MORE)
	if problem == "" and refused != _words("too_many_kinds", {"most": 8}):
		problem = "a ninth kind: \"%s\"" % refused
	terminal.press(HubTransfer.KIND + "surveyor:1")
	terminal.press(HubTransfer.ALL)
	terminal.press(HubTransfer.KIND + "shield_tech:1")
	terminal.press(HubTransfer.ALL)
	var miners: int = terminal.list().own.miners.size()
	refused = terminal.press(HubTransfer.MORE)
	if problem == "" and (miners != CoopLobbyDealSide.most_miners() or refused != _words("too_many_miners", {"most": miners})):
		problem = "with %d miners: \"%s\"" % [miners, refused]
	profile.spend({"core_glass": 5})  # As an upgrade built at the Workbench does.
	_run(2)
	if problem == "" and terminal.list().own.components.has("core_glass"):
		problem = "the list still gives what is gone"
	return _done(problem)


func test_a_deal_put_right_is_said_on_the_lobby_board_and_here() -> String:
	var problem: String = _open(1)
	if problem == "":
		problem = _meet(1)
	_hub.coop.deals.told.append({"id": 2, "name": "Pilot 2", "end": CoopDealWords.BACK_LATER,
		"text": CoopDealWords.of(CoopDealWords.BACK_LATER, "Pilot 2")})
	var said: String = str(_hub.coop.rows_maker.labels["deal_back_later"]).format({"name": "Pilot 2"})
	var board: Array = _hub.coop.rows().map(func(row: Dictionary) -> String: return row["text"])
	var ready: int = board.find(_hub.coop.rows_maker.labels["mark_ready"])
	if problem == "" and (board.find(said) < 0 or board.find(said) != ready - 1):
		problem = "the lobby's rows are %s" % [board]
	_run(3)
	if problem == "" and _hub.stations.signs.sign_of(HubTransfer.STATION).text != _words("sign_news"):
		problem = "the terminal's sign does not call him"
	if problem == "":
		problem = _use()
	if problem == "":
		problem = _reads([CoopDealWords.of(CoopDealWords.BACK_LATER, "Pilot 2")])
	if problem == "" and _hub.transfer.list() != null:
		problem = "a list opened over what he has to read"
	if problem == "":
		problem = _tell([HubTransfer.READ])
	board = _hub.coop.rows().map(func(row: Dictionary) -> String: return row["text"])
	if problem == "" and board.has(said):
		problem = "it stays on the board once it was read"
	_hub.coop.deals.told.append({"id": 2, "name": "Pilot 2", "end": CoopDealWords.DONE_LATER, "text": "later"})
	_hub.coop.deals.told.append({"id": 2, "name": "Pilot 2", "end": CoopDealWords.WAITING, "text": "waiting"})
	_hub.close()
	if problem == "" and _hub.coop.deals.told.map(func(one: Dictionary) -> String: return one["text"]) != ["waiting"]:
		problem = "the base closes and keeps %s" % [_hub.coop.deals.told]
	return _done(problem)
