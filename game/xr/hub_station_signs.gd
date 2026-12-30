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
## Signs `lift` names hang high over their station, turned to the seat
## (#2530), so the stations must already stand at their places.
func _init(room: Node3D, ids: Array[String], lift: HubStationSignLift = HubStationSignLift.load_file()) -> void:
	if room == null:
		return
	if lift.error != "":
		print("[meltdown xr] the station signs stay low: %s" % lift.error)
	var spec: HubRoomSpec = (room as HubRoom).spec if room is HubRoom else null
	for id: String in ids:
		var found: Label3D = room.get_node_or_null("Station_%s/%s" % [id, SIGN_NAME]) as Label3D
		if found != null:
			_signs[id] = found
			if spec != null:
				lift.lift(id, found, found.get_parent() as Node3D, -spec.eye_height)


## Every sign shown while no station is in use (`in_use` ""), every sign
## hidden while one is.
func show_for(in_use: String) -> void:
	for found: Label3D in _signs.values():
		found.visible = in_use == ""


## The sign over station `id` says `text` from now on (#2753: the hangar door's
## names the run that waits, so the pilot knows it on arriving).
func say(id: String, text: String) -> void:
	var found: Label3D = sign_of(id)
	if found != null and text != "" and found.text != text:
		found.text = text  # Label3D rebuilds its glyphs on every assignment.


## Takes the sign over station `id` away until the next `show_for`.
func hide_sign(id: String) -> void:
	if sign_of(id) != null:
		sign_of(id).visible = false


## The sign over station `id`, or null.
func sign_of(id: String) -> Label3D:
	return _signs.get(id, null)
