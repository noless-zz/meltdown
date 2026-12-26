class_name DevMenuSpecTeam
extends RefCounted

## The dev menu's Team section in `res://xr/dev_menu.json` (#3111, MP-9, split from
## `DevMenuSpec` as the other sections are): one entry kind for each ship a co-op
## game can have, `mute_1` for the first, as an entry kind is in the file at most
## once. A row shows only while that ship's pilot is in the game with this one
## (`DevMenuModel.mutes`), so the section is there in co-op alone.
##
## `{number}` in a label, and in `unmute_pilot_text`, which the row reads while the
## pilot is muted, is the pilot's number as on the shaft panel: the ship's, from 1.

const NUMBER: String = "{number}"
const KIND_PREFIX: String = "mute_"
const KINDS: Array[String] = ["mute_1", "mute_2", "mute_3", "mute_4"]
const LABELS: Dictionary[String, String] = {
	"mute_1": "Mute Pilot {number}",
	"mute_2": "Mute Pilot {number}",
	"mute_3": "Mute Pilot {number}",
	"mute_4": "Mute Pilot {number}",
}
const TEXTS: Dictionary[String, String] = {
	"unmute_pilot_text": "Unmute Pilot {number}",
}


## The ship whose pilot entry kind `kind` mutes, or -1 for any other kind.
static func ship_of(kind: String) -> int:
	return KINDS.find(kind)
