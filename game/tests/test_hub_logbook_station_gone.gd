extends RefCounted

## The Logbook's station is gone (#2529, part of playtest #2519; CRW-2, DEV-7).
## The owner: "the board on top which shows all the view is good enough and
## don't need the logbook station". The stick steps through crew, craft, fit,
## launch and coop and never stops at a Logbook; the wall billboard
## still shows every lifetime counter; and a profile saved before the change
## loads and shows the same log, both on the hub text and on the billboard.

const Stations: GDScript = preload("res://tests/test_hub_stations.gd")
const STATIONS: Array[String] = ["crew", "craft", "fit", "launch", "coop", "dock", "transfer"]
## A profile saved before #2529 (the m6 `hub_boards` and `log_billboard` steps' own).
const OLD_PROFILE: String = "res://acceptance/fittings/hub_boards_profile.json"
## What its Logbook showed before #2529, in `ProfileStats.KEYS` order: runs
## started, won and lost, levels escaped, deepest level, miners rescued and
## components banked, as figures, and the part words of the counters drawn as
## a part of another.
const OLD_FIGURES: Array[String] = ["6", "2", "4", "5", "3", "4", "14"]


static func _old_profile() -> Profile:
	return Profile.parse_json(FileAccess.get_file_as_string(OLD_PROFILE))


func test_the_stick_steps_through_the_stations_and_never_a_logbook() -> String:
	var stations: HubStations = Stations._open(Stations._hub(Profile.new()))
	var result: String = "" if stations.ids == STATIONS else "the stations are %s" % [stations.ids]
	for i: int in STATIONS.size() * 2:
		if result == "" and stations.highlighted_id() == "logbook":
			result = "the stick stopped at a Logbook after %d steps" % i
		Stations._tap(stations, DevMenuModel.RIGHT)
	if result == "" and (HubRoomSpec.STATION_IDS.has("logbook") or HubStationPages.STATIONS.has("logbook")):
		result = "the room or the hub text still names a Logbook station"
	Stations._free(stations)
	return result


func test_a_profile_saved_before_the_change_shows_the_same_log() -> String:
	var profile: Profile = _old_profile()
	if profile == null:
		return "%s did not load" % OLD_PROFILE
	var data: Dictionary = Stations._hub(profile).log_board()
	var items: Array = data["items"]
	var figures: Array[String] = []
	for item: Dictionary in items:
		figures.append(str(item["figure"]))
	if figures != OLD_FIGURES:
		return "the old profile's log shows %s, before the change %s" % [figures, OLD_FIGURES]
	if data["note"] != "":
		return "the old profile's log reads as empty: \"%s\"" % data["note"]
	var again: Profile = Profile.parse_json(profile.to_json())
	if again == null or again.stats.to_dict() != profile.stats.to_dict():
		return "saving the old profile again changed its counters"
	return ""


func test_the_billboard_draws_the_old_profiles_log_with_no_station_open() -> String:
	var hub: HubText = Stations._hub(_old_profile())
	var stations: HubStations = Stations._open(hub)
	var result: String = ""
	var gauges: Array[Node3D] = stations.billboard.gauges() if stations.billboard != null else []
	if gauges.size() != ProfileStats.KEYS.size():
		result = "the billboard draws %d gauges for %d counters" % [gauges.size(), ProfileStats.KEYS.size()]
	for i: int in gauges.size():
		var figure: Label3D = gauges[i].get_node_or_null(HubLogFigure.FIGURE) as Label3D
		if result == "" and (figure == null or figure.text != OLD_FIGURES[i]):
			result = "gauge %d reads %s, not %s" % [i, figure.text if figure != null else "nothing", OLD_FIGURES[i]]
	Stations._free(stations)
	return result
