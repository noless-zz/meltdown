extends RefCounted

## The pages' rows are kept between asks (#2584, PRF-1, PRF-2, CRW-2, MP-2):
## back on the pages with no station in use, a frame asks for them five or
## six times, and with 1000 rescued miners every ask counted the whole crew
## twice (the Crew page's groups and the ship summary). That made each
## station's close 40 ms headless and up to 116 ms on the headset. Now they
## are read once until a press or `move(0)` forgets them, and a build drops
## them and reads them again on a later frame, so what is shown always matches
## a fresh read.

const Stations: GDScript = preload("res://tests/test_hub_stations.gd")
const Keep: GDScript = preload("res://tests/test_hub_station_keep.gd")
const BuildFrame: GDScript = preload("res://tests/test_hub_build_frame.gd")
const ROLES: Array[String] = ["surveyor", "shield_tech", "cargo_rigger", "reactor_hand"]
const FULL: int = 1000


static func _crewed(hub: HubText, count: int) -> HubText:
	for i: int in count:
		hub.model.profile.crew.append({Profile.CREW_ID: "crew-%d" % (i + 1), Profile.CREW_ROLE: ROLES[(i * 5 + i / 7) % ROLES.size()]})
	hub.move(0)
	return hub


static func _page_reads(hub: HubText) -> int:
	return hub.keep.reads.filter(func(read: String) -> bool: return read.begins_with("page:")).size()


## "" when every page's kept rows are what a fresh read gives.
static func _pages_fresh(hub: HubText, when: String) -> String:
	for id: String in hub.model.pages():
		if hub.keep.page_rows(hub.model, id) != HubStationPages.page_rows(hub.model, id):
			return "%s: page %s's kept rows differ from a fresh read" % [when, id]
	return ""


func test_a_frame_on_the_pages_reads_them_once_with_a_full_hall() -> String:
	var hub: HubText = _crewed(Keep._hub(), FULL)
	hub.leave_station()
	for page: int in hub.model.pages().size():
		hub.page = page
		hub.keep.forget()  # As a press would: the next ask reads the page.
		var lines: Array[String] = []
		for ask: int in 6:  # What one frame of the stations and the sounds asks.
			lines = hub.lines()
			hub.selected_line()
			hub.first_shown()
			hub.note()
			hub.selected()
		if _page_reads(hub) != 1:
			return "page %s was read %d times in a frame" % [hub.page_id(), _page_reads(hub)]
		var fresh: HubText = HubText.new(hub.model)
		fresh.page = page
		if fresh.lines() != lines:
			return "page %s shows %s, a fresh read %s" % [hub.page_id(), lines, fresh.lines()]
	return ""


func test_a_model_changed_from_outside_is_read_again_after_move_zero() -> String:
	var hub: HubText = _crewed(Keep._hub(), 10)
	hub.leave_station()
	hub.lines()
	_crewed(hub, 30)  # More crew, and `move(0)` as the hub does after a change from outside.
	return _pages_fresh(hub, "after move(0)")


func test_a_build_drops_the_pages_and_reads_them_on_a_later_frame() -> String:
	var opened: Array = BuildFrame._at_bench()
	var hub: HubText = opened[0]
	var stations: HubStations = opened[1]
	var id: String = opened[2]
	if id == "":
		Stations._free(stations)
		return "the rich profile has nothing to build at the Workbench"
	for page: String in hub.model.pages():
		hub.keep.page_rows(hub.model, page)  # Kept from before, as after a round of the stations.
	var reads: Array[String] = BuildFrame._build(stations, hub)
	var problem: String = ""
	if not hub.model.profile.crafted.has(id):
		problem = "A built nothing"
	elif reads.any(func(read: String) -> bool: return read.begins_with("page:")):
		problem = "the build's frame read the pages: %s" % [reads]
	var renewed: Array[String] = []
	for frame: int in BuildFrame.MOST_FRAMES:
		var read: String = hub.renew_next()
		if read.begins_with("page:"):
			renewed.append(read)
	if problem == "" and renewed.size() != hub.model.pages().size():
		problem = "later frames read %s again, not every page" % [renewed]
	if problem == "":
		problem = _pages_fresh(hub, "after the build")
	if problem == "":
		hub.leave_station()
		problem = _pages_fresh(hub, "back on the pages")
	Stations._free(stations)
	return problem
