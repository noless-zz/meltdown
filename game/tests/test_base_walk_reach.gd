extends RefCounted

## The whole base can be walked (#2538, part 2 of #2519; CRW-2, CMF-8,
## DEV-7). The owner, in the headset: "Be sure that you can walk through and
## around the whole base and only be blocked by objects. On both sides of the
## ship I can only access the interface side". The main room's and the hall's
## floor are sampled every `STEP_M`; from the seat the walk reaches every
## sample the body fits on, refuses a sample only against a wall or under
## something drawn, and reaches both long sides of the ship on its cradle.

const STEP_M: float = 0.25
## How close to the hull a side counts as reached, metres.
const SIDE_REACH_M: float = 1.0
## Slices along the ship's length in which each side must be reached.
const SIDE_SLICES: int = 3
## The finer lattice that threads narrow ways, and how far round a sample it reaches, in its steps.
const FINE_M: float = 0.0625
const THREAD_CELLS: int = 24

static var _cache: Dictionary = {}


## {"walk", "spec", "points": Array[Vector2], "free": Array[bool], "reached": Array[bool]}, made once.
static func _survey() -> Dictionary:
	if not _cache.is_empty():
		return _cache
	var spec: HubRoomSpec = HubRoomSpec.load_shipped()
	var walk: BaseWalk = BaseWalk.new(spec, HubPlaces.load_for(spec), BaseWalkSettings.load_file())
	var index: Dictionary[Vector2i, int] = {}
	var points: Array[Vector2] = []
	var free: Array[bool] = []
	for area: Dictionary in spec.floor_areas:
		var rect: Rect2 = area["rect"]
		for cell_x: int in range(ceili(rect.position.x / STEP_M), floori(rect.end.x / STEP_M) + 1):
			for cell_z: int in range(ceili(rect.position.y / STEP_M), floori(rect.end.y / STEP_M) + 1):
				var cell: Vector2i = Vector2i(cell_x, cell_z)
				if not index.has(cell):
					index[cell] = points.size()
					points.append(Vector2(cell) * STEP_M)
					free.append(walk.floor_.can_stand(Vector2(cell) * STEP_M))
	var reached: Array[bool] = []
	reached.resize(points.size())
	reached.fill(false)
	var start: Vector2i = Vector2i.ZERO  # The seat, where the walk begins.
	var pending: Array[Vector2i] = []
	if index.has(start) and free[index[start]]:
		reached[index[start]] = true
		pending.append(start)
	while not pending.is_empty():
		var at: Vector2i = pending.pop_back()
		for step: Vector2i in [Vector2i.RIGHT, Vector2i.LEFT, Vector2i.UP, Vector2i.DOWN]:
			var next: Vector2i = at + step
			if not index.has(next) or reached[index[next]] or not free[index[next]]:
				continue
			# Half way too: no block is thinner than the body, so a step this short never skips one.
			if walk.floor_.can_stand((Vector2(at) + Vector2(step) * 0.5) * STEP_M):
				reached[index[next]] = true
				pending.append(next)
	_thread_narrow_ways(walk, index, points, free, reached)
	_cache ={"walk": walk, "spec": spec, "points": points, "free": free, "reached": reached}
	return _cache


## A way narrower than the samples' spacing (between the cradle's rail and a
## wing pod, along the far wall past the crates) is threaded on a finer
## lattice: round each free sample not yet reached, `THREAD_CELLS` fine steps
## of `FINE_M` each way, a flood from the reached samples there. Repeated
## until nothing more is reached.
static func _thread_narrow_ways(walk: BaseWalk, index: Dictionary[Vector2i, int], points: Array[Vector2],
		free: Array[bool], reached: Array[bool]) -> void:
	var per_step: int = roundi(STEP_M / FINE_M)
	var more: bool = true
	while more:
		more = false
		for cell: Vector2i in index:
			var i: int = index[cell]
			if reached[i] or not free[i]:
				continue
			var centre: Vector2i = cell * per_step
			var seen: Dictionary[Vector2i, bool] = {}
			var pending: Array[Vector2i] = []
			for fine: Vector2i in _box_cells(centre, THREAD_CELLS):
				var coarse: Vector2i = fine / per_step
				if fine == coarse * per_step and index.has(coarse) and reached[index[coarse]]:
					seen[fine] = true
					pending.append(fine)
			while not pending.is_empty() and not seen.has(centre):
				var at: Vector2i = pending.pop_back()
				for step: Vector2i in [Vector2i.RIGHT, Vector2i.LEFT, Vector2i.UP, Vector2i.DOWN]:
					var next: Vector2i = at + step
					if seen.has(next) or absi(next.x - centre.x) > THREAD_CELLS or absi(next.y - centre.y) > THREAD_CELLS:
						continue
					seen[next] = true
					if walk.floor_.can_stand(Vector2(next) * FINE_M):
						pending.append(next)
			if seen.has(centre):
				reached[i] = true
				more = true


static func _box_cells(centre: Vector2i, half: int) -> Array[Vector2i]:
	var cells: Array[Vector2i] = []
	for dx: int in range(-half, half + 1):
		for dz: int in range(-half, half + 1):
			cells.append(centre + Vector2i(dx, dz))
	return cells


func test_the_walk_starts_at_the_seat() -> String:
	var survey: Dictionary = _survey()
	return "" if (survey["walk"] as BaseWalk).floor_.can_stand(Vector2.ZERO) else "the seat is not standable"


func test_every_free_spot_of_the_main_room_and_the_hall_is_reached_from_the_seat() -> String:
	var survey: Dictionary = _survey()
	var points: Array[Vector2] = survey["points"]
	var cut_off: Array[String] = []
	for i: int in points.size():
		if survey["free"][i] and not survey["reached"][i]:
			cut_off.append(str(points[i]))
	if cut_off.size() > 0:
		return "%d free spots cannot be reached, first %s" % [cut_off.size(), ", ".join(cut_off.slice(0, 8))]
	return ""


func test_the_samples_cover_both_rooms() -> String:
	var survey: Dictionary = _survey()
	var spec: HubRoomSpec = survey["spec"]
	var reached: int = (survey["reached"] as Array).count(true)
	var main_rect: Rect2 = HubRoomSide.main_rect(spec)
	var in_main: int = 0
	var in_side: int = 0
	var points: Array[Vector2] = survey["points"]
	for i: int in points.size():
		if not survey["reached"][i]:
			continue
		in_main += 1 if main_rect.has_point(points[i]) else 0
		in_side += 1 if spec.side_rooms.any(func(room: Dictionary) -> bool: return (room["rect"] as Rect2).has_point(points[i])) else 0
	# Over half of each room's floor, at one sample per 1/16 m^2, is open to walk on.
	var main_least: int = roundi(main_rect.get_area() / (STEP_M * STEP_M) * 0.5)
	if in_main < main_least or in_side < 1000:
		return "reached %d samples: %d in the main room (want %d), %d in the hall" % [reached, in_main, main_least, in_side]
	return ""


func test_every_refused_spot_is_against_a_wall_or_under_something_drawn() -> String:
	var survey: Dictionary = _survey()
	var walk: BaseWalk = survey["walk"]
	var spec: HubRoomSpec = survey["spec"]
	var drawn: Dictionary[String, bool] = _drawn_ids(spec, walk)
	var bounds: Array[Rect2] = _room_bounds(spec)
	var points: Array[Vector2] = survey["points"]
	var invisible: Array[String] = []
	for i: int in points.size():
		if survey["free"][i]:
			continue
		var block: int = walk.floor_.blocks.refusing(points[i])
		if block >= 0:
			var id: String = walk.floor_.block_ids[block]
			if not drawn.has(id):
				invisible.append("%s by %s" % [points[i], id])
		elif not _against_wall(points[i], walk.settings.body_radius, bounds):
			invisible.append("%s by the floor's edge, away from any wall" % points[i])
	if invisible.size() > 0:
		return "%d spots are refused with nothing drawn there: %s" % [invisible.size(), "; ".join(invisible.slice(0, 8))]
	return ""


func test_both_long_sides_of_the_ship_are_reached_close_to_the_hull() -> String:
	var survey: Dictionary = _survey()
	var spec: HubRoomSpec = survey["spec"]
	var walk: BaseWalk = survey["walk"]
	var pose: Transform3D = HubRoomShip.pose(spec.ship)
	var to_ship: Transform3D = pose.affine_inverse()
	var hull: Array[int] = []
	for i: int in walk.floor_.block_ids.size():
		if walk.floor_.block_ids[i].begins_with("ship_hull_"):
			hull.append(i)
	var length: Vector2 = _hull_length(walk, hull, to_ship)
	var found: Dictionary[String, bool] = {}
	var points: Array[Vector2] = survey["points"]
	for i: int in points.size():
		if not survey["reached"][i] or _nearest(walk, hull, points[i]) > SIDE_REACH_M:
			continue
		var local: Vector3 = to_ship * Vector3(points[i].x, pose.origin.y, points[i].y)
		if local.z < length.x or local.z > length.y:
			continue
		var slice: int = clampi(floori((local.z - length.x) / (length.y - length.x) * SIDE_SLICES), 0, SIDE_SLICES - 1)
		found["%s_%d" % ["left" if local.x < 0.0 else "right", slice]] = true
	var missing: Array[String] = []
	for side: String in ["left", "right"]:
		for slice: int in SIDE_SLICES:
			if not found.has("%s_%d" % [side, slice]):
				missing.append("%s side, part %d of %d from the nose" % [side, slice + 1, SIDE_SLICES])
	return "" if missing.is_empty() else "not reached within %.1f m of the hull: %s" % [SIDE_REACH_M, ", ".join(missing)]


func test_preset_1_still_hops_and_never_walks() -> String:
	# CMF-1, CMF-3: wider floor must not open free movement to the hop-only preset (CMF-8).
	if BaseWalk.allowed(1):
		return "preset 1 walks"
	for preset: int in [2, 3, 4]:
		if not BaseWalk.allowed(preset):
			return "preset %d no longer walks, as CMF-8 asks" % preset
	return ""


## Every id a drawn thing blocks by: the room's pieces, the ship's hull, the stations' consoles.
static func _drawn_ids(spec: HubRoomSpec, walk: BaseWalk) -> Dictionary[String, bool]:
	var drawn: Dictionary[String, bool] = {}
	for piece: Dictionary in spec.props + spec.details:
		if piece["shape"] != "frame":
			drawn[str(piece["id"])] = true
	for i: int in (ShipLook.load_file().look["pieces"] as Array).size():
		drawn["ship_hull_%d" % i] = true
	for place: Dictionary in walk.places.places:
		drawn["console_%s" % place["station"]] = true
	return drawn


## The rooms' own outlines: the main room, each side room and each doorway's opening.
static func _room_bounds(spec: HubRoomSpec) -> Array[Rect2]:
	var bounds: Array[Rect2] = [HubRoomSide.main_rect(spec)]
	for room: Dictionary in spec.side_rooms:
		bounds.append(room["rect"])
		bounds.append(HubRoomSide.opening_rect(spec, room["opening"]))
	return bounds


## True when a body of `radius` at `at` pokes out of every room outline: it stands against a wall.
static func _against_wall(at: Vector2, radius: float, bounds: Array[Rect2]) -> bool:
	for ring: float in BaseWalkFloor.RIM_RINGS:
		for i: int in BaseWalkFloor.RIM_POINTS:
			var rim: Vector2 = at + Vector2.from_angle(TAU * i / BaseWalkFloor.RIM_POINTS) * radius * ring
			if not bounds.any(func(rect: Rect2) -> bool: return rect.grow(0.001).has_point(rim)):
				return true
	return not bounds.any(func(rect: Rect2) -> bool: return rect.has_point(at))


## The hull's extent along the ship (nose to tail) in its own frame: [min z, max z].
static func _hull_length(walk: BaseWalk, hull: Array[int], to_ship: Transform3D) -> Vector2:
	var length: Vector2 = Vector2(INF, -INF)
	for i: int in hull:
		var block: Dictionary = walk.floor_.blocks.blocks[i]
		for sign: Vector2 in [Vector2(1, 1), Vector2(1, -1), Vector2(-1, 1), Vector2(-1, -1)]:
			var corner: Vector2 = (block["centre"] as Vector2) + (block["x"] as Vector2) * block["half"].x * sign.x \
				+ (block["z"] as Vector2) * block["half"].y * sign.y
			var local: Vector3 = to_ship * Vector3(corner.x, 0.0, corner.y)
			length = Vector2(minf(length.x, local.z), maxf(length.y, local.z))
	return length


static func _nearest(walk: BaseWalk, hull: Array[int], at: Vector2) -> float:
	var best: float = INF
	for i: int in hull:
		best = minf(best, walk.floor_.blocks.distance(i, at))
	return best
