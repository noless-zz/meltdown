extends RefCounted

## The opening walk of the stations' pictures is spread over the frames after
## the base opens (#1567, PRF-1, PRF-7, MP-2): the room's cover stays full and
## steady while the walk runs, and only then clears, lightening every frame
## (#1826, CMF-8); the stick and A do nothing until then; and a spread walk
## builds what the one-frame walk builds, after which ten rounds of the
## stations make nothing.

const Stations: GDScript = preload("res://tests/test_hub_stations.gd")
const Keep: GDScript = preload("res://tests/test_hub_station_keep.gd")
const FRAME: float = 1.0 / 72.0
## Far more frames than any walk or fade here takes.
const MAX_FRAMES: int = 2000
const ROUNDS: int = 10


## Stations in a room of their own, opened spread on `hub`, drawing one row a frame.
static func _open_spread(hub: HubText) -> HubStations:
	var room: HubRoom = HubRoom.new()
	var stations: HubStations = HubStations.new(room)
	room.add_child(stations)
	stations.keep.budget_usec = 0  # The slowest walk: one drawing a frame.
	stations.open(hub, true)
	return stations


## Flies frames until the walk is done; returns the frames flown.
static func _build(stations: HubStations) -> int:
	for frame: int in MAX_FRAMES:
		if stations.build_on():
			return frame + 1
	return MAX_FRAMES


func test_a_slow_walk_keeps_the_room_fully_covered_and_then_it_clears() -> String:
	var hub: HubText = Keep._hub()
	var stations: HubStations = _open_spread(hub)
	var launch: HubLaunch = HubLaunch.new()
	launch.arrive()
	var fade_frames: int = ceili(launch.fade.fade_in_seconds / FRAME)
	var shown: float = launch.alpha()
	var walk_frames: int = 0
	var result: String = ""
	for frame: int in MAX_FRAMES:
		var was_opening: bool = stations.opening()
		if was_opening:
			walk_frames += 1
			if not stations.update({DevMenuModel.CONFIRM: true}).is_empty():
				result = "A pressed during the walk acted"
				break
		stations.build_on()
		launch.advance(FRAME, stations.opening())
		var now: float = launch.alpha()
		if stations.opening() and now < 1.0:
			result = "frame %d: the room's cover is %.4f while the walk runs, not full" % [frame + 1, now]
			break
		if not stations.opening() and now >= shown:
			result = "frame %d: after the walk the cover went from %.4f to %.4f" % [frame + 1, shown, now]
			break
		shown = now
		if now <= 0.0:
			break
	if result == "" and walk_frames <= fade_frames:
		result = "the walk took %d frames, not slower than the %d-frame fade" % [walk_frames, fade_frames]
	if result == "" and shown > 0.0:
		result = "the arrival fade never cleared: %.4f after the walk" % shown
	if result == "" and (stations.in_use != "" or stations.highlighted_id() != stations.ids[0]):
		result = "after the walk the stations are in \"%s\", highlighting %s" % [stations.in_use, stations.highlighted_id()]
	Stations._free(stations)
	return result


func test_input_held_through_the_walk_counts_only_once_pressed_again() -> String:
	var hub: HubText = Keep._hub()
	var stations: HubStations = _open_spread(hub)
	var result: String = ""
	if not stations.opening():
		result = "a spread opening built everything at once"
	var held: Dictionary = {DevMenuModel.CONFIRM: true}
	if result == "" and not stations.update(held).is_empty():
		result = "A acted while the stations were being built"
	if result == "" and stations.point(Vector3.ZERO, Vector3.FORWARD) != "":
		result = "the aim picked a station while they were being built"
	_build(stations)
	stations.update(held)
	if result == "" and stations.in_use != "":
		result = "A held through the walk took a station into use"
	stations.update({})  # Let go.
	Stations._tap(stations, DevMenuModel.CONFIRM)
	if result == "" and stations.in_use != stations.ids[0]:
		result = "A pressed again after the walk did not use the first station"
	Stations._free(stations)
	return result


func test_a_spread_walk_builds_what_the_one_frame_walk_builds_and_rounds_make_nothing() -> String:
	var whole: HubStations = Stations._open(Keep._hub())
	var whole_census: Dictionary = HubCensus.take(whole.get_parent())
	var whole_drawn: int = whole.keep.drawn
	Stations._free(whole)
	var hub: HubText = Keep._hub()
	var stations: HubStations = _open_spread(hub)
	var frames: int = _build(stations)
	var room: Node = stations.get_parent()
	var census: Dictionary = HubCensus.take(room)
	var result: String = ""
	if frames < 2 or stations.keep.frames != frames:
		result = "the spread walk took %d frames (counted %d)" % [frames, stations.keep.frames]
	elif stations.keep.drawn != whole_drawn:
		result = "the spread walk drew %d rows, the one-frame walk %d" % [stations.keep.drawn, whole_drawn]
	for kind: String in HubCensus.KINDS:
		if result == "" and (census[kind] as Dictionary).size() != (whole_census[kind] as Dictionary).size():
			result = "the spread walk left %d %s, the one-frame walk %d" % [(census[kind] as Dictionary).size(), kind,
				(whole_census[kind] as Dictionary).size()]
	for turn: int in ROUNDS:
		if result != "":
			break
		Keep._round(stations, hub)
		var made: Dictionary[String, int] = HubCensus.made(census, HubCensus.take(room))
		if HubCensus.total(made) > 0:
			result = "round %d after a spread walk made %s" % [turn + 1, made]
	Stations._free(stations)
	return result


func test_closing_during_the_walk_ends_it_choosing_and_a_later_open_builds_again() -> String:
	var hub: HubText = Keep._hub()
	var stations: HubStations = _open_spread(hub)
	stations.build_on()
	stations.build_on()
	stations.close()
	var result: String = ""
	if stations.opening() or stations.in_use != "" or hub.station != "":
		result = "a close during the walk left it walking or in \"%s\"" % stations.in_use
	stations.open(hub, true)
	if result == "" and (_build(stations) >= MAX_FRAMES or stations.keep.drawn < stations.ids.size()):
		result = "the walk after a cut-short one drew %d rows" % stations.keep.drawn
	Stations._free(stations)
	return result


func test_the_budget_comes_from_the_look() -> String:
	var look: Dictionary = HubScreenLook.load_file()
	var stations: HubStations = Stations._open(Keep._hub())
	var budget: int = stations.keep.budget_usec
	Stations._free(stations)
	if float(look["open_walk_ms"]) != 4.0:
		return "the shipped walk budget is %s ms, the issue starts it at 4" % look["open_walk_ms"]
	if budget != roundi(float(look["open_walk_ms"]) * 1000.0):
		return "the keep walks %d us a frame, the look says %s ms" % [budget, look["open_walk_ms"]]
	return ""


## A bound on how long the opening walk keeps the base covered (#1826, PRF-7):
## in the simulator, with the shipped budget a frame, the walk of the shipped
## stations ends within the docking scene's flight at 72 Hz, so the scene
## normally ends with the walk rather than holding its last pose. The frames
## and the drawing time are printed for the devlog; the headset's own time is
## the owner's check.
func test_the_walk_with_the_shipped_budget_ends_within_the_docking_flight() -> String:
	var hub: HubText = Keep._hub()
	var room: HubRoom = HubRoom.new()
	var stations: HubStations = HubStations.new(room)
	room.add_child(stations)
	var started: int = Time.get_ticks_usec()
	stations.open(hub, true)
	var frames: int = _build(stations)
	var spent_ms: float = (Time.get_ticks_usec() - started) / 1000.0
	var drawn: int = stations.keep.drawn
	var budget_ms: float = stations.keep.budget_usec / 1000.0
	Stations._free(stations)
	var flight: float = float(DockScene.load_file()["flight_seconds"])
	print("  walk: %d drawings over %d frames, %.1f ms drawing, %.1f ms budget a frame (%.2f s at 72 Hz)" % [
		drawn, frames, spent_ms, budget_ms, frames * FRAME])
	if frames >= MAX_FRAMES:
		return "the walk never ended"
	if frames * FRAME > flight:
		return "the walk took %d frames, %.2f s at 72 Hz, longer than the %.1f s docking flight" % [
			frames, frames * FRAME, flight]
	return ""
