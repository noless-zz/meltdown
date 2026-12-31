extends RefCounted

## The hub counts the whole crew once and hands the count to every ship summary
## (#2649, PRF-1, PRF-2, CRW-2, MP-2). With 1000 rescued miners the Fitting Bay's
## rows counted them three times, 20 ms headless, on a frame after each build.
## What is shown must equal a summary that counted for itself, and a crew that
## changed must be counted again.

const BuildFrame: GDScript = preload("res://tests/test_hub_build_frame.gd")
const Fixtures: GDScript = preload("res://tests/test_run_start_ship.gd")
const PageRows: GDScript = preload("res://tests/test_hub_page_rows_keep.gd")
const Keep: GDScript = preload("res://tests/test_hub_station_keep.gd")
const Stations: GDScript = preload("res://tests/test_hub_stations.gd")
const SIZES: Array[int] = [0, 4, 1000]


## Every summary row the model's ship has when the crew is counted on the spot.
static func _fresh(model: HubModel, fitting: Fitting) -> Array[Dictionary]:
	return ShipSummary.of(model.ship_data, fitting, model.tree, model.profile, model.roles, model.parts.parts)


## "" when the model's summary is a fresh one and its crew figures are the list's.
static func _matches_fresh(model: HubModel, when: String) -> String:
	if model.summary() != _fresh(model, model.fitting):
		return "%s: the summary %s, counted afresh %s" % [when, model.summary(), _fresh(model, model.fitting)]
	if model.crew_groups() != CrewGroups.of(model.profile, model.roles):
		return "%s: the crew's groups differ from a fresh count" % when
	var totals: Dictionary = CrewBenefits.totals(model.profile, model.roles)
	for row: Dictionary in model.summary():
		if not row["ship"] and float(row["current"]) != float(totals.get(row["stat"], 0)):
			return "%s: %s is %s, the crew gives %s" % [when, row["stat"], row["current"], totals.get(row["stat"], 0)]
	return ""


func test_a_build_and_its_renew_frames_count_a_full_crew_once() -> String:
	var opened: Array = BuildFrame._at_bench()
	var hub: HubText = opened[0]
	var stations: HubStations = opened[1]
	var id: String = opened[2]
	PageRows._crewed(hub, PageRows.FULL)
	var problem: String = "" if id != "" and hub.selected().get("id", "") == id else "nothing to build is selected"
	for page: String in hub.model.pages():
		hub.keep.page_rows(hub.model, page)  # Kept from before, so the build has them to renew.
	for station: String in [HubBoard.CREW_STATION, HubFitBay.STATION, "launch"]:
		hub.keep.rows(hub.model, station, "", false)
	hub.model.forget_crew()
	var before: int = hub.model.crew_counts
	BuildFrame._build(stations, hub)
	var renewed: Array[String] = []
	for frame: int in BuildFrame.MOST_FRAMES:
		renewed.append(hub.renew_next())
	if problem == "" and not hub.model.profile.crafted.has(id):
		problem = "A built nothing"
	for wanted: String in ["rows:fit||false", "rows:launch||false", "rows:crew||false", "page:crew"]:
		if problem == "" and not renewed.has(wanted):
			problem = "the frames after the build never renewed %s: %s" % [wanted, renewed]
	if problem == "" and hub.model.crew_counts - before != 1:
		problem = "the crew was counted %d times, not once" % (hub.model.crew_counts - before)
	Stations._free(stations)
	return problem


## The list is made unreadable as roles once counted: any reader that went round
## the count would show it.
func test_nothing_the_hub_shows_goes_round_the_count() -> String:
	var hub: HubText = PageRows._crewed(Keep._hub(), PageRows.FULL)
	var shown: Array = _all_rows(hub)
	for member: Dictionary in hub.model.profile.crew:
		member[Profile.CREW_ROLE] = "nobody"
	hub.keep.forget()
	if _all_rows(hub) != shown:
		return "rows read again after the count read the crew list themselves"
	hub.move(0)  # Changed from outside: now it must be read.
	return "move(0) kept the old count" if _all_rows(hub) == shown else ""


static func _all_rows(hub: HubText) -> Array:
	var out: Array = []
	for page: String in hub.model.pages():
		out.append(hub.keep.page_rows(hub.model, page))
	for station: String in [HubBoard.CREW_STATION, HubFitBay.STATION, "launch"]:
		out.append(hub.keep.rows(hub.model, station, "", false))
	return out


func test_a_press_that_fits_counts_nothing_again() -> String:
	var hub: HubText = PageRows._crewed(Keep._hub(), 10)
	hub.model.summary()
	var before: int = hub.model.crew_counts
	var fitted: String = hub.model.fitting.to_json()
	hub.choose_station(HubFitBay.STATION)
	hub.press()  # The first slot, then the first thing it can take.
	hub.press()
	if hub.model.fitting.to_json() == fitted:
		return "the presses fitted nothing"
	return "" if hub.model.crew_counts == before else "two presses counted the crew %d times" % (hub.model.crew_counts - before)


func test_a_rescue_a_new_profile_and_a_resumed_run_are_counted_again() -> String:
	var hub: HubText = PageRows._crewed(Keep._hub(), PageRows.FULL)
	var model: HubModel = hub.model
	model.summary()
	var before: int = model.crew_counts
	var refused: String = CrewRoster.add_rescued(model.profile, model.roles, 7, 1, 1)
	if refused != "":
		return "the rescue was refused: %s" % refused
	var problem: String = _matches_fresh(model, "after a rescue")
	if problem != "" or model.crew_counts != before + 1:
		return problem if problem != "" else "a rescue was counted %d times" % (model.crew_counts - before)
	var other: Profile = Profile.new()  # As many crew, but other ones.
	for i: int in model.profile.crew.size():
		other.crew.append({Profile.CREW_ID: "crew-%d" % (i + 1), Profile.CREW_ROLE: "surveyor"})
	model.profile = other
	problem = _matches_fresh(model, "after a new profile")
	if problem != "" or model.crew_counts != before + 2:
		return problem if problem != "" else "a new profile was not counted once"
	model.set_waiting(RunSave.new())
	problem = _matches_fresh(model, "with another run")
	if problem != "" or model.crew_counts != before + 3:
		return problem if problem != "" else "a resumed run was not counted once"
	return ""


## The crew is as long as before, but one role went and another came (#3333).
func test_a_crew_that_gave_one_and_got_one_is_counted_again() -> String:
	var model: HubModel = PageRows._crewed(Keep._hub(), 4).model
	model.summary()
	var before: int = model.crew_counts
	var gone: String = model.profile.crew[-1][Profile.CREW_ROLE]
	var other: String = "surveyor" if gone != "surveyor" else "shield_tech"
	var given: CrewHandover = CrewHandover.give(
		model.profile, [String(model.profile.crew[-1][Profile.CREW_ID])], CrewStories.shipped(model.roles))
	var refused: String = given.error if given.error != "" else CrewHandover.receive(
		model.profile, [{"role": other, "rank": 4, "story": "One. Two."}], model.roles)
	if refused != "" or model.profile.crew.size() != 4:
		return "%d crew: %s" % [model.profile.crew.size(), refused]
	var problem: String = _matches_fresh(model, "after one went and one came")
	if problem != "" or model.crew_counts != before + 1:
		return problem if problem != "" else "counted %d times" % (model.crew_counts - before)
	model.summary()
	return "" if model.crew_counts == before + 1 else "a crew that stayed the same was counted again"


func test_every_summary_and_comparison_equals_one_counted_afresh() -> String:
	var compared: int = 0
	for size: int in SIZES:
		var hub: HubText = PageRows._crewed(Keep._hub(), size)
		var model: HubModel = hub.model
		for upgrade: UpgradeDef in model.tree.upgrades:
			if not model.profile.crafted.has(upgrade.id):
				model.profile.crafted.append(upgrade.id)  # So every part is a candidate.
		var problem: String = _matches_fresh(model, "%d crew" % size)
		if problem != "":
			return problem
		var stock: Array[Dictionary] = _fresh(model, model.fitting)
		for slot: String in Fitting.PART_KEYS:
			for upgrade: UpgradeDef in model.tree.upgrades:
				if upgrade.kind != slot:
					continue
				var candidate: Fitting = FittingSlots.copy(model.fitting)
				FittingSlots.put(candidate, slot, upgrade.id)
				var now: Array[Dictionary] = model.preview({"action": HubText.ACTION_FIT, "slot": slot, "id": upgrade.id})
				var then: Array[Dictionary] = ShipSummary.changes(stock, _fresh(model, candidate))
				if now != then:
					return "%d crew, %s in %s: %s, counted afresh %s" % [size, upgrade.id, slot, now, then]
				compared += 0 if now.is_empty() else 1
	return "" if compared >= SIZES.size() else "only %d comparisons changed a number" % compared


func test_a_caller_cannot_change_the_kept_groups() -> String:
	var model: HubModel = PageRows._crewed(Keep._hub(), 4).model
	model.crew_groups()[0]["count"] = 99
	return _matches_fresh(model, "after a caller edited its copy")


func test_no_profile_or_roles_counts_nobody() -> String:
	var profile: Profile = Profile.new()
	profile.crew.append({Profile.CREW_ID: "crew-1", Profile.CREW_ROLE: "surveyor"})
	for count: CrewCount in [CrewCount.of(null, Fixtures._roles()), CrewCount.of(profile, null)]:
		if not count.totals.is_empty() or not count.groups.is_empty():
			return "counted %s %s" % [count.totals, count.groups]
	return ""
