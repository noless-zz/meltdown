extends RefCounted

## Keeps `meta/hub_model.gd` under 260 lines (#2118), since every station and
## crew change goes through it, and checks that the fields and page listings
## moved to `HubModelPages` are still reached through `HubModel`. The saved
## maxed profile and fitting, written before the split, must still list the
## same crew, store, crafted upgrades and fitted slots. A file of its own so
## `test_hub_model.gd` keeps its tests as they were.

const HubModelTests: GDScript = preload("res://tests/test_hub_model.gd")
const MAX_LINES: int = 260
const FILE: String = "res://meta/hub_model.gd"
const PROFILE: String = "res://tests/fixtures/maxed_profile.json"
const FITTING: String = "res://tests/fixtures/maxed_fitting.json"


func test_hub_model_stays_under_260_lines() -> String:
	var text: String = FileAccess.get_file_as_string(FILE)
	if text == "":
		return "could not read %s" % FILE
	var lines: int = text.split("\n").size()
	if text.ends_with("\n"):
		lines -= 1
	if lines > MAX_LINES:
		return "%s is %d lines, over %d" % [FILE, lines, MAX_LINES]
	return ""


func test_hub_model_still_answers_for_its_pages() -> String:
	var model: HubModel = HubModelTests.new_model(HubModelTests.rich_profile())
	if not (model is HubModelPages):
		return "HubModel no longer extends HubModelPages"
	if model.config == null or model.profile == null or model.tree == null or model.fitting == null \
			or model.roles == null or model.components == null or model.ship_data.is_empty():
		return "HubModel.create no longer fills the moved fields"
	if model.pages() != ["crew", "stats", "store", "craft", "fit"]:
		return "pages are %s" % [model.pages()]
	if model.craftable().is_empty() or model.ordered_upgrades().size() != model.tree.upgrades.size():
		return "the craft lists are no longer reached through HubModel"
	if model.fit_slots().is_empty() or model.stats().is_empty():
		return "the fit and stats pages are no longer reached through HubModel"
	return ""


func test_a_profile_saved_before_the_split_lists_the_same() -> String:
	var profile: Profile = ProfileStore.new(PROFILE).load_profile()
	var fitting: Fitting = FittingStore.new(FITTING).load_fitting()
	if profile.crew.is_empty() or profile.crafted.is_empty():
		return "the maxed fixture no longer has crew and crafted upgrades"
	var model: HubModel = HubModelTests.new_model(profile, fitting)
	var crew: Array[Dictionary] = model.crew()
	if crew.size() != profile.crew.size():
		return "crew page lists %d, the profile has %d" % [crew.size(), profile.crew.size()]
	for index: int in crew.size():
		if crew[index]["id"] != profile.crew[index][Profile.CREW_ID]:
			return "crew row %d is %s, the profile has %s" % [index, crew[index]["id"], profile.crew[index][Profile.CREW_ID]]
	for row: Dictionary in model.store():
		if row["count"] != profile.banked[row["id"]]:
			return "store lists %s x%d, the profile banks %d" % [row["id"], row["count"], profile.banked[row["id"]]]
	if model.store().size() != profile.banked.size():
		return "store lists %d kinds, the profile banks %d" % [model.store().size(), profile.banked.size()]
	for id: String in model.crafted():
		if not profile.crafted.has(id):
			return "crafted page lists %s, which the profile has not crafted" % id
	for row: Dictionary in model.fit_slots():
		if row["kind"] in Fitting.PART_KEYS:
			if row["upgrade"] != fitting.parts[row["kind"]]:
				return "slot %s shows %s, the fitting has %s" % [row["slot"], row["upgrade"], fitting.parts[row["kind"]]]
			continue
		var ids: Array[String] = fitting.ids_of(row["kind"])
		var fitted: String = ids[row["index"]] if row["index"] < ids.size() else ""
		if row["upgrade"] != fitted:
			return "slot %s shows %s, the fitting has %s" % [row["slot"], row["upgrade"], fitted]
	return "" if model.launch_check() == "" else "the maxed fitting no longer launches: %s" % model.launch_check()
