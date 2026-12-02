class_name HubStationSigns
extends RefCounted

## The name signs that hang over the home base's stations (`HubRoomParts.station`,
## #1713, CRW-2, GFX-2): shown while the pilot chooses a station, hidden while
## one is in use. The station in use comes forward and grows over its
## neighbours (`HubStationScreen`), and its panel already carries its name, so
## a sign then only names a station twice or shows its letters beside the
## panel's words. The signs keep the depth test the room gives every label;
## hiding them is what keeps them off an open panel. Presentation only: it
## shows and hides the room's own labels and writes no simulation state (MP-2)
## or comfort setting (ARC-3).

## The name `HubRoomParts.station` gives a station's sign.
const SIGN_NAME: String = "Label"

var _signs: Dictionary[String, Label3D] = {}


## The sign of each of `ids` in `room`; a station without one is left out.
func _init(room: Node3D, ids: Array[String]) -> void:
	if room == null:
		return
	for id: String in ids:
		var found: Label3D = room.get_node_or_null("Station_%s/%s" % [id, SIGN_NAME]) as Label3D
		if found != null:
			_signs[id] = found


## Every sign shown while no station is in use (`in_use` ""), every sign
## hidden while one is.
func show_for(in_use: String) -> void:
	for found: Label3D in _signs.values():
		found.visible = in_use == ""


## The sign over station `id`, or null.
func sign_of(id: String) -> Label3D:
	return _signs.get(id, null)
