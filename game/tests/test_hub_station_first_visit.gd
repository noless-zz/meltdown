extends RefCounted

## Every word a station drawing or the room's own pictures write is at a font
## size the warm pieces drew letters at before the opening walk, so no first
## drawing in the walk is the font's first at a size; and once the walk has
## finished, the first visit to a station builds no more than a later one:
## nothing (#2441, part 4 of #2405; PRF-1, PRF-2, CRW-2). The font's size
## cache is the whole process's, so which sizes the walk met first cannot be
## told apart from what earlier tests drew; the label sizes are checked instead.
## The walk is the one the home base runs (`HubStations.open` spread, then
## `build_on` a frame at a time). What a visit builds is counted with the
## stations' own counters: the pieces each drawing keeps (`kept_count`), the
## nodes, meshes, materials and font pages under the room (`HubCensus`), and
## the font sizes the text server has letters drawn at.

const Stations: GDScript = preload("res://tests/test_hub_stations.gd")
const Keep: GDScript = preload("res://tests/test_hub_station_keep.gd")
const MAX_FRAMES: int = 2000


## Stations opened on a fresh rich hub and walked to the end, frame by frame.
static func _walked(hub: HubText) -> HubStations:
	var room: HubRoom = HubRoom.new()
	var stations: HubStations = HubStations.new(room)
	room.add_child(stations)
	stations.open(hub, true)
	for frame: int in MAX_FRAMES:
		if stations.build_on():
			break
	stations.update({})
	return stations


## The font sizes the stations' font has letters drawn at now.
static func _font_sizes() -> Array[int]:
	var server: TextServer = TextServerManager.get_primary_interface()
	var out: Array[int] = []
	for font: RID in ThemeDB.fallback_font.get_rids():
		for size: Vector2i in server.font_get_size_cache_list(font):
			if not out.has(size.x):
				out.append(size.x)
	return out


## Every piece the station drawings keep, summed.
static func _kept(stations: HubStations) -> int:
	var total: int = 0
	for id: String in stations.ids:
		var drawn: Node3D = stations._views.get(id, null)
		if drawn != null and drawn.has_method("kept_count"):
			total += int(drawn.call("kept_count"))
	return total


## Takes station `id` into use, steps through every row and its view-only
## rows and pages, and closes it: one visit, as `test_hub_station_keep` makes them.
static func _visit(stations: HubStations, hub: HubText, id: String) -> void:
	Stations._use(stations, id)
	Keep._down(stations, hub)
	if hub.flips_pages():
		for action: String in [DevMenuModel.RIGHT, DevMenuModel.LEFT]:
			for page: int in HubBenchPages.pages(hub.model).size() - 1:
				Stations._tap(stations, action)
	for step: int in Keep.MAX_ROWS:
		Stations._tap(stations, DevMenuModel.UP)
	if HubStationKeep.VIEW_ACTIONS.has(str(hub.selected().get("action", ""))):
		Stations._tap(stations, DevMenuModel.CONFIRM)
		Keep._down(stations, hub)
	for step: int in 3:
		if stations.in_use != "":
			Stations._tap(stations, DevMenuModel.LEFT)
	stations.advance(HubStations.SETTLE_SECONDS)


## What one visit to `id` built: {"census": HubCensus.made, "kept": new kept
## pieces, "sizes": new font sizes}.
static func _cost(stations: HubStations, hub: HubText, id: String) -> Dictionary:
	var room: Node = stations.get_parent()
	var census: Dictionary = HubCensus.take(room)
	var kept: int = _kept(stations)
	var sizes: int = _font_sizes().size()
	_visit(stations, hub, id)
	return {"census": HubCensus.made(census, HubCensus.take(room)), "kept": _kept(stations) - kept,
		"sizes": _font_sizes().size() - sizes}


func test_after_the_walk_a_first_visit_builds_nothing_and_costs_as_a_later_one() -> String:
	var hub: HubText = Keep._hub()
	var stations: HubStations = _walked(hub)
	var result: String = ""
	if stations.opening() or stations._views.size() < 2:
		result = "the walk did not finish with the stations drawn (%d drawings)" % stations._views.size()
	for id: String in stations.ids:
		if result != "":
			break
		var first: Dictionary = _cost(stations, hub, id)
		var later: Dictionary = _cost(stations, hub, id)
		if HubCensus.total(first["census"]) > 0 or int(first["kept"]) != 0 or int(first["sizes"]) != 0:
			result = "the first visit to %s after the walk built %s, %d kept pieces and %d font sizes" % [id,
				first["census"], first["kept"], first["sizes"]]
		elif HubCensus.total(later["census"]) > 0 or int(later["kept"]) != 0 or int(later["sizes"]) != 0:
			result = "a later visit to %s built %s, %d kept pieces and %d font sizes" % [id, later["census"],
				later["kept"], later["sizes"]]
	Stations._free(stations)
	return result


func test_every_word_the_stations_and_the_room_pictures_write_is_at_a_warmed_size() -> String:
	var hub: HubText = Keep._hub()
	var stations: HubStations = _walked(hub)
	Keep._round(stations, hub)
	var warmed: Array[int] = stations.keep.warm.warmed_sizes
	var holders: Array[Node] = []
	for id: String in stations.ids:
		# The Fitting Bay writes on the ship's mounts (#3089).
		holders.append(stations.front(id) if id != HubFitBay.STATION else HubShipMounts.of(stations.room()))
	if stations.billboard != null:
		holders.append(stations.billboard)
	var result: String = ""
	if stations.billboard == null or stations.door == null:
		result = "the shipped room has no Logbook billboard or door panel to check"
	for holder: Node in holders:
		for found: Node in holder.find_children("*", "Label3D", true, false):
			var label: Label3D = found as Label3D
			if result == "" and not warmed.has(label.font_size):
				result = "%s writes at font size %d, which the warm pieces do not draw (%s)" % [label.name,
					label.font_size, warmed]
	Stations._free(stations)
	return result


func test_room_sizes_are_every_font_size_in_the_room_looks() -> String:
	var found: Array[int] = HubWarm.room_sizes()
	for path: String in HubWarm.ROOM_LOOKS:
		var look: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(path))
		for key: String in look:
			if key.ends_with(HubWarm.FONT_SIZE_SUFFIX) and not found.has(int(look[key])):
				return "%s's %s (%d) is not among the room's sizes %s" % [path, key, int(look[key]), found]
	if not HubWarm.room_sizes(["res://xr/no_such_look.json"]).is_empty():
		return "a look file that cannot be read gave sizes"
	var merged: Array[int] = HubWarm.with_room_sizes([72, 32, 72])
	var unique: Dictionary = {}
	for size: int in merged:
		unique[size] = true
	if unique.size() != merged.size() or not merged.has(72) or not merged.has(32):
		return "the warmed sizes %s repeat a size or lose one asked for" % [merged]
	var sorted: Array[int] = merged.duplicate()
	sorted.sort()
	if sorted != merged:
		return "the warmed sizes %s are not smallest first" % [merged]
	return ""
