extends RefCounted

## The walk under the home base's arrival fade reads ahead what taking a
## station into use asks of the hub text, a piece at a time (#2236, PRF-2,
## CRW-2): the Workbench's tree rows node by node, then its layout and pages,
## so that choosing it reads nothing. Read in one go at the Workbench's turn
## in the walk, on top of the drawing before it, they made the opening's 44 to
## 46 ms frame on the headset (22 ms headless on the desktop). A walk frame
## with time to spare ends only before a drawing not yet timed (#2440), so a
## station's first drawing starts a frame. How much a frame may take
## is the look's `open_walk_ms` (`xr/hub_screen.json`); with none, one piece
## or one drawing a frame. The hub text reads one piece a call; the walk keeps the time.

const Stations: GDScript = preload("res://tests/test_hub_stations.gd")
const Keep: GDScript = preload("res://tests/test_hub_station_keep.gd")
## A walk frame budget no walk in a test can spend, in microseconds.
const ENDLESS_USEC: int = 60_000_000


func test_the_workbench_is_read_ahead_a_node_at_a_time_as_it_would_be_read_whole() -> String:
	var hub: HubText = Keep._hub()
	var whole: Array[Dictionary] = HubStationPages.rows(hub.model, HubCraftTree.STATION)
	var nodes: int = HubCraftTree.order(hub.model).size()
	if nodes < 10:
		return "the rich profile's tree has only %d nodes" % nodes
	var calls: int = 0
	while hub.read_ahead(HubCraftTree.STATION):
		calls += 1
		if hub.keep.pieces_read != calls:
			return "call %d had read %d pieces" % [calls, hub.keep.pieces_read]
		if calls > nodes + 10:
			return "the read ahead did not end"
	# The order, each node, the whole set from them, the layout, the pages.
	if calls != nodes + 4:
		return "the Workbench was read ahead in %d pieces, not %d" % [calls, nodes + 4]
	if hub.keep.rows(hub.model, HubCraftTree.STATION, "", false) != whole:
		return "the rows read ahead differ from the rows read whole"
	if not hub.keep._ahead.is_empty():
		return "the nodes read ahead were kept after the whole set was"
	var reads: int = hub.keep.reads.size()
	hub.choose_station(HubCraftTree.STATION)
	hub.lines()
	hub.drawing()
	hub.move(1)
	if hub.keep.reads.size() != reads:
		return "taking the Workbench into use still read %s" % [hub.keep.reads.slice(reads)]
	return ""


func test_every_station_reads_ahead_and_a_kept_station_reads_nothing_more() -> String:
	var hub: HubText = Keep._hub()
	for id: String in HubStationPages.STATIONS:
		for piece: int in 100:
			if not hub.read_ahead(id):
				break
		var pieces: int = hub.keep.pieces_read
		if hub.read_ahead(id) or hub.keep.pieces_read != pieces:
			return "%s read %d more pieces once kept" % [id, hub.keep.pieces_read - pieces]
	hub.move(0)  # A model changed from outside: everything is read afresh, the nodes too.
	for piece: int in 3:  # The order and two nodes.
		hub.read_ahead(HubCraftTree.STATION)
	if hub.keep._ahead.size() != 2:
		return "three pieces read ahead %d nodes" % hub.keep._ahead.size()
	hub.move(0)
	return "" if hub.keep.kept_rows() == 0 and hub.keep._ahead.is_empty() else "move(0) kept what was read ahead"


func test_a_walk_frame_with_time_to_spare_ends_only_before_an_untimed_drawing() -> String:
	var hub: HubText = Keep._hub()
	var room: HubRoom = HubRoom.new()
	var stations: HubStations = HubStations.new(room)
	room.add_child(stations)
	stations.open(hub, true)
	var keep: HubStationKeep = stations.keep
	var result: String = ""
	var frames: int = 0
	while result == "" and not keep.walk(ENDLESS_USEC):
		frames += 1
		var next: String = keep._next_kind()
		if keep.costs.expected(next) >= 0 or HubStationKeep.LIGHT.has(next):
			result = "frame %d ended with time to spare before %s" % [frames, next]
		elif frames > 2 * stations.ids.size():
			result = "a walk with time to spare took more than %d frames" % (2 * stations.ids.size())
	if result == "" and keep.drawn < stations.ids.size():
		result = "a walk with time to spare drew %d rows" % keep.drawn
	Stations._free(stations)
	return result


func test_a_walk_frame_with_no_budget_takes_one_step() -> String:
	var hub: HubText = Keep._hub()
	var room: HubRoom = HubRoom.new()
	var stations: HubStations = HubStations.new(room)
	room.add_child(stations)
	stations.open(hub, true)
	var keep: HubStationKeep = stations.keep
	var result: String = ""
	var frames: int = 0
	var done: bool = false
	while result == "" and not done:
		var steps: int = keep.drawn + hub.keep.pieces_read
		done = keep.walk(0)
		frames += 1
		steps = keep.drawn + hub.keep.pieces_read - steps
		if steps > 1:
			result = "walk frame %d took %d steps" % [frames, steps]
		elif frames > 2000:
			result = "the walk did not end"
	if result == "" and hub.keep.pieces_read < HubCraftTree.order(hub.model).size():
		result = "the walk read ahead only %d pieces" % hub.keep.pieces_read
	Stations._free(stations)
	return result
