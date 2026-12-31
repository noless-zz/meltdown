class_name CoopLobbyDeal
extends RefCounted

## The list two pilots of a co-op lobby build together, as one of them has it
## (#3335, COOP-8, decision record 0031), and how it ended.

## Still open.
const OPEN: int = 0
## Both approved it, and both headsets held the same list.
const AGREED: int = 1
## One of the two closed it.
const CLOSED: int = 2
## One of the two went to another base.
const WENT: int = 3
## One of the two left the lobby or lost the link.
const GONE: int = 4
## The host brings the team together or launches.
const LEAVING: int = 5
## It never opened: one of the two is in a list already, or asked again at once.
const BUSY: int = 6
## It never opened: the two are not in one base, either's own.
const APART: int = 7

var state: int = OPEN
## The list's number in this lobby; 0 while the host has not opened it.
var number: int = 0
## The other pilot's lobby id.
var other: int = 0
## What this pilot gives, and what the other does.
var own: CoopLobbyDealSide = CoopLobbyDealSide.new()
var others: CoopLobbyDealSide = CoopLobbyDealSide.new()
## How often each side has changed: together they name this list.
var own_change: int = 0
var other_change: int = 0
## Who has approved this very list, as the host said.
var own_approved: bool = false
var other_approved: bool = false


func _init(p_other: int = 0) -> void:
	other = p_other


func is_empty() -> bool:
	return own.is_empty() and others.is_empty()
