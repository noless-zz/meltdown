class_name CoopCodePad
extends RefCounted

## The letter pad of the base's Co-op station (#2297, MP-4): the player points
## at keys to type a room code. Only the room code alphabet's letters are keys
## (`RoomCodes.ALPHABET`, which leaves out letters that read alike), plus
## delete. A letter past the code's length is refused, so a code of the wrong
## length can never be sent; `code` is "" until the code is whole.
##
## Presentation only: it holds what was typed and writes no simulation state
## (MP-2, ARC-3). The station's view lays `key_rows` out and calls `press` with
## the pointed key.

const DELETE: String = "delete"
const KEYS_PER_ROW: int = 6

## What was typed so far, upper-case letters of the alphabet only.
var typed: String = ""


## Every key: the alphabet's letters, then delete.
static func keys() -> Array[String]:
	var all: Array[String] = []
	for letter: String in RoomCodes.ALPHABET:
		all.append(letter)
	all.append(DELETE)
	return all


## The keys in rows of `KEYS_PER_ROW`, as the pad draws them.
static func key_rows() -> Array[Array]:
	var rows: Array[Array] = []
	var all: Array[String] = keys()
	for start: int in range(0, all.size(), KEYS_PER_ROW):
		rows.append(all.slice(start, start + KEYS_PER_ROW))
	return rows


## Presses `key`. Returns whether what was typed changed: a key that is not on
## the pad, a letter past the code's length or delete on nothing changes nothing.
func press(key: String) -> bool:
	if key == DELETE:
		if typed.is_empty():
			return false
		typed = typed.left(typed.length() - 1)
		return true
	if key.length() != 1 or not RoomCodes.ALPHABET.contains(key) or typed.length() >= RoomCodes.LENGTH:
		return false
	typed += key
	return true


func clear() -> void:
	typed = ""


## The whole code to join with, or "" while it is not `RoomCodes.LENGTH` letters.
func code() -> String:
	return RoomCodes.normalise(typed)
