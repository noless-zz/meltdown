class_name CoopCodePad
extends RefCounted

## The colour pad of the base's Co-op station (#2297, #2702, MP-4): the player
## points at colour keys to type a room code as colours (`RoomColours`), one
## key for each of the 16 colours plus delete. A colour already typed is
## refused, since colours never repeat in a code, and so is one past the code's
## length, so a code of the wrong length can never be sent; `code` is the
## letter code the room server knows, "" until the colours are whole.
##
## Presentation only: it holds what was typed and writes no simulation state
## (MP-2, ARC-3). The station's rows and tiles show the keys and call `press`
## with the pointed key.

const DELETE: String = "delete"
## A colour key is this and the colour's index.
const COLOUR: String = "c"

## The colours typed so far, as indices into `RoomColours.colours`.
var typed: Array[int] = []


## Every key: the colours in the file's order, then delete.
static func keys() -> Array[String]:
	var all: Array[String] = []
	for index: int in RoomColours.COUNT:
		all.append(COLOUR + str(index))
	all.append(DELETE)
	return all


## The keys that type letter code `code` as colours, for checks and tests;
## empty for a code that is not one.
static func keys_for(code: String) -> Array[String]:
	var out: Array[String] = []
	for index: int in RoomColours.of_code(code):
		out.append(COLOUR + str(index))
	return out


## The colour index of colour key `key`, or -1.
static func colour_of(key: String) -> int:
	if not key.begins_with(COLOUR) or not key.substr(COLOUR.length()).is_valid_int():
		return -1
	var index: int = int(key.substr(COLOUR.length()))
	return index if index >= 0 and index < RoomColours.COUNT else -1


## Whether `key` would change what was typed.
func takes(key: String) -> bool:
	if key == DELETE:
		return not typed.is_empty()
	var index: int = colour_of(key)
	return index >= 0 and not typed.has(index) and typed.size() < RoomColours.LENGTH


## Presses `key`. Returns whether what was typed changed: a key that is not on
## the pad, a colour already typed, one past the code's length or delete on
## nothing changes nothing.
func press(key: String) -> bool:
	if not takes(key):
		return false
	if key == DELETE:
		typed.pop_back()
	else:
		typed.append(colour_of(key))
	return true


func clear() -> void:
	typed.clear()


## The letter code to join with, or "" while the colours are not a whole code.
func code() -> String:
	return RoomColours.code_of(typed)
