extends RefCounted

## The opening walk keeps every frame's work within its budget (#2440, PRF-1,
## PRF-2, CRW-2), driven on a fake clock (`hub_walk_clock.gd`) whose drawings
## each cost more than half the budget: no frame's walk work passes the
## budget, every station is ready no later than the walk before #2440 had it
## ready, and the walk still draws what it drew. The budget is the look's.

const Stations: GDScript = preload("res://tests/test_hub_stations.gd")
const Keep: GDScript = preload("res://tests/test_hub_station_keep.gd")
const Clock: GDScript = preload("res://tests/hub_walk_clock.gd")
const MAX_FRAMES: int = 2000


## Stations opened spread on a fresh hub, their walk restarted on a fake clock.
static func _clocked() -> Object:
	var hub: HubText = Keep._hub()
	var room: HubRoom = HubRoom.new()
	var stations: HubStations = HubStations.new(room)
	room.add_child(stations)
	stations.open(hub, true)
	stations.keep.stop()
	var clock: Object = Clock.new(hub)
	clock.set("stations", stations)
	clock.set("keep", stations.keep)
	stations.hub = clock
	stations.keep.clock = Callable(clock, "ticks")
	stations.keep.begin(stations, [], Callable(clock, "draw"))
	return clock


static func _free(clock: Object) -> void:
	Stations._free(clock.get("stations") as HubStations)


## Walks `clock`'s walk to the end at `budget`: per frame, the work it took,
## and per station the frame it was done on, its drawings and its reads.
static func _walk(clock: Object, budget: int) -> Dictionary:
	var keep: HubStationKeep = clock.get("keep")
	var stations: HubStations = clock.get("stations")
	var spent: Array[int] = []
	var ready: Array[int] = []
	var drawings: Array[int] = []
	var reads: Array[int] = []
	var done: bool = false
	var drawn: int = 0
	var read: int = 0
	while not done and spent.size() < MAX_FRAMES:
		var before: int = clock.get("now")
		done = keep.walk(budget)
		spent.append(int(clock.get("now")) - before)
		var at: int = stations.ids.size() if done else keep._station
		while ready.size() < at:
			ready.append(spent.size())
	# Drawings and reads per station, from a whole walk of the same stations.
	var whole: Object = _clocked()
	var whole_keep: HubStationKeep = whole.get("keep")
	var whole_hub: HubText = whole.get("hub")
	var station: int = 0
	while not whole_keep.walk(0):
		while whole_keep._station > station:
			drawings.append(whole_keep.drawn - drawn)
			reads.append(int(whole.get("reads")) - read)
			drawn = whole_keep.drawn
			read = int(whole.get("reads"))
			station += 1
	drawings.append(whole_keep.drawn - drawn)
	reads.append(int(whole.get("reads")) - read)
	_free(whole)
	return {"spent": spent, "ready": ready, "drawings": drawings, "reads": reads, "done": done}


## The frame each station was ready on before #2440, at the soonest, with
## every drawing costing more than half of `budget`: a drawing ended its frame,
## reading ahead started a frame of its own and read at most one piece past
## the budget, and taking a station into use started the frame of its first
## drawing.
static func _before(walked: Dictionary, budget: int) -> Array[int]:
	var ready: Array[int] = []
	var frames: int = 0
	var per_frame: float = float(budget + Clock.READ_USEC) / float(Clock.READ_USEC)
	for station: int in (walked["drawings"] as Array).size():
		frames += ceili(float(walked["reads"][station]) / per_frame) + int(walked["drawings"][station])
		ready.append(frames)
	return ready


func test_no_frame_of_the_walk_passes_its_budget() -> String:
	var clock: Object = _clocked()
	var keep: HubStationKeep = clock.get("keep")
	var budget: int = keep.budget_usec
	var walked: Dictionary = _walk(clock, budget)
	_free(clock)
	if not walked["done"]:
		return "the walk did not end in %d frames" % MAX_FRAMES
	var spent: Array[int] = walked["spent"]
	for frame: int in spent.size():
		if spent[frame] > budget:
			return "frame %d of the walk took %d us, the budget is %d" % [frame + 1, spent[frame], budget]
	return ""


func test_every_station_is_ready_no_later_than_before() -> String:
	var clock: Object = _clocked()
	var budget: int = (clock.get("keep") as HubStationKeep).budget_usec
	var walked: Dictionary = _walk(clock, budget)
	var ids: Array[String] = (clock.get("stations") as HubStations).ids
	_free(clock)
	var before: Array[int] = _before(walked, budget)
	var ready: Array[int] = walked["ready"]
	if ready.size() != ids.size():
		return "%d of %d stations were walked" % [ready.size(), ids.size()]
	for station: int in ids.size():
		if ready[station] > before[station]:
			return "%s was ready on frame %d, before #2440 on frame %d" % [ids[station], ready[station], before[station]]
	return ""


func test_a_drawing_not_yet_timed_starts_a_frame_and_light_steps_ride_along() -> String:
	var clock: Object = _clocked()
	var keep: HubStationKeep = clock.get("keep")
	var ids: Array[String] = (clock.get("stations") as HubStations).ids
	var result: String = ""
	var rode_along: bool = false
	var frames: int = 0
	var done: bool = false
	while result == "" and not done and frames < MAX_FRAMES:
		var starts_on: String = keep._next_kind()
		var untimed: Array[String] = []
		for id: String in ids:
			for kind: String in [HubStationKeep.FIRST, HubStationKeep.ROW]:
				if keep.costs.expected(kind + "/" + id) < 0:
					untimed.append(kind + "/" + id)
		var drawn: int = keep.drawn
		var station: int = keep._station
		done = keep.walk(keep.budget_usec)
		frames += 1
		for kind: String in untimed:
			if keep.costs.expected(kind) >= 0 and kind != starts_on:
				result = "frame %d started on %s and then drew %s, not yet timed" % [frames, starts_on, kind]
		if not done and keep._station == station + 1 and keep._entered and keep.drawn > drawn:
			rode_along = true
	_free(clock)
	if result == "" and not rode_along:
		result = "no station was read ahead and taken into use behind the last row of the one before"
	return result


func test_a_kind_is_expected_to_cost_the_larger_of_its_last_two() -> String:
	var costs: HubWalkCosts = HubWalkCosts.new()
	if costs.expected("row/craft") != -1 or costs.fits("row/craft", 1 << 30):
		return "a kind never timed was expected to cost %d" % costs.expected("row/craft")
	costs.note("row/craft", 3000)
	costs.note("row/craft", 1000)
	if costs.expected("row/craft") != 3000:
		return "after 3000 and 1000 us a row is expected to cost %d" % costs.expected("row/craft")
	costs.note("row/craft", 1200)
	if costs.expected("row/craft") != 1200 or not costs.fits("row/craft", 1200) or costs.fits("row/craft", 1199):
		return "after 1000 and 1200 us a row is expected to cost %d" % costs.expected("row/craft")
	if costs.expected("read") != -1:
		return "timing a row timed a read"
	costs.clear()
	return "" if costs.expected("row/craft") == -1 else "clear kept a cost"
