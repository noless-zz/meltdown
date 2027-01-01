class_name DealBook
extends RefCounted

## The deals in a profile that a cut may still have left half done (#3334,
## COOP-8, decision record 0031). `DealSteps` is what changes them.

const PENDING: String = "pending"
const NOTES: String = "notes"
const KEYS: Array[String] = [PENDING, NOTES]
const NOTE_KEYS: Array[String] = [PilotDeal.NUMBER, PilotDeal.OTHER]

## Deals this pilot went first in. What each gives has left the store and lies
## here, and nothing else in the game counts it.
var pending: Array[PilotDeal] = []
## Deals this pilot went second in and has done, `{"number": int, "with": int}`,
## until the first pilot is known to have done their half too.
var notes: Array[Dictionary] = []


func is_empty() -> bool:
	return pending.is_empty() and notes.is_empty()


## The deal set aside for pilot `other`, or null. There is one at most: the next
## one with the same pilot waits until it is settled.
func pending_with(other: int) -> PilotDeal:
	for deal: PilotDeal in pending:
		if deal.other == other:
			return deal
	return null


## The numbers of the deals done with pilot `other`: what this pilot answers when
## the other asks how their pending deal ended.
func noted_with(other: int) -> Array[int]:
	var numbers: Array[int] = []
	for note: Dictionary in notes:
		if note[PilotDeal.OTHER] == other:
			numbers.append(note[PilotDeal.NUMBER])
	return numbers


func add_note(deal: PilotDeal) -> void:
	notes.append({PilotDeal.NUMBER: deal.number, PilotDeal.OTHER: deal.other})


## Lists of its own with the same deals and notes in them.
func copy() -> DealBook:
	var book: DealBook = DealBook.new()
	book.pending = pending.duplicate()
	book.notes = notes.duplicate()
	return book


func to_dict() -> Dictionary:
	var deals: Array[Dictionary] = []
	for deal: PilotDeal in pending:
		deals.append(deal.to_dict())
	return {PENDING: deals, NOTES: notes.duplicate(true)}


## What is wrong with `value` as the deals of a save; "" when nothing is.
static func problem(value: Variant) -> String:
	if typeof(value) != TYPE_DICTIONARY:
		return "must be an object with \"%s\" and \"%s\"" % [PENDING, NOTES]
	var book: Dictionary = value
	for key: Variant in book:
		if not KEYS.has(str(key)):
			return "has unknown key \"%s\"" % str(key)
	for key: String in KEYS:
		if typeof(book.get(key)) != TYPE_ARRAY:
			return "key \"%s\" must be a list" % key
		var entries: Array = book[key]
		var seen: Dictionary[int, bool] = {}
		for i: int in entries.size():
			var wrong: String = PilotDeal.problem(entries[i]) if key == PENDING else _note_problem(entries[i])
			if wrong != "":
				return "%s entry %d %s" % [key, i + 1, wrong]
			var other: int = int(entries[i][PilotDeal.OTHER])
			if key == PENDING and seen.has(other):
				return "%s entry %d is a second deal with pilot %d" % [key, i + 1, other]
			seen[other] = true
	return ""


## The deals in `value`, which `problem` found nothing wrong with.
static func read(value: Dictionary) -> DealBook:
	var book: DealBook = DealBook.new()
	for deal: Dictionary in value[PENDING]:
		book.pending.append(PilotDeal.read(deal))
	for note: Dictionary in value[NOTES]:
		book.notes.append({PilotDeal.NUMBER: int(note[PilotDeal.NUMBER]), PilotDeal.OTHER: int(note[PilotDeal.OTHER])})
	return book


static func _note_problem(value: Variant) -> String:
	if typeof(value) != TYPE_DICTIONARY:
		return "must be an object"
	var note: Dictionary = value
	for key: Variant in note:
		if not NOTE_KEYS.has(str(key)):
			return "has unknown key \"%s\"" % str(key)
	for key: String in NOTE_KEYS:
		if StorySeed.read(note.get(key)) == StorySeed.NONE:
			return "key \"%s\" must be a whole number of %d to %d" % [key, StorySeed.MIN, StorySeed.MAX]
	return ""
