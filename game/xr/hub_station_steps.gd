class_name HubStationSteps
extends RefCounted

## What one step of the stick or press of A does on the home base stations
## (`HubStations.update`), split from `HubStations` to keep that file short
## (#1771). While choosing, left and right step through the stations and A
## takes the highlighted one into use; the stand (#3004) is one more stop, with
## nothing to use. Inside a station, up and down move the
## row and A presses it; stick left goes back (a bay slot to the ship) or
## leaves the station.
##
## Where the hub text flips pages (`flips_pages`, the Workbench; #1771, the
## owner's "right thumb should scroll between pages and pointer to select so
## it stops moving when trying to select"), left and right flip its pages
## instead, stick left on the first page leaves, up and down do nothing, and
## only the aim selects, so a push between pointing and pressing A moves
## nothing under the ray.
##
## B or the other hand's trigger (`HubStickRepeat.LEAVE`, #2528) leaves the
## station in use at once, from any page; at the Fitting Bay with a pin chosen on
## the ship it first goes back to the pins, as stick left does (#3039). While
## choosing it does nothing. Writes no simulation state (MP-2) and reads no
## comfort setting (ARC-3).


## Acts on `stations` for the named action `acted`. A press of A inside a
## station returns {"pressed": <the hub text's selected()>, "reason": <its
## press() result>}; everything else returns {}.
static func act(stations: HubStations, acted: String) -> Dictionary:
	var hub: Object = stations.hub
	if stations.in_use == "":
		_choose(stations, acted)
		return {}
	if acted == HubStickRepeat.LEAVE:
		_back(stations)
		return {}
	if flips(hub):
		if acted == DevMenuModel.RIGHT:
			hub.call("flip", 1)
			return {}
		if acted == DevMenuModel.LEFT and hub.call("flip", -1):
			return {}
	elif HubPanel.ROW_STEPS.has(acted):
		hub.call("move", HubPanel.ROW_STEPS[acted])
		return {}
	if acted == DevMenuModel.LEFT:
		_back(stations)
	elif acted == DevMenuModel.CONFIRM:
		var picked: Dictionary = hub.call("selected")
		return {"pressed": picked, "reason": str(hub.call("press"))}
	return {}


## Whether hub text `hub` flips pages with the stick where it is now.
static func flips(hub: Object) -> bool:
	return hub != null and hub.has_method("flips_pages") and bool(hub.call("flips_pages"))


## One level back: from a chosen pin to the ship's pins, else out of the station.
static func _back(stations: HubStations) -> void:
	if not (stations.hub.has_method("back") and stations.hub.call("back")):
		_leave(stations)


## Back to choosing, on the station just left.
static func _leave(stations: HubStations) -> void:
	stations.in_use = ""
	stations.hub.call("leave_station")


static func _choose(stations: HubStations, acted: String) -> void:
	if HubPanel.PAGE_STEPS.has(acted):
		stations.step_stop(HubPanel.PAGE_STEPS[acted])
	elif acted == DevMenuModel.CONFIRM and not stations.at_stand:
		stations.in_use = stations.ids[stations.highlighted]
		stations.hub.call("choose_station", stations.in_use)
