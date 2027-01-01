class_name HubTransfer
extends RefCounted

## The transfer terminal beside the dock hatch (#3337; COOP-8, COOP-7, CRW-2, MP-2,
## decision record 0031): a station of the room whose rows come from here
## (`HubOutside`), so it is chosen, walked up to and pressed as the hatch is, on every
## comfort preset.
##
## Two pilots of a lobby who stand in one base, either's own, build a list together:
## each puts their own components and miners on it, and both approve it. The list is the
## lobby's (`CoopLobbyDealDesk`) and the saves are `CoopStationDeals`'; this only shows
## the one and presses for the pilot. `HubTransferRows` has the rows,
## `HubTransferTiles` the two sides with who has approved, and `HubTransferPress` what a
## press does.
##
## It sits beside `main.gd` because it reads the net layer's lobby, which neither the
## view nor `meta/` may.

const STATION: String = "transfer"
const DEFAULT_FILE: String = "res://data/hub/transfer.json"
## What it shows (`screen`): whom to deal with, how a deal ended, the list, the kinds to
## give of one sort, and how many of one kind.
const FRONT: String = "front"
const NEWS: String = "news"
const LIST: String = "list"
const COMPONENTS: String = "components"
const MINERS: String = "miners"
const AMOUNT: String = "amount"
## Row actions; a lobby id comes after DEAL and a kind (`DealStock`) after KIND.
const DEAL: String = "deal:"
const KIND: String = "kind:"
const READ: String = "read"
const APPROVE: String = "approve"
const CLOSE: String = "close"
const BACK: String = "back"
const MORE: String = "more"
const TEN_MORE: String = "ten_more"
const ALL: String = "all"
const LESS: String = "less"
const NONE: String = "none"

## The base's Co-op station, whose lobby this is about; set as the base opens.
var coop: CoopStation = null
var words: HubTransferWords
## What the pilot has to give; null without a profile.
var stock: DealStock = null
## The kind whose amount is being chosen.
var kind: String = ""
## The other pilot of the list, kept for when they are gone.
var partner: String = ""
## This pilot's end of the list in the lobby; null without one.
var desk: CoopLobbyDealDesk = null
## How lists that were not agreed ended, in words, until the pilot has read them.
var unread: Array[String] = []
## Whether this pilot has just asked to close the list, and so knows how it ended.
var closing: bool = false
var approvals: HubTransferApprovals = HubTransferApprovals.new()

var _lobby: CoopLobby = null
var _run: RunWiring = null
var _components: ComponentList = null
## Each own miner's story by id, worked out once as it takes milliseconds for a full hall.
var _stories: Dictionary[String, String] = {}
var _screen: String = FRONT
var _came_from: String = ""
var _in_use: bool = false
var _drawn: Array = []
var _rows: Array[Dictionary] = []


func _init(text: String = FileAccess.get_file_as_string(DEFAULT_FILE)) -> void:
	words = HubTransferWords.new(text)
	if words.error != "":
		print("[meltdown] the transfer terminal's words were not read: %s" % words.error)


## The base opens on `run`, whose miners tell `told` in crew order (`HubStories`); null
## when nobody worked that out.
func open(run: RunWiring, components: ComponentList, told: Variant = null) -> void:
	_run = run
	_components = components
	_stories.clear()
	stock = null
	if run == null or run.profile == null:
		return
	var stories: Array = told if told is Array else CrewStories.shipped(run.roles).of_crew(run.profile)
	for i: int in mini(stories.size(), run.profile.crew.size()):
		_stories[str(run.profile.crew[i][Profile.CREW_ID])] = str(stories[i])
	_count()


## The base closes. What was put right in this lobby has been said there.
func close() -> void:
	_leave_lobby()
	_lobby = null
	unread.clear()
	_in_use = false
	_screen = FRONT
	_drawn = []
	_rows = []
	if coop != null:
		coop.deals.told = CoopDealWords.without_later(coop.deals.told)


func title() -> String:
	return words.say("title")


func screen() -> String:
	return _screen


## Kept until something they say changes: a press and its drawing ask many times.
func rows() -> Array[Dictionary]:
	if _rows.is_empty():
		_rows = HubTransferRows.of(self)
	return _rows


## The row a screen starts on when the pilot comes back to it; "" for the first.
func start_at() -> String:
	return _came_from


func drawing(selected: String = "") -> Dictionary:
	return HubTransferTiles.drawing(self, selected)


## What the sign over the terminal says (`HubStationSigns`).
func sign_words() -> String:
	if list() != null and not _in_use:
		return words.say("sign_waits", {"name": partner})
	if news() != "":
		return words.say("sign_news")
	return words.say("sign_open" if list() != null or others().any(may_deal) else "sign_closed")


## The list being built, or null.
func list() -> CoopLobbyDeal:
	return desk.deal if desk != null else null


## Whether both have approved and the list takes no more changes.
func settling() -> bool:
	return desk != null and desk.is_settling()


## How many of each kind this pilot gives, as the list has it.
func given() -> Dictionary[String, int]:
	var deal: CoopLobbyDeal = list()
	return DealStock.counts_of(deal.own.components, deal.own.miners) if deal != null else DealStock.counts_of({}, [])


## The oldest end the pilot has not read yet, or "".
func news() -> String:
	if not unread.is_empty():
		return unread[0]
	return str(coop.deals.told[0]["text"]) if coop != null and not coop.deals.told.is_empty() else ""


## The other pilots in the base this one is in.
func others() -> Array[CoopLobbyPlayer]:
	var out: Array[CoopLobbyPlayer] = []
	var me: CoopLobbyPlayer = _lobby.find(_lobby.my_id) if _lobby != null else null
	if me != null:
		for player: CoopLobbyPlayer in _lobby.players:
			if player != me and player.base == me.base:
				out.append(player)
	return out


## Whether the base both are in is one of theirs, as the host asks too.
func at_home_with(player: CoopLobbyPlayer) -> bool:
	return player.base == player.id or player.base == _lobby.my_id


func may_deal(player: CoopLobbyPlayer) -> bool:
	return at_home_with(player) and coop.deals.can_deal_with(player.id)


## Acts on a row's `action`; why it could not, or "" (`HubTransferPress`).
func press(action: String) -> String:
	var refused: String = HubTransferPress.act(self, action)
	_rows = []
	return refused


## How many of each kind this pilot gives from now on, as far as there are any.
func offer(counts: Dictionary[String, int]) -> void:
	var goods: DealGoods = stock.goods(counts, _stories)
	var refused: String = desk.offer(CoopLobbyDealSide.of(goods.components, goods.miners))
	if refused != "" and desk.is_open():
		print("[meltdown] the terminal's list was not changed: %s" % refused)


## Shows `shown`, and on coming back to it the row that does `from`.
func show_screen(shown: String, from: String = "") -> void:
	_screen = shown
	_came_from = from


## What the terminal shows when the pilot is in the middle of nothing.
func resting_screen() -> String:
	if list() != null:
		return LIST
	return NEWS if news() != "" else FRONT


## Asks player `id` for a list; the terminal shows it at once.
func ask(id: int) -> void:
	if desk != null and desk.open_with(id):
		show_screen(LIST)


## One frame of `seconds` at the open base of `hub`, after the lobby was heard. True when
## the terminal or its sign has something else to show.
func follow(hub: HubWiringBase, seconds: float) -> bool:
	var open_lobby: CoopLobby = coop.lobby if coop != null else null
	if open_lobby != _lobby:
		_leave_lobby()
		_lobby = open_lobby
		desk = _lobby.deal_desk if _lobby != null else null
	_hear_ends()
	_count()
	var deal: CoopLobbyDeal = list()
	var was: String = _screen
	if approvals.follow(deal, seconds) and deal != null:
		partner = _name_of(deal.other)
		_screen = LIST
	_take_into_use(hub.stations != null and hub.stations.in_use == STATION)
	if deal == null or _screen in [FRONT, NEWS]:
		_screen = resting_screen()
	var differs: bool = _differs(deal)
	if differs:
		_rows = []
	if was != _screen and hub.text != null and hub.text.station == STATION:
		HubTextChoose.first_row(hub.text)
	return differs


## An open list has ended with the lobby by now (`CoopLobbyHost.stop`, `CoopLobbyGuest.stop`).
func _leave_lobby() -> void:
	_hear_ends()
	desk = null


func _hear_ends() -> void:
	if desk == null:
		return
	var ended: CoopLobbyDeal = desk.take_ended()
	while ended != null:
		var said: String = words.ended(ended.state, _name_of(ended.other))
		if said != "" and not (closing and ended.state == CoopLobbyDeal.CLOSED):
			unread.append(said)
		closing = false
		ended = desk.take_ended()


## Counts the pilot's stores again when they changed, and takes off the list what is not
## there any more, as after building an upgrade with it.
func _count() -> void:
	if _run == null or _run.profile == null:
		return
	if stock != null and stock.sign == DealStock.sign_of(_run.profile, _components):
		return
	stock = DealStock.of(_run.profile, _run.roles, _components)
	if list() != null and not settling():
		offer(given())


## The pilot comes to the terminal or leaves it. With one other pilot there is nobody to
## choose, so the list opens by itself, once, unless there is something to read first.
func _take_into_use(now: bool) -> void:
	if now == _in_use:
		return
	_in_use = now
	_came_from = ""
	_screen = resting_screen()
	if now and _screen == FRONT and others().size() == 1 and may_deal(others()[0]):
		ask(others()[0].id)


func _name_of(id: int) -> String:
	var player: CoopLobbyPlayer = _lobby.find(id) if _lobby != null else null
	return player.name if player != null else partner


## Whether anything shown is not as it was at the last call.
func _differs(deal: CoopLobbyDeal) -> bool:
	var shown: Array = [_screen, _in_use, _lobby != null, news(), stock.sign if stock != null else ""]
	if deal != null:
		shown.append_array([deal.number, deal.own_change, deal.other_change, deal.own_approved, deal.other_approved, settling(),
			approvals.own_undone, approvals.other_undone])
	for player: CoopLobbyPlayer in others():
		shown.append_array([player.id, may_deal(player)])
	var differs: bool = shown != _drawn
	_drawn = shown
	return differs
