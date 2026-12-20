class_name DevMenuValueSkin
extends DevMenuValue

## The dev menu's Skin entry (#1726, SKN-4, SKN-3, decision record 0014): left
## and right step through the pack list `DevMenuSkin` gives, `default`
## first, and confirming returns `skin:<id>`. A refused pack is listed with
## `refused_text` after its id and the reason as the highlighted row's note,
## and confirming it returns "", so it cannot be chosen. A pack whose pictures
## are at fault becomes a refused one when it is first chosen (`refuse`,
## #2783). The pack in use is noted with `in_use_text`, the one chosen but still
## being read with `loading_text` (#2784). The list is given by
## `DevMenuSkin` each time the menu opens, so a pack pushed while the game runs
## shows on the next open. Only the menu's own choice is held here (MP-2, ARC-3).

var prefix: String
var refused_text: String
var in_use_text: String
var loading_text: String
## [{"id", "name", "source", "reason"}], `default` first, as the skin list
## gives them; `default` alone until the menu first opens.
var packs: Array[Dictionary] = [{"id": Skins.DEFAULT_ID, "name": Skins.DEFAULT_ID, "reason": ""}]
## Index into `packs` of the pack shown.
var index: int = 0
## The id of the pack in use.
var active: String = Skins.DEFAULT_ID
## The id of the pack being read, "" for none.
var loading: String = ""


func _init(p_prefix: String, p_refused_text: String, p_in_use_text: String, p_loading_text: String) -> void:
	prefix = p_prefix
	refused_text = p_refused_text
	in_use_text = p_in_use_text
	loading_text = p_loading_text


## Lists `p_packs` and shows `p_active`, the pack in use (the first when it is not listed).
func show(p_packs: Array[Dictionary], p_active: String) -> void:
	packs = p_packs
	active = p_active
	index = 0
	for at: int in packs.size():
		if packs[at]["id"] == p_active and packs[at]["reason"] == "":
			index = at


## Marks pack `id` refused for `reason`, a fault found only when it was chosen.
func refuse(id: String, reason: String) -> void:
	for pack: Dictionary in packs:
		if pack["id"] == id and pack["reason"] == "":
			pack["reason"] = reason


## The pack shown, or {} when none is listed.
func current() -> Dictionary:
	return packs[index] if index < packs.size() else {}


func mark_count() -> int:
	return maxi(packs.size(), 1)


func mark_index() -> int:
	return index


func plain_text() -> String:
	var pack: Dictionary = current()
	if pack.is_empty():
		return ""
	if pack["reason"] != "":
		return "%s %s" % [pack["id"], refused_text]
	return str(pack["name"])


func note_text() -> String:
	var pack: Dictionary = current()
	if pack.is_empty():
		return ""
	if pack["reason"] != "":
		return str(pack["reason"])
	if pack["id"] == loading:
		return loading_text
	return in_use_text if pack["id"] == active else ""


func step(direction: int) -> void:
	if not packs.is_empty():
		index = posmod(index + direction, packs.size())


## `skin:<id>` for a usable pack; "" for a refused one, which cannot be chosen.
func confirmed() -> String:
	var pack: Dictionary = current()
	if pack.is_empty() or pack["reason"] != "":
		return ""
	return prefix + str(pack["id"])
