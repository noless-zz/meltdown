extends RefCounted

## No frame builds a full tavern hall in one go (#2584, PRF-1, PRF-2, CRW-2,
## DEV-7): opening the base with 1000 crew writes the figures and stand-ins
## over the opening's frames, at most the hall file's `instances_per_frame` in
## any one, and all of them are in place by the end of the stations' opening
## walk; walking to a station and back (resume and close) is spread the same
## way and ends as a fresh seating would; reopening the base with the same
## crew writes nothing; and no frame makes a node, mesh or material.

const Stations: GDScript = preload("res://tests/test_hub_stations.gd")
const Keep: GDScript = preload("res://tests/test_hub_station_keep.gd")
const ROLES: Array[String] = ["surveyor", "shield_tech", "cargo_rigger", "reactor_hand"]
const FULL: int = 1000
## Far more frames than any walk or crowd here takes.
const MAX_FRAMES: int = 2000


func _roles(count: int) -> Array[String]:
	var roles: Array[String] = []
	for i: int in count:
		roles.append(ROLES[(i * 5 + i / 7) % ROLES.size()])
	return roles


## Flies `crowd`'s frames until it is settled; the instances written in each.
## Fails the caller through an empty list when it never settles.
static func _frames(crowd: HubTavernCrowd) -> Array[int]:
	var written: Array[int] = []
	for frame: int in MAX_FRAMES:
		if crowd.settled():
			return written
		written.append(crowd.work())
	return []


## "" when every shown miner is drawn exactly once, in the slot the last split
## gave it, and each multimesh shows exactly its slots.
static func _in_place(crowd: HubTavernCrowd) -> String:
	if crowd.multimesh.visible_instance_count != crowd.near_count \
			or crowd.far.multimesh.visible_instance_count != crowd.far_count:
		return "%d and %d instances shown for %d full figures and %d stand-ins" % [
			crowd.multimesh.visible_instance_count, crowd.far.multimesh.visible_instance_count, crowd.near_count, crowd.far_count]
	var seen: Dictionary[int, bool] = {}
	for slot: int in crowd.near_count:
		if crowd.writes.near_drawn[slot] != crowd.near_places[slot]:
			return "full figure slot %d shows place %d, not %d" % [slot, crowd.writes.near_drawn[slot], crowd.near_places[slot]]
		seen[crowd.near_places[slot]] = true
	for slot: int in crowd.far_count:
		if crowd.writes.far_drawn[slot] != crowd.far_places[slot]:
			return "stand-in slot %d shows place %d, not %d" % [slot, crowd.writes.far_drawn[slot], crowd.far_places[slot]]
		seen[crowd.far_places[slot]] = true
	if seen.size() != crowd.shown():
		return "%d places drawn for %d miners" % [seen.size(), crowd.shown()]
	for place: int in crowd.shown():
		if crowd.writes.restyled[place] == 1:
			return "place %d still waits for its look" % place
	return ""


## The largest of `written`, and a message when it is over `budget`.
static func _over(written: Array[int], budget: int, what: String) -> String:
	for frame: int in written.size():
		if written[frame] > budget:
			return "%s: frame %d wrote %d instances, over the file's %d" % [what, frame + 1, written[frame], budget]
	return ""


func test_the_shipped_hall_bounds_a_frame_well_under_a_full_hall() -> String:
	var spec: HubTavernCrowdSpec = HubTavernCrowdSpec.load_shipped()
	if spec.error != "":
		return spec.error
	if spec.hall.instances_per_frame < 1 or spec.hall.instances_per_frame * 4 > spec.hall.max_miners:
		return "instances_per_frame %d for a hall of %d: a full hall would take under four frames" % [
			spec.hall.instances_per_frame, spec.hall.max_miners]
	var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(HubTavernCrowdSpec.DEFAULT_FILE))
	for bad: Variant in [0, 5000, "many"]:
		data["hall"]["instances_per_frame"] = bad
		var refused: HubTavernCrowdSpec = HubTavernCrowdSpec.parse(JSON.stringify(data))
		if not refused.error.contains("hall.instances_per_frame"):
			return "instances_per_frame %s gave \"%s\"" % [bad, refused.error]
	return ""


func test_opening_the_base_with_a_thousand_crew_spreads_the_crowd_over_the_walk() -> String:
	var hub: HubText = Keep._hub()
	var room: HubRoom = HubRoom.new()
	var stations: HubStations = HubStations.new(room)
	room.add_child(stations)
	var crowd: HubTavernCrowd = room.crowd
	var budget: int = crowd.spec.hall.instances_per_frame
	var before: Dictionary = HubCensus.take(crowd)  # The stations' walk builds their pictures; the crowd builds nothing.
	# As `HubWiring.open_for`: the crew is seated, then the stations open spread.
	var seated: int = room.seat_crew(_roles(FULL))
	stations.open(hub, true)
	var problem: String = "" if seated == FULL else "a crew of %d seated %d" % [FULL, seated]
	var written: Array[int] = [crowd.writes.written_total]  # The opening's own frame.
	var walk_frames: int = 0
	for frame: int in MAX_FRAMES:
		if not stations.opening():
			break
		walk_frames += 1
		stations.build_on()
		written.append(crowd.work())
	if problem == "":
		problem = _over(written, budget, "the opening")
	if problem == "" and walk_frames >= MAX_FRAMES:
		problem = "the opening walk never ended"
	if problem == "" and not crowd.settled():
		problem = "the walk ended after %d frames with the crowd still drawing (%d written)" % [
			walk_frames, crowd.writes.written_total]
	if problem == "":
		problem = _in_place(crowd)
	if problem == "" and crowd.writes.written_total != FULL:
		problem = "the opening wrote %d instances for %d miners" % [crowd.writes.written_total, FULL]
	if problem == "" and HubCensus.total(HubCensus.made(before, HubCensus.take(crowd))) > 0:
		problem = "opening the base made %s in the crowd" % HubCensus.made(before, HubCensus.take(crowd))
	room.free()
	return problem


func test_a_walk_to_the_resume_station_and_back_is_spread_and_ends_as_a_fresh_seating() -> String:
	var room: HubRoom = HubRoom.new()
	var crowd: HubTavernCrowd = room.crowd
	var budget: int = crowd.spec.hall.instances_per_frame
	room.seat_crew(_roles(FULL))
	var problem: String = "" if not _frames(crowd).is_empty() else "the seating never settled"
	var before: Dictionary = HubCensus.take(room)
	var points: Dictionary[String, Vector3] = room.station_points()
	var away: Vector3 = points.get("resume", points.values()[0])
	# The hop's steps out and back, a split at each `reload_step_m` (`_process`).
	var route: Array[Vector3] = []
	var steps: int = ceili(Vector2(away.x, away.z).length() / crowd.spec.hall.reload_step)
	for i: int in steps + 1:
		route.append(Vector3.ZERO.lerp(away, float(i) / float(steps)))
	for i: int in steps + 1:
		route.append(away.lerp(Vector3.ZERO, float(i) / float(steps)))
	var written: Array[int] = []
	for at: Vector3 in route:
		if problem != "":
			break
		crowd.split(at)
		written.append(crowd.work())
	var rest: Array[int] = _frames(crowd)
	written.append_array(rest)
	if problem == "":
		problem = _over(written, budget, "the walk and back")
	if problem == "":
		problem = _in_place(crowd)
	if problem == "":
		var fresh: HubRoom = HubRoom.new()
		fresh.seat_crew(_roles(FULL))
		fresh.crowd.settle()
		if fresh.crowd.near_places != crowd.near_places or fresh.crowd.far_places != crowd.far_places:
			problem = "back at the seat the crowd is split differently from a fresh seating"
		elif fresh.crowd.writes.near_drawn != crowd.writes.near_drawn or fresh.crowd.writes.far_drawn != crowd.writes.far_drawn:
			problem = "back at the seat the slots show other places than a fresh seating's"
		fresh.free()
	if problem == "" and HubCensus.total(HubCensus.made(before, HubCensus.take(room))) > 0:
		problem = "the walk made %s" % HubCensus.made(before, HubCensus.take(room))
	room.free()
	return problem


func test_reopening_the_base_with_the_same_crew_writes_nothing() -> String:
	var room: HubRoom = HubRoom.new()
	var crowd: HubTavernCrowd = room.crowd
	room.seat_crew(_roles(FULL))
	crowd.settle()
	var after_first: int = crowd.writes.written_total
	room.seat_crew(_roles(FULL))
	var written: Array[int] = _frames(crowd)
	var problem: String = ""
	if crowd.writes.written_total != after_first:
		problem = "seating the same crew again wrote %d instances" % (crowd.writes.written_total - after_first)
	elif _in_place(crowd) != "":
		problem = _in_place(crowd)
	# One more miner, a new role at one place: only what changed is written.
	if problem == "":
		var roles: Array[String] = _roles(FULL)
		roles[3] = "reactor_hand" if roles[3] != "reactor_hand" else "surveyor"
		room.seat_crew(roles)
		written = _frames(crowd)
		var total: int = 0
		for each: int in written:
			total += each
		if total != 1:
			problem = "one miner's new role wrote %d instances" % total
		elif _in_place(crowd) != "":
			problem = _in_place(crowd)
	room.free()
	return problem


func test_unwritten_slots_are_never_shown() -> String:
	var room: HubRoom = HubRoom.new()
	var crowd: HubTavernCrowd = room.crowd
	room.seat_crew(_roles(FULL))
	var problem: String = ""
	if crowd.multimesh.visible_instance_count != 0 or crowd.far.multimesh.visible_instance_count != 0:
		problem = "a seating shows %d and %d instances before any is written" % [
			crowd.multimesh.visible_instance_count, crowd.far.multimesh.visible_instance_count]
	for frame: int in MAX_FRAMES:
		if problem != "" or crowd.settled():
			break
		crowd.work()
		for slot: int in crowd.multimesh.visible_instance_count:
			if crowd.writes.near_drawn[slot] < 0:
				problem = "frame %d shows full figure slot %d, never written" % [frame + 1, slot]
				break
		for slot: int in crowd.far.multimesh.visible_instance_count:
			if crowd.writes.far_drawn[slot] < 0:
				problem = "frame %d shows stand-in slot %d, never written" % [frame + 1, slot]
				break
	if problem == "":
		room.seat_crew(_roles(10))  # A smaller crew hides the rest at once.
		if crowd.multimesh.visible_instance_count + crowd.far.multimesh.visible_instance_count > 10:
			problem = "a crew of 10 after 1000 still shows %d" % (crowd.multimesh.visible_instance_count
				+ crowd.far.multimesh.visible_instance_count)
	room.free()
	return problem
