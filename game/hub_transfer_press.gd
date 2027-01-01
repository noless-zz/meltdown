class_name HubTransferPress
extends RefCounted

## What a press on each of the transfer terminal's rows does (#3337, COOP-8, CRW-2),
## apart from `HubTransfer` to keep that file short.
##
## An approval is for the list as the pilot sees it. So one pressed within
## `wait_seconds` of the other pilot's last change is refused, and so is one for more
## kinds than the screen has room for.


## Acts on a row's `action`; why it could not, or "".
static func act(terminal: HubTransfer, action: String) -> String:
	var before: String = terminal.screen()
	if action.begins_with(HubTransfer.DEAL):
		terminal.ask(int(action.trim_prefix(HubTransfer.DEAL)))
	elif action.begins_with(HubTransfer.KIND):
		terminal.kind = action.trim_prefix(HubTransfer.KIND)
		terminal.show_screen(HubTransfer.AMOUNT)
	match action:
		HubTransfer.READ:
			if terminal.unread.is_empty():
				terminal.coop.deals.take_told()
			else:
				terminal.unread.pop_front()
			terminal.show_screen(terminal.resting_screen())
		HubTransfer.COMPONENTS, HubTransfer.MINERS:
			terminal.show_screen(action)
		HubTransfer.BACK:
			if before == HubTransfer.AMOUNT:
				terminal.show_screen(_screen_of(terminal), HubTransfer.KIND + terminal.kind)
			else:
				terminal.show_screen(HubTransfer.LIST, before)
		HubTransfer.APPROVE:
			return _approve(terminal)
		HubTransfer.CLOSE:
			terminal.closing = true
			terminal.desk.close()
		HubTransfer.MORE, HubTransfer.TEN_MORE, HubTransfer.ALL, HubTransfer.LESS, HubTransfer.NONE:
			return _give(terminal, action)
	return ""


## How many of the chosen kind there would be on the list after `action`, as far as the
## pilot has them and one side has room for miners.
static func after(terminal: HubTransfer, action: String) -> int:
	var now: int = terminal.given().get(terminal.kind, 0)
	var chosen: Dictionary = terminal.stock.kind(terminal.kind)
	var most: int = chosen["have"]
	if chosen["group"] == DealStock.CREW and terminal.list() != null:
		most = mini(most, now + CoopLobbyDealSide.most_miners() - terminal.list().own.miners.size())
	match action:
		HubTransfer.MORE:
			return mini(now + 1, most)
		HubTransfer.TEN_MORE:
			return mini(now + 10, most)
		HubTransfer.ALL:
			return most
		HubTransfer.LESS:
			return maxi(now - 1, 0)
	return 0


static func _screen_of(terminal: HubTransfer) -> String:
	var component: bool = terminal.stock.kind(terminal.kind)["group"] == DealStock.COMPONENT
	return HubTransfer.COMPONENTS if component else HubTransfer.MINERS


static func _approve(terminal: HubTransfer) -> String:
	var words: HubTransferWords = terminal.words
	var deal: CoopLobbyDeal = terminal.list()
	if deal == null or not terminal.desk.is_open() or deal.own_approved:
		return ""
	if deal.is_empty():
		return words.say("empty_list")
	if terminal.approvals.since_change < words.wait_seconds:
		return words.say("just_changed", {"name": terminal.partner})
	if DealStock.counts_of(deal.others.components, deal.others.miners).size() > words.most_kinds():
		return words.say("too_many_kinds", {"most": words.most_kinds()})
	if terminal.desk.approve() == "":
		terminal.approvals.own_pressed()
	return ""


static func _give(terminal: HubTransfer, action: String) -> String:
	var words: HubTransferWords = terminal.words
	if terminal.list() == null or terminal.settling():
		return words.say("closing_now")
	var counts: Dictionary[String, int] = terminal.given()
	var kind: String = terminal.kind
	var count: int = after(terminal, action)
	var adds: bool = not action in [HubTransfer.LESS, HubTransfer.NONE]
	if adds and count == counts.get(kind, 0) and count < int(terminal.stock.kind(kind)["have"]):
		return words.say("too_many_miners", {"most": CoopLobbyDealSide.most_miners()})
	counts[kind] = count
	if count == 0:
		counts.erase(kind)
	if counts.size() > words.most_kinds():
		return words.say("too_many_kinds", {"most": words.most_kinds()})
	terminal.offer(counts)
	return ""
