extends RefCounted

## A build at the Workbench reads only the page shown in its frame (#1993,
## PRF-2, PRF-3, CRF-3, CRW-2, MP-2). Reading every node's rows and working
## the tree out again cost about 19 ms headless in the build's frame. Now the
## built node's branch and the layout's node states are read then; what else
## the build made stale is read on later frames, one set a frame, or when its
## station is next shown, and a station shown after a build shows exactly
## what a fresh read would.

const Stations: GDScript = preload("res://tests/test_hub_stations.gd")
const Keep: GDScript = preload("res://tests/test_hub_station_keep.gd")
const CraftKeep: GDScript = preload("res://tests/test_hub_craft_keep.gd")
## More idle frames than a build leaves sets to read again.
const MOST_FRAMES: int = 60


## The base open on the rich profile, at the Workbench, with an upgrade that can
## be built now selected: [hub, stations, id]; id "" when none can be.
static func _at_bench() -> Array:
	var hub: HubText = Keep._hub()
	var stations: HubStations = Stations._open(hub)
	Stations._use(stations, HubCraftTree.STATION)
	var id: String = CraftKeep._buildable(hub.model)
	if id == "" or not HubStationSelect.point_at(stations, id) or hub.selected().get("id", "") != id:
		id = ""
	stations.update({})
	return [hub, stations, id]


## The frame A builds: one update with A pressed. The reads of that frame.
static func _build(stations: HubStations, hub: HubText) -> Array[String]:
	stations.update({DevMenuModel.CONFIRM: true})
	return hub.keep.reads.duplicate()


## What the stations show now, and what they would show with everything read
## afresh; "" when the same, else what differs.
static func _shown_matches_fresh(stations: HubStations, hub: HubText, when: String) -> String:
	var shown: Array[String] = stations.texts()
	shown.append_array(_window(hub))
	var note: String = hub.note()
	var nodes: Variant = hub.drawing().get("nodes", null)
	if hub.shows_tree():  # A row the window can reach is never a stale one.
		var all: Array[Dictionary] = hub.keep.rows(hub.model, HubCraftTree.STATION, "", false)
		for id: String in HubTreeRenew.near(all, hub.row, hub.rows_shown() - 1):
			if hub.keep.stale_nodes.has(id):
				return "%s: node %s, within the window's reach, still has stale rows" % [when, id]
	var kept: HubTextKeep = hub.keep
	hub.keep = HubTextKeep.new()
	stations.redraw()
	var fresh: Array[String] = stations.texts()
	fresh.append_array(_window(hub))
	var fresh_note: String = hub.note()
	var fresh_nodes: Variant = hub.drawing().get("nodes", null)
	hub.keep = kept
	stations.redraw()
	if shown != fresh:
		return "%s: shown %s, a fresh read shows %s" % [when, shown, fresh]
	if note != fresh_note:
		return "%s: note %s, a fresh read gives %s" % [when, note, fresh_note]
	if nodes != fresh_nodes:
		return "%s: the tree's nodes differ from a fresh read" % when
	return ""


## The hub text's title and the rows its window shows, as lines.
static func _window(hub: HubText) -> Array[String]:
	var lines: Array[String] = hub.lines()
	var first: int = hub.first_shown()
	var out: Array[String] = [lines[0]]
	out.append_array(lines.slice(1 + first, 1 + first + hub.rows_shown()))
	return out


func test_the_build_frame_reads_only_the_built_branch_and_the_states() -> String:
	var opened: Array = _at_bench()
	var hub: HubText = opened[0]
	var stations: HubStations = opened[1]
	var id: String = opened[2]
	if id == "":
		Stations._free(stations)
		return "nothing could be built at the Workbench"
	var layouts: int = HubCraftTree.layouts_made
	var reads: Array[String] = _build(stations, hub)
	var branch: String = hub.model.tree.get_upgrade(id).branch
	var result: String = ""
	if not hub.model.profile.crafted.has(id):
		result = "A built nothing"
	elif HubCraftTree.layouts_made != layouts:
		result = "the build frame worked the tree out again"
	elif not reads.has("node:" + id):
		result = "the built node's rows were not read again: %s" % [reads]
	for read: String in reads:
		if result != "":
			break
		if read == "states":
			continue
		if not read.begins_with("node:"):
			result = "the build frame read %s; it read %s" % [read, reads]
		elif hub.model.tree.get_upgrade(read.trim_prefix("node:")).branch != branch:
			result = "the build frame read %s, outside the page shown (%s)" % [read, branch]
	if result == "":
		result = _shown_matches_fresh(stations, hub, "the build frame")
	Stations._free(stations)
	return result


func test_later_frames_read_one_set_each_until_all_is_fresh() -> String:
	var opened: Array = _at_bench()
	var hub: HubText = opened[0]
	var stations: HubStations = opened[1]
	if opened[2] == "":
		Stations._free(stations)
		return "nothing could be built at the Workbench"
	_build(stations, hub)
	var result: String = ""
	var frames: int = 0
	var sets: int = 0
	while hub.keep.renewing() and frames < MOST_FRAMES:
		var before: int = hub.keep.reads.size()
		stations.update({})
		frames += 1
		var read: Array[String] = hub.keep.reads.slice(before)
		var whole: int = read.filter(func(each: String) -> bool: return not each.begins_with("node:")).size()
		var branches: Array[String] = HubTreeRenew.branches(hub.model,
			read.filter(func(each: String) -> bool: return each.begins_with("node:")).map(
				func(each: String) -> String: return each.trim_prefix("node:")))
		if whole + branches.size() > 1:
			result = "frame %d read %s: more than one set" % [frames, read]
			break
		sets += whole + branches.size()
	if result == "" and hub.keep.renewing():
		result = "%d frames after the build sets were still left to read" % frames
	elif result == "" and sets < 2:
		result = "after the build only %d sets were read again" % sets
	elif result == "" and not hub.keep.stale_nodes.is_empty():
		result = "nodes %s were left stale" % [hub.keep.stale_nodes.keys()]
	if result == "":
		var all: Array[Dictionary] = hub.keep.rows(hub.model, HubCraftTree.STATION, "", false)
		if all != HubStationPages.rows(hub.model, HubCraftTree.STATION):
			result = "the Workbench's rows, renewed a branch at a time, differ from a fresh read"
	Stations._free(stations)
	return result


func test_each_station_shown_the_frame_after_a_build_is_fresh() -> String:
	for id: String in Stations.ORDER:
		var opened: Array = _at_bench()
		var hub: HubText = opened[0]
		var stations: HubStations = opened[1]
		var result: String = "nothing could be built at the Workbench" if opened[2] == "" else ""
		if result == "":
			_build(stations, hub)
			stations.update({})  # The next frame.
			Stations._use(stations, id)
			result = "%s was not taken into use" % id if stations.in_use != id and id != "logbook" else \
				_shown_matches_fresh(stations, hub, "%s after a build" % id)
		Stations._free(stations)
		if result != "":
			return result
	return ""


func test_a_page_flipped_to_after_a_build_is_fresh() -> String:
	var opened: Array = _at_bench()
	var hub: HubText = opened[0]
	var stations: HubStations = opened[1]
	var result: String = "nothing could be built at the Workbench" if opened[2] == "" else ""
	if result == "":
		_build(stations, hub)
		# The hub text flips as the stick would, with no idle frame between, so no
		# branch was read again in the background first: what is shown is renewed as shown.
		for flip: int in 6:
			if not hub.flip(1):
				result = "page %d could not be flipped to" % (flip + 1)
				break
			stations.redraw()
			result = _shown_matches_fresh(stations, hub, "page %d after a build" % (flip + 1))
			if result != "":
				break
	Stations._free(stations)
	return result


func test_a_build_changes_only_the_profile_as_before() -> String:
	var opened: Array = _at_bench()
	var hub: HubText = opened[0]
	var stations: HubStations = opened[1]
	var id: String = opened[2]
	if id == "":
		Stations._free(stations)
		return "nothing could be built at the Workbench"
	var expected: Profile = Profile.parse_json(hub.model.profile.to_json())
	if Crafting.craft(expected, hub.model.tree, id) != "":
		Stations._free(stations)
		return "%s cannot be built on a copy of the profile" % id
	var fitted: String = hub.model.fitting.to_json()
	_build(stations, hub)
	for frame: int in MOST_FRAMES:
		stations.update({})
	var result: String = ""
	if hub.model.profile.to_json() != expected.to_json():
		result = "the profile after the build and its frames is not the craft's alone"
	elif hub.model.fitting.to_json() != fitted:
		result = "the build changed the fitting"
	Stations._free(stations)
	return result
