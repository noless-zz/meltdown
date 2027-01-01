class_name HubTransferRows
extends RefCounted

## The transfer terminal's rows for the screen it shows (#3337, COOP-8, CRW-2), as
## `HubOutside` wants them. Reads the terminal and changes nothing.
##
## A row keeps its place while its screen stays, whatever the other pilot does, so that
## the one the pilot is about to press never becomes another one under his thumb.


static func of(terminal: HubTransfer) -> Array[Dictionary]:
	var words: HubTransferWords = terminal.words
	match terminal.screen():
		HubTransfer.NEWS:
			return [_row(terminal.news()), _row(words.say("read"), HubTransfer.READ)]
		HubTransfer.LIST:
			return _list(terminal)
		HubTransfer.COMPONENTS:
			return _kinds(terminal, DealStock.COMPONENT)
		HubTransfer.MINERS:
			return _kinds(terminal, DealStock.CREW)
		HubTransfer.AMOUNT:
			return _amounts(terminal)
	return _front(terminal)


static func _front(terminal: HubTransfer) -> Array[Dictionary]:
	var words: HubTransferWords = terminal.words
	if terminal.desk == null:
		return [_row(words.say("no_lobby"))]
	var out: Array[Dictionary] = []
	for player: CoopLobbyPlayer in terminal.others():
		var name: Dictionary = {"name": player.name}
		if not terminal.at_home_with(player):
			out.append(_row(words.say("elsewhere", name)))
		elif terminal.may_deal(player):
			out.append(_row(words.say("deal_with", name), HubTransfer.DEAL + str(player.id)))
		else:
			out.append(_row(words.say("one_moment", name)))
	if out.is_empty():
		out.append(_row(words.say("nobody_here")))
	return out


static func _list(terminal: HubTransfer) -> Array[Dictionary]:
	var words: HubTransferWords = terminal.words
	var deal: CoopLobbyDeal = terminal.list()
	if deal == null or deal.number == 0:
		return [_row(words.say("opening", {"name": terminal.partner}))]
	var approve: String = words.say("approve")
	if terminal.settling():
		approve = words.say("both_approve")
	elif deal.own_approved:
		approve = words.say("waiting", {"name": terminal.partner})
	return [_row(words.say("components"), HubTransfer.COMPONENTS), _row(words.say("miners"), HubTransfer.MINERS),
		_row(approve, HubTransfer.APPROVE), _row(words.say("close"), HubTransfer.CLOSE)]


## Every component, or the kinds of miner this pilot has or has set aside.
static func _kinds(terminal: HubTransfer, group: String) -> Array[Dictionary]:
	var words: HubTransferWords = terminal.words
	var out: Array[Dictionary] = []
	var given: Dictionary[String, int] = terminal.given()
	for kind: Dictionary in terminal.stock.kinds:
		if kind["group"] != group or (group == DealStock.CREW and kind["have"] == 0 and kind["aside"] == 0):
			continue
		var text: String = words.say("component_row" if group == DealStock.COMPONENT else "miner_row", {"kind": kind["name"],
			"rank": kind["rank"], "given": given.get(kind["key"], 0), "have": kind["have"]})
		if kind["aside"] > 0:
			text = words.say("set_aside", {"row": text, "aside": kind["aside"]})
		out.append(_row(text, HubTransfer.KIND + str(kind["key"]) if kind["have"] > 0 else ""))
	if out.is_empty():
		out.append(_row(words.say("no_miners")))
	out.append(_row(words.say("back"), HubTransfer.BACK))
	return out


## Each row says how many there are on the list once it is pressed.
static func _amounts(terminal: HubTransfer) -> Array[Dictionary]:
	var have: int = terminal.stock.kind(terminal.kind)["have"]
	var out: Array[Dictionary] = []
	for action: String in [HubTransfer.MORE, HubTransfer.TEN_MORE, HubTransfer.ALL, HubTransfer.LESS, HubTransfer.NONE]:
		if action != HubTransfer.TEN_MORE or have > 10:
			out.append(_row(terminal.words.say(action, {"given": HubTransferPress.after(terminal, action), "have": have}), action))
	out.append(_row(terminal.words.say("back"), HubTransfer.BACK))
	return out


static func _row(text: String, action: String = "") -> Dictionary:
	return {"text": text, "action": action, "enabled": action != ""}
