class_name HubTransferApprovals
extends RefCounted

## Why a side of the transfer terminal's list is not approved (any more), and how long
## the list has stood as it is (#3337, COOP-8). The lobby takes both approvals back with
## every change; this remembers who made it, so that the screen can say so.

const BY_THIS_PILOT: String = "you_changed"
const BY_THE_OTHER: String = "they_changed"

## Who took back each side's approval, until that side approves again; "" while nobody did.
var own_undone: String = ""
var other_undone: String = ""
## Seconds since the other pilot changed their side.
var since_change: float = INF

var _number: int = -1
## The two sides' changes as last seen, and who had approved that list.
var _changes: Vector2i = Vector2i.ZERO
var _own: bool = false
var _other: bool = false


## Looks at `deal`, null for none; true when it is another list than before.
func follow(deal: CoopLobbyDeal, seconds: float) -> bool:
	since_change += seconds
	var number: int = deal.number if deal != null else -1
	var another: bool = number != _number
	if another:
		_number = number
		_changes = Vector2i.ZERO
		_own = false
		_other = false
		own_undone = ""
		other_undone = ""
		since_change = INF
	if deal == null:
		return another
	var changes: Vector2i = Vector2i(deal.own_change, deal.other_change)
	if changes != _changes:
		var theirs: bool = changes.y != _changes.y
		var by: String = BY_THE_OTHER if theirs else BY_THIS_PILOT
		since_change = 0.0 if theirs else since_change
		own_undone = by if _own else own_undone
		other_undone = by if _other else other_undone
		_changes = changes
		_own = false
		_other = false
	if deal.own_approved:
		own_pressed()
	if deal.other_approved:
		_other = true
		other_undone = ""
	return another


## This pilot approves the list as it is. A change may still cross that on the way to the host.
func own_pressed() -> void:
	_own = true
	own_undone = ""
