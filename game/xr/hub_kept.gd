class_name HubKept
extends RefCounted

## The pieces a station drawing keeps between drawings (#1537, PRF-1, CRW-2):
## a tree node, a slot, a card, a row's icon. Making and freeing them on every
## stick step was a hitch in the headset, so a drawing asks here for the piece
## it made before under the same key, and only makes one when there is none.
## The key names everything the piece was built from, so a kept piece is the
## piece that would have been built. Pieces stay where they hang, hidden while
## a drawing does not use them.
##
## A drawing calls `begin`, then `take` (and `keep` for what it had to make)
## for each piece, then `end`, which hides the rest. Several pieces may share
## a key (two rows with the same icon); they are handed out in order.

## Pieces made so far, for the checks.
var made: int = 0

var _pieces: Dictionary[String, Array] = {}
var _taken: Dictionary[String, int] = {}
## Keys asked for since the last `forget_unseen`.
var _seen: Dictionary[String, bool] = {}


func begin() -> void:
	_taken.clear()


## The next kept piece under `key`, shown, or null when one must be made.
func take(key: String) -> Node3D:
	_seen[key] = true
	var held: Array = _pieces.get(key, [])
	var index: int = _taken.get(key, 0)
	if index >= held.size():
		return null
	_taken[key] = index + 1
	var piece: Node3D = held[index]
	piece.visible = true
	return piece


## Keeps `piece`, just made for `key` after `take` gave none; returns it.
func keep(key: String, piece: Node3D) -> Node3D:
	if not _pieces.has(key):
		_pieces[key] = []
	_pieces[key].append(piece)
	_taken[key] = _pieces[key].size()
	made += 1
	return piece


## Hides every piece the drawing since `begin` did not take.
func end() -> void:
	for key: String in _pieces:
		var held: Array = _pieces[key]
		for index: int in range(_taken.get(key, 0), held.size()):
			(held[index] as Node3D).visible = false


func count() -> int:
	var total: int = 0
	for held: Array in _pieces.values():
		total += held.size()
	return total


## Frees the pieces no drawing asked for since the last call (a logbook figure
## from three runs ago), so what is kept follows the profile and does not grow
## for ever. Returns how many it freed.
func forget_unseen() -> int:
	var freed: int = 0
	for key: String in _pieces.keys():
		if _seen.has(key):
			continue
		for piece: Node3D in _pieces[key]:
			if piece.get_parent() != null:
				piece.get_parent().remove_child(piece)
			piece.free()
			freed += 1
		_pieces.erase(key)
		_taken.erase(key)
	_seen.clear()
	return freed
