extends "res://tests/hub_transfer_checks.gd"

## The goods on the transfer terminal's picture in the main scene (#3337, COOP-8, CRW-2):
## it is all a pilot has to judge a deal by before both saves change for good, so each side
## shows that side's own goods, and follows the other pilot with no press here. With it,
## what is refused when the picture cannot show everything, and a list that ends with this
## pilot's own lobby.


func test_each_side_shows_its_own_goods_and_how_many() -> String:
	var problem: String = _open_list()
	var role: String = _hub.run.profile.crew[1][Profile.CREW_ROLE]
	if problem == "":
		problem = _tell([HubTransfer.COMPONENTS, "kind:scrap_alloy:0", HubTransfer.TEN_MORE, HubTransfer.MORE, HubTransfer.BACK,
			HubTransfer.BACK, HubTransfer.MINERS, "kind:%s:1" % role, HubTransfer.MORE, HubTransfer.BACK, HubTransfer.BACK])
	if problem == "":
		problem = _other_gives("core_glass:0", 3)
	if problem == "":
		problem = _other_gives("reactor_hand:3", 2)
	if problem == "":
		problem = _draws({"goods:0:scrap_alloy:0": "11", "goods:0:%s:1" % role: "1", "goods:1:core_glass:0": "3",
			"goods:1:reactor_hand:3": "2"})
	if problem == "" and not (_heading(0).contains(_words("you_give")) and _heading(1).contains(_words("they_give", {"name": "Pilot 2"}))):
		problem = "over the goods it says \"%s\" and \"%s\"" % [_heading(0), _heading(1)]
	return _done(problem)


func test_the_other_sides_number_follows_with_no_press_here() -> String:
	var problem: String = _open_list()
	if problem == "":
		problem = _other_gives("core_glass:0", 1)
	if problem == "":
		problem = _draws({"goods:1:core_glass:0": "1"})
	# Nobody has approved, so nothing but the number is different from here on.
	if problem == "":
		problem = _other_gives("core_glass:0", 1)
	if problem == "":
		problem = _draws({"goods:1:core_glass:0": "2"})
	if problem == "":
		problem = _terminal(0).press(HubTransfer.NONE)
	if problem == "":
		problem = _draws({})
	return _done(problem)


## Another build may have more kinds than this one has room for, and its terminal lets them
## on the list. What is not shown is not approved.
func test_more_kinds_than_the_picture_shows_are_not_approved() -> String:
	var problem: String = _open_list()
	var most: int = _hub.transfer.words.most_kinds()
	var many: Dictionary[String, int] = {}
	for i: int in most + 1:
		many["goods_%d" % i] = 1
	for count: int in [most + 1, most]:
		if count == most:
			many.erase("goods_%d" % most)
		if problem == "":
			problem = _terminal(0).desk.offer(CoopLobbyDealSide.of(many))
		if problem == "" and not _until(func() -> bool: return _hub.transfer.list().others.components.size() == count):
			problem = "%d kinds never came" % count
		_run(100)
		var refused: String = _hub.transfer.press(HubTransfer.APPROVE)
		if problem == "" and refused != (_words("too_many_kinds", {"most": most}) if count > most else ""):
			problem = "approving %d kinds says \"%s\"" % [count, refused]
		var approved: bool = _hub.transfer.list().own_approved
		if problem == "" and count > most and approved:
			problem = "%d kinds are approved" % count
	if problem == "" and not _until(func() -> bool: return _hub.transfer.list().own_approved):
		problem = "as many as it shows cannot be approved"
	return _done(problem)


func test_his_own_lobby_ends_under_an_open_list() -> String:
	var problem: String = _open_list()
	if problem == "":
		problem = _reads([_words("you_give")])
	_hub.coop.press(CoopStationRows.LEAVE)
	if problem == "" and not _until(func() -> bool: return _hub.coop.lobby == null):
		problem = "he is still in the lobby"
	if problem == "":
		problem = _reads([_hub.transfer.words.ended(CoopLobbyDeal.GONE, "Pilot 2")])
	if problem == "":
		problem = _tell([HubTransfer.READ])
	if problem == "":
		problem = _reads([_words("no_lobby")])
	return _done(problem)


## The pilot is at the terminal with an empty list between him and one other.
func _open_list() -> String:
	var problem: String = _open(1)
	if problem == "":
		problem = _meet(1)
	if problem == "":
		problem = _use()
	if problem == "" and not _settled(0):
		problem = "no list opened"
	return problem


## The other pilot puts `more` of `kind` on the list, at their own terminal.
func _other_gives(kind: String, more: int) -> String:
	var problem: String = _terminal(0).press(HubTransfer.KIND + kind)
	for i: int in more:
		if problem == "":
			problem = _terminal(0).press(HubTransfer.MORE)
	return problem if problem != "" or _settled(0) else "the two never read one list"


## Waits until the goods drawn are `wanted`, a number by item id and no others; what is
## drawn instead, or "".
func _draws(wanted: Dictionary[String, String]) -> String:
	return "" if _until(func() -> bool: return _goods() == wanted) else "it draws %s, not %s" % [_goods(), wanted]


func _goods() -> Dictionary[String, String]:
	var out: Dictionary[String, String] = {}
	var view: HubBoardView = _view()
	if view != null and view.visible:
		for id: String in view.items:
			if id.begins_with("goods:"):
				out[id] = " ".join(view.item_texts(id))
	return out


func _heading(side: int) -> String:
	return " ".join(_view().item_texts("side:%d" % side))
