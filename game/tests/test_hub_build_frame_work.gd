extends RefCounted

## The Workbench's build frame, `craft/build` in the base steps' reports (#2585,
## PRF-1, PRF-2, CRW-2, CRF-3, MP-2): the frame A builds an upgrade on does no
## more than the costliest row step of the base's opening walk, kind by kind;
## it makes nothing, whatever is built; it reads the built node alone, and
## each later frame one node or set; and the profile is written on the frame
## after, paused or not, or as the hub closes.

const Stations: GDScript = preload("res://tests/test_hub_stations.gd")
const Keep: GDScript = preload("res://tests/test_hub_station_keep.gd")
const Visit: GDScript = preload("res://tests/test_hub_station_first_visit.gd")
const CraftKeep: GDScript = preload("res://tests/test_hub_craft_keep.gd")
const MAX_STEPS: int = 2000
const IDLE_FRAMES: int = 80
const FRAME_S: float = 1.0 / 60.0
const PROFILE_PATH: String = "user://t2585_profile.json"


## A hub text that counts how often the room's shared pictures were asked for.
class CountingHub:
	extends HubText

	var pictures: int = 0

	func log_board() -> Dictionary:
		pictures += 1
		return super.log_board()

	func door() -> Array[Dictionary]:
		pictures += 1
		return super.door()

	func ship_mounts() -> Dictionary:
		pictures += 1
		return super.ship_mounts()


static func _counting_hub() -> CountingHub:
	var hub: CountingHub = CountingHub.new(Stations._hub(Stations._rich_profile()).model)
	hub.model.parts = HubPartInfo.load_shipped()
	return hub


## What the Workbench has done so far, by kind of work.
static func _work(stations: HubStations, hub: CountingHub) -> Dictionary[String, int]:
	var view: HubTreeView = stations.tree_view(HubCraftTree.STATION)
	var pieces: int = view.kept_count() if view != null else 0
	return {"cards laid": view.picture.card.lays if view != null else 0, "pieces made": pieces,
		"drawings": hub.keep.drawings_made + hub.keep.reselects, "layouts": HubCraftTree.layouts_made,
		"texts set": HubCardWords.texts_set, "texts shaped": HubCardWords.texts_shaped, "room pictures": hub.pictures}


static func _since(before: Dictionary[String, int], stations: HubStations, hub: CountingHub) -> Dictionary[String, int]:
	var out: Dictionary[String, int] = _work(stations, hub)
	for kind: String in out:
		out[kind] -= before[kind]
	out["nodes placed"] = stations.tree_view(HubCraftTree.STATION).placed
	return out


## Selects node `id` by pointing at it, as the pilot does; false when it cannot be.
static func _pick(stations: HubStations, hub: HubText, id: String) -> bool:
	if id == "" or not HubStationSelect.point_at(stations, id) or hub.selected().get("id", "") != id:
		return false
	stations.update({})
	return true


func test_the_build_frame_does_no_more_than_the_costliest_row_step_of_the_opening() -> String:
	# Other tests' words would spare the walk its shaping: start as a fresh game does.
	HubCardWords._heights.clear()
	var hub: CountingHub = _counting_hub()
	var room: HubRoom = HubRoom.new()
	var stations: HubStations = HubStations.new(room)
	room.add_child(stations)
	stations.open(hub, true)
	var most: Dictionary[String, int] = {}
	var steps: int = 0
	for step: int in MAX_STEPS:
		if not stations.opening():
			break
		var is_row: bool = stations.keep._next_kind() == HubStationKeep.ROW + "/" + HubCraftTree.STATION
		var before: Dictionary[String, int] = _work(stations, hub)
		stations.keep.walk(0)  # One step.
		if not is_row or not hub.shows_tree():
			continue
		steps += 1
		var did: Dictionary[String, int] = _since(before, stations, hub)
		for kind: String in did:
			most[kind] = maxi(most.get(kind, 0), did[kind])
	stations.update({})
	Stations._use(stations, HubCraftTree.STATION)
	var id: String = CraftKeep._buildable(hub.model)
	var result: String = "" if steps > 10 else "the opening walked only %d Workbench rows" % steps
	if result == "" and not _pick(stations, hub, id):
		result = "nothing could be built at the Workbench"
	if result == "":
		var before: Dictionary[String, int] = _work(stations, hub)
		stations.update({DevMenuModel.CONFIRM: true})
		var did: Dictionary[String, int] = _since(before, stations, hub)
		if not hub.model.profile.crafted.has(id):
			result = "A built nothing"
		elif did["cards laid"] != 1 or did["nodes placed"] == 0:
			result = "the build's frame did not show the build: %s" % did
		for kind: String in did:
			if result == "" and did[kind] > most[kind]:
				result = "the build's frame did %d %s, the costliest row step %d; %s against %s" % [did[kind], kind,
					most[kind], did, most]
	Stations._free(stations)
	return result


func test_the_build_frame_reads_one_node_and_later_frames_one_node_or_set() -> String:
	var hub: CountingHub = _counting_hub()
	var stations: HubStations = Visit._walked(hub)
	Stations._use(stations, HubCraftTree.STATION)
	var id: String = CraftKeep._buildable(hub.model)
	var result: String = "" if _pick(stations, hub, id) else "nothing could be built at the Workbench"
	if result == "":
		stations.update({DevMenuModel.CONFIRM: true})
		var wanted: Array[String] = ["states", "node:" + id]
		if hub.keep.reads != wanted:
			result = "the build's frame read %s, not %s" % [hub.keep.reads, wanted]
	for frame: int in IDLE_FRAMES:
		if result != "":
			break
		var before: int = hub.keep.reads.size()
		stations.update({})
		if hub.keep.reads.size() > before + 1:
			result = "frame %d after the build read %s" % [frame + 1, hub.keep.reads.slice(before)]
	if result == "" and hub.keep.renewing():
		result = "%d frames after the build some sets were still unread" % IDLE_FRAMES
	if result == "":
		for other: String in HubCraftTree.order(hub.model):  # Read with the nodes, so a later step works none out.
			if hub.keep._captions.get(other, {}) != HubTreeCaption.of(hub.model, other):
				result = "%s's caption was not read again as a fresh one is" % other
	Stations._free(stations)
	return result


func test_a_second_build_at_once_loses_no_set_of_the_first() -> String:
	var hub: CountingHub = _counting_hub()
	var stations: HubStations = Visit._walked(hub)
	Stations._use(stations, HubCraftTree.STATION)
	var kept: Array = hub.keep._rows.keys()
	var result: String = ""
	for turn: int in 2:
		if not _pick(stations, hub, CraftKeep._buildable(hub.model)):
			result = "build %d: nothing could be built" % (turn + 1)
			break
		stations.update({DevMenuModel.CONFIRM: true})
	for frame: int in IDLE_FRAMES:
		stations.update({})
	for key: String in kept:
		if result == "" and not hub.keep._rows.has(key):
			result = "the rows %s were not read again after two builds" % key
	if result == "" and (hub.keep._pages == null or not hub.keep.stale_nodes.is_empty()):
		result = "the pages or nodes %s were left unread after two builds" % [hub.keep.stale_nodes.keys()]
	Stations._free(stations)
	return result


func test_no_build_makes_anything_after_the_opening() -> String:
	var hub: CountingHub = _counting_hub()
	var stations: HubStations = Visit._walked(hub)
	Stations._use(stations, HubCraftTree.STATION)
	var view: HubTreeView = stations.tree_view(HubCraftTree.STATION)
	var built: int = 0
	var result: String = ""
	while result == "" and built < MAX_STEPS and _pick(stations, hub, CraftKeep._buildable(hub.model)):
		var id: String = str(hub.selected()["id"])
		var census: Dictionary = HubCensus.take(stations.get_parent())
		var sizes: int = Visit._font_sizes().size()
		stations.update({DevMenuModel.CONFIRM: true})
		while view.moment.running():
			stations.update({})
			view.advance(FRAME_S)
		var made: Dictionary[String, int] = HubCensus.made(census, HubCensus.take(stations.get_parent()))
		if HubCensus.total(made) > 0 or Visit._font_sizes().size() != sizes:
			result = "building %s made %s and %d font sizes" % [id, made, Visit._font_sizes().size() - sizes]
		built += 1
	if result == "" and built < 3:
		result = "only %d upgrades could be built" % built
	Stations._free(stations)
	return result


func test_the_rooms_shared_pictures_show_the_same_after_a_build() -> String:
	var hub: CountingHub = _counting_hub()
	var stations: HubStations = Visit._walked(hub)
	Stations._use(stations, HubCraftTree.STATION)
	var id: String = CraftKeep._buildable(hub.model)
	var result: String = "" if _pick(stations, hub, id) else "nothing could be built at the Workbench"
	if result == "":
		var before: Array = [hub.log_board(), hub.door(), hub.ship_mounts()]
		stations.update({DevMenuModel.CONFIRM: true})
		if not hub.model.profile.crafted.has(id) or [hub.log_board(), hub.door(), hub.ship_mounts()] != before:
			result = "a build changes the billboard, the door or the ship's mounts, which its frame does not draw"
	Stations._free(stations)
	return result


## A hub wiring at the Workbench on a scratch profile, as `test_hub_station_leave`
## makes one, with a buildable node selected: [hub, the node's id, or ""].
static func _wired() -> Array:
	_clean()
	var hub: HubWiring = HubWiring.new()
	hub.panel = HubPanel.new()
	hub.text = _counting_hub()
	hub.stations = Stations._open(hub.text)
	hub.room = hub.stations.get_parent() as HubRoom
	hub.run = RunWiring.new(1, ProfileStore.new(PROFILE_PATH))
	hub.run.profile = hub.text.model.profile
	_clean()  # A new run writes its profile.
	Stations._use(hub.stations, HubCraftTree.STATION)
	var id: String = CraftKeep._buildable(hub.text.model)
	return [hub, id if _pick(hub.stations, hub.text, id) else ""]


static func _clean() -> void:
	for path: String in [PROFILE_PATH, SafeFileWrite.temp_path(PROFILE_PATH)]:
		if FileAccess.file_exists(path):
			DirAccess.remove_absolute(path)


## One frame as `main.gd` runs it, with A held or nothing.
static func _frame(hub: HubWiring, pressed: bool, paused: bool = false) -> void:
	var values: Dictionary = ControllerSampler.idle_values()
	values["buttons"] = {AimHand.confirm_button(hub.aiming.hand()): true} if pressed else {}
	hub.read(values)
	hub.update(paused, Transform3D.IDENTITY, FRAME_S)


static func _saved(id: String) -> bool:
	return ProfileStore.new(PROFILE_PATH).load_profile().crafted.has(id)


func test_a_build_is_saved_on_the_next_frame_or_as_the_hub_closes() -> String:
	for how: String in ["frame", "paused frame", "close"]:
		var opened: Array = _wired()
		var hub: HubWiring = opened[0]
		var id: String = opened[1]
		var result: String = "" if id != "" else "nothing could be built at the Workbench"
		if result == "":
			_frame(hub, false)
			_frame(hub, true)
			if not hub.run.profile.crafted.has(id):
				result = "A built nothing"
			elif FileAccess.file_exists(PROFILE_PATH):
				result = "the build's own frame wrote the profile"
		var stations: HubStations = hub.stations
		if result == "":
			if how == "close":
				hub.close()
			else:
				_frame(hub, false, how == "paused frame")
			if not _saved(id):
				result = "%s after the build did not save it" % how
			elif how != "close":  # Written once, not on every frame after.
				_clean()
				_frame(hub, false)
				if FileAccess.file_exists(PROFILE_PATH):
					result = "a frame after the %s wrote the profile again" % how
		Stations._free(stations)
		hub.panel.free()
		_clean()
		if result != "":
			return result
	return ""
