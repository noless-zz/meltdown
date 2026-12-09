extends RefCounted

## What the home base stations' pages do through the stations (#1299, CRW-2,
## CRF-3, CRF-4, RUN-8): crafting and fitting at the stations leave the same
## profile and fitting as through the flat panel, the launch station shows the
## fitting check's refusal and the resume station its run. Split from
## `test_hub_stations.gd` (#2031), whose helpers these use.

const Stations: GDScript = preload("res://tests/test_hub_stations.gd")


func test_crafting_and_fitting_at_the_stations_match_the_panel() -> String:
	var by_stations: HubText = Stations._hub(Stations._rich_profile())
	var stations: HubStations = Stations._open(by_stations)
	var by_panel: HubText = Stations._hub(Stations._rich_profile())
	var panel: HubPanel = HubPanel.new(HubPanelLook.load_file())
	panel.open(by_panel)
	panel.update({})
	var weapon: String = AcceptanceCraftAndFitCheck.first_weapon(by_stations.model)
	var result: String = "the rich profile builds no weapon" if weapon == "" else ""
	var steps: Array[Dictionary] = [
		{"station": "craft", "page": HubConfig.CRAFT, "want": {"action": HubText.ACTION_CRAFT, "id": weapon}},
		{"station": "fit", "page": HubConfig.FIT, "want": {"action": HubText.ACTION_FIT, "slot": "primary[0]", "id": weapon}},
	]
	for step: Dictionary in steps:
		if result != "":
			break
		Stations._use(stations, step["station"])
		var at_station: Dictionary = Stations._press(stations, by_stations, step["want"])
		while by_panel.page_id() != step["page"]:
			panel.update({DevMenuModel.RIGHT: true})
			panel.update({})
		by_panel.move(-1000)
		while by_panel.selected() != step["want"] and by_panel.selected_line() < by_panel.lines().size() - 1:
			by_panel.move(1)
		var at_panel: Dictionary = panel.update({DevMenuModel.CONFIRM: true})
		panel.update({})
		if at_station != at_panel:
			result = "%s: the station gave %s, the panel %s" % [step["station"], at_station, at_panel]
	if result == "" and by_stations.model.profile.to_json() != by_panel.model.profile.to_json():
		result = "profiles differ: %s / %s" % [by_stations.model.profile.to_json(), by_panel.model.profile.to_json()]
	if result == "" and by_stations.model.fitting.to_json() != by_panel.model.fitting.to_json():
		result = "fittings differ: %s / %s" % [by_stations.model.fitting.to_json(), by_panel.model.fitting.to_json()]
	if result == "" and by_stations.model.fitting.primary[0] != weapon:
		result = "the stations fitted %s" % [by_stations.model.fitting.primary]
	panel.free()
	Stations._free(stations)
	return result


func test_the_launch_station_shows_a_refusal_and_the_resume_station_its_run() -> String:
	var hub: HubText = Stations._hub(Profile.new())
	var stations: HubStations = Stations._open(hub)
	hub.model.fitting.primary[0] = "arc_lance"  # Not crafted: the fitting check refuses it.
	var reason: String = hub.model.launch_check()
	Stations._use(stations, "launch")
	var pressed: Dictionary = Stations._press(stations, hub, {"action": HubText.ACTION_LAUNCH})
	var result: String = ""
	if reason == "" or pressed.get("reason", "") != reason or stations.reason_text() != reason:
		result = "the launch station shows '%s', the check says '%s'" % [stations.reason_text(), reason]
	elif not stations.texts().has(reason):
		result = "the refusal is not on the launch screen: %s" % [stations.texts()]
	Stations._use(stations, "resume")
	var none: String = hub.model.config.words.row("resume_none")
	var shown: Array[String] = stations.texts()
	if result == "" and (shown.size() != 2 or shown[1] != none or not hub.selected().is_empty()):
		result = "with no run waiting the resume station shows %s" % [stations.texts()]
	Stations._free(stations)
	return result
