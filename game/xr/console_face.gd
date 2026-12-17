class_name ConsoleFace
extends RefCounted

## What one console read-out draws this frame, as pictures with numbers (#1686,
## playtest #1653, CMB-1, SLV-1, GFX-2): worked out from a
## `ConsoleReadoutValues` snapshot without any node, so a test reads it as the
## pilot would see it.
##
## - a weapon slot: a fire mark, then its weapon's icon; a secondary that uses
##   rounds has the rounds left beside it, and at 0 its icon dims, the number
##   turns the empty colour and the fire mark goes, as it cannot fire;
## - an empty slot or hold: the look's empty icon, dim, nothing else;
## - the held part: its icon;
## - carried: each kind's icon with its count, up to `carried_max` items; when
##   more kinds are carried the last item is "+<kinds left>";
## - miners: the miner icon with the count;
## - the countdown: its time, no icon;
## - the alarm (#2540): its step in words, or its chime's line, no icon.
##
## Each item is {"icon": icon key ("" for none), "count": text ("" for none),
## "dim": bool, "empty": bool}. `ConsoleFaceView` draws them. View only (ARC-3).

var items: Array[Dictionary] = []
## Whether the slot fires: a filled weapon slot with rounds or using none.
var mark: bool = false


## The face of `readout` for `values` in `look`.
static func of(readout: CockpitReadout, values: ConsoleReadoutValues, look: ConsoleReadoutLook) -> ConsoleFace:
	var face: ConsoleFace = ConsoleFace.new()
	match readout.shows:
		CockpitReadout.PRIMARY:
			face._slot(values.primary, values.primary_ids, [], readout.slot)
		CockpitReadout.SECONDARY:
			face._slot(values.secondary, values.secondary_ids, values.rounds, readout.slot)
		CockpitReadout.HELD:
			if values.held_id == "" and values.held == "":
				face._add(ConsoleReadoutLook.EMPTY_SLOT, "", true)
			else:
				var id: String = values.held_id if values.held_id != "" else values.held.to_snake_case()
				face._add(look.held_key(id), "")
		CockpitReadout.CARRIED:
			face._carried(values.carried_counts, int(look.numbers["carried_max"]))
		CockpitReadout.MINERS:
			face._add(ConsoleReadoutLook.MINER, str(values.miners), values.miners <= 0)
		CockpitReadout.COUNTDOWN:
			var time: String = ConsoleReadoutValues.countdown_text(values.countdown)
			if time != "":
				face._add("", time)
		CockpitReadout.ALARM:
			var words: String = values.text_for(readout)
			if words != "":
				face._add("", words)
	return face


## Everything that needs the face's nodes rebuilt when it changes: the icons,
## their dimming and the mark, but not the numbers, which only change text.
func key() -> String:
	var parts: PackedStringArray = ["mark" if mark else ""]
	for item: Dictionary in items:
		parts.append("%s:%s:%s:%s" % [item["icon"], item["dim"], item["empty"], item["count"] != ""])
	return "|".join(parts)


## The count texts, in item order, none left out.
func counts() -> Array[String]:
	var found: Array[String] = []
	for item: Dictionary in items:
		if item["count"] != "":
			found.append(item["count"])
	return found


## The icon keys, in item order.
func icon_keys() -> Array[String]:
	var found: Array[String] = []
	for item: Dictionary in items:
		if item["icon"] != "":
			found.append(item["icon"])
	return found


## Whether the face shows nothing worth the eye: an empty slot or hold.
func is_idle() -> bool:
	return items.size() == 1 and items[0]["icon"] == ConsoleReadoutLook.EMPTY_SLOT


func _slot(names: Array[String], ids: Array[String], rounds: Array[int], slot: int) -> void:
	var index: int = slot - 1
	var name: String = names[index] if index >= 0 and index < names.size() else ""
	if name == "":
		_add(ConsoleReadoutLook.EMPTY_SLOT, "", true)
		return
	var id: String = ids[index] if index < ids.size() and ids[index] != "" else name.to_snake_case()
	var left: int = rounds[index] if index < rounds.size() else -1
	if left < 0:
		mark = true
		_add("weapon/" + id, "")
		return
	mark = left > 0
	_add("weapon/" + id, str(left), left == 0, left == 0)


func _carried(counts: Dictionary[String, int], most: int) -> void:
	var kinds: Array[String] = StatusPanelTally.sorted_ids(counts)
	var shown: int = kinds.size() if kinds.size() <= most else most - 1
	for index: int in shown:
		_add("component/" + kinds[index], str(counts[kinds[index]]))
	if shown < kinds.size():
		_add("", "+%d" % (kinds.size() - shown))
	if kinds.is_empty():
		_add(ConsoleReadoutLook.EMPTY_SLOT, "", true)


func _add(icon: String, count: String, dim: bool = false, empty: bool = false) -> void:
	items.append({"icon": icon, "count": count, "dim": dim, "empty": empty})
