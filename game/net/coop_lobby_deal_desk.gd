class_name CoopLobbyDealDesk
extends RefCounted

## A pilot's end of the list they build with another at a transfer terminal
## (#3335, COOP-8, MP-1): the terminal calls `open_with`, `offer`, `approve` and
## `close`, shows `deal`, and is given each list that ended once (`take_ended`).
## The host's own pilot has one too, so the host's `CoopLobbyDealTable` treats
## everybody alike. No save changes here: `take_agreed` gives each agreed list to
## `CoopStationDeals`, which carries it out with the words of `post` (#3336).
##
## A list is agreed in three steps. Both approve; the host says so to both; each
## headset that still holds that very list then answers so and takes no more changes
## (`is_settling`); and with both answers the host tells both that it is agreed. A
## pilot who changed their side in the meantime does not answer, and that change
## takes the other's answer back with the approvals.
##
## The host may have given this pilot a list of another's while their own question was on
## its way. Each question names the last list they heard of, so the host can tell (#3373).
##
## Holds no lobby, as the lobby holds this; reads no clock (`take_due`, ARC-1).

## The list being built; null while there is none.
var deal: CoopLobbyDeal = null
## What the two headsets say to each other about their saves (#3336).
var post: CoopLobbyDealPost = CoopLobbyDealPost.new()
## Players this pilot can open no list with yet, as an earlier deal may be unsettled.
var unsettled: Dictionary[int, bool] = {}

var _ended: Array[CoopLobbyDeal] = []
var _agreed: Array[CoopLobbyDeal] = []
## Waiting to go to the host.
var _out: Array[PackedByteArray] = []
var _sent_change: int = 0
var _side_due_at: float = -INF
## Whether an approval waits for this side to be sent.
var _approving: bool = false
var _settling: bool = false
## Whether the list was closed before the host gave it its number (#3373).
var _closing: bool = false
## The number of the last list the host gave this pilot.
var _last_number: int = 0


## Asks for a list with player `other`; false while there is one, or one is `unsettled`. `deal` is there at
## once, and can be filled when the host has given it its number (`is_open`).
func open_with(other: int) -> bool:
	if deal != null or unsettled.has(other):
		return false
	_begin(other)
	_out.append(CoopLobbyDealMessages.encode_open(_last_number, other))
	return true


## Whether the list can be filled and approved.
func is_open() -> bool:
	return deal != null and deal.number != 0 and not _closing


## Whether both have approved and this headset has said it holds the list.
func is_settling() -> bool:
	return _settling


## Puts `side` in place of what this pilot gives, which takes back both approvals.
## Returns "" or why not.
func offer(side: CoopLobbyDealSide) -> String:
	if not is_open():
		return "no list is open"
	if _settling:
		return "both have approved this list"
	var problem: String = side.problem()
	if problem != "":
		return problem
	if side.same_as(deal.own):
		return ""
	deal.own = side.copy()
	deal.own_change += 1
	_unmark()
	return ""


## Approves the list as this headset holds it. Returns "" or why not. It shows as
## approved once the host has it.
func approve() -> String:
	if not is_open():
		return "no list is open"
	if deal.is_empty():
		return "there is nothing on the list"
	_approving = not deal.own_approved
	return ""


## Asks to close the list. It stays until the host answers, as the last step of an
## agreement may be on its way. One without a number yet takes nothing more, and the
## host is asked as soon as the number comes.
func close() -> void:
	if deal != null and deal.number == 0:
		_closing = true
	elif is_open():
		_out.append(CoopLobbyDealMessages.encode_close(deal.number, CoopLobbyDeal.CLOSED))


## The oldest list that has ended and was not taken yet, with how in `state`; else null.
func take_ended() -> CoopLobbyDeal:
	return _ended.pop_front() if not _ended.is_empty() else null


## The lists agreed since the last call, whose goods have still to move. The terminal
## is given them by `take_ended` too.
func take_agreed() -> Array[CoopLobbyDeal]:
	var agreed: Array[CoopLobbyDeal] = _agreed
	_agreed = []
	return agreed


## Ends the list here because of `reason`, as when the connection has gone.
func end(reason: int) -> void:
	_out.clear()
	if deal == null:
		return
	deal.state = reason
	_ended.append(deal)
	if reason == CoopLobbyDeal.AGREED:
		_agreed.append(deal)
	deal = null
	_closing = false
	_unmark_desk()


## What player `my_id` has to tell the host at `now` seconds.
func take_due(my_id: int, now: float) -> Array[PackedByteArray]:
	# First, as the other pilot must hear that a deal is settled before a new list.
	var due: Array[PackedByteArray] = post.take_due()
	due.append_array(_out)
	_out.clear()
	if not is_open():
		return due
	if _sent_change != deal.own_change and now >= _side_due_at:
		var side: PackedByteArray = CoopLobbyDealMessages.encode_side(deal.number, my_id, deal.own_change, deal.own)
		_sent_change = deal.own_change
		_side_due_at = now + CoopLobbyDealMessages.gap_s(side.size())
		due.append(side)
	if _approving and _sent_change == deal.own_change:
		_approving = false
		due.append(_mark(CoopLobbyDealMessages.OWN))
	return due


## Follows a DEAL `message` from the host. One about another list is late and dropped.
func hear(message: Dictionary) -> void:
	var what: int = message["what"]
	if what == CoopLobbyDealMessages.WORD:
		post.hear(message)
		return
	if what == CoopLobbyDealMessages.OPEN:
		_hear_open(message["number"], message["id"])
		return
	if deal == null or message["number"] != deal.number:
		return
	match what:
		CoopLobbyDealMessages.SIDE:
			if message["id"] == deal.other:
				deal.others = message["side"]
				deal.other_change = message["change"]
				_unmark()
		CoopLobbyDealMessages.MARK:
			_hear_mark(message)
		CoopLobbyDealMessages.CLOSE:
			end(message["reason"])


## The other pilot may have asked first, or a third one while this one asked.
func _hear_open(number: int, other: int) -> void:
	_last_number = number
	if deal != null and deal.number != 0:
		return
	var closing: bool = _closing and deal.other == other
	if _closing and not closing:
		end(CoopLobbyDeal.CLOSED)  # The third one's list is not the one that was closed.
	_begin(other)
	deal.number = number
	if closing:
		close()
		_closing = true


func _hear_mark(message: Dictionary) -> void:
	var marks: int = message["marks"]
	# Marks for a list that has changed here since are void; no marks always count.
	if marks != 0 and (message["own_change"] != deal.own_change or message["other_change"] != deal.other_change):
		return
	if marks & CoopLobbyDealMessages.AGREED:
		end(CoopLobbyDeal.AGREED)
		return
	deal.own_approved = marks & CoopLobbyDealMessages.OWN != 0
	deal.other_approved = marks & CoopLobbyDealMessages.OTHER != 0
	var both: bool = deal.own_approved and deal.other_approved
	if both and not _settling:
		_out.append(_mark(CoopLobbyDealMessages.HELD))
	_settling = both


func _mark(marks: int) -> PackedByteArray:
	return CoopLobbyDealMessages.encode_mark(deal.number, deal.own_change, deal.other_change, marks)


func _begin(other: int) -> void:
	deal = CoopLobbyDeal.new(other)
	_sent_change = 0
	_closing = false
	_unmark_desk()


func _unmark() -> void:
	deal.own_approved = false
	deal.other_approved = false
	_unmark_desk()


func _unmark_desk() -> void:
	_approving = false
	_settling = false
