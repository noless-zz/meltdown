extends RefCounted

## A generated cave-in is drawn as a wall of fallen rock, not as a blast door
## (#2714; RUN-4, GFX-2, GEN-2, ARC-2, PRF-4). The generator marks the box it
## placed as a cave-in, the snapshot hands the mark to the view as a kind, and
## the view fills the box with rocks in the rubble's look. Nothing the
## simulation does or hashes reads the mark, and no file carries it, so an
## unmarked box, as in every file, stays a door.

const SeedLevelCache := preload("res://tests/seed_level_cache.gd")
## A shipped seed whose level has both a blast door and a cave-in.
const BOTH_SEED: int = 29
## Seeds whose cave-ins are measured for holes, beside the slabs below.
const SWEPT_SEEDS: int = 40
## A slab thin along x, y and z in turn, as a doorway or tunnel can run any way.
const THIN_ALONG: Array[Vector3] = [Vector3(1.0, 8.0, 6.0), Vector3(10.0, 1.0, 10.0), Vector3(6.0, 4.0, 1.0)]


static func _all_down(debris: MeltdownDebris) -> MeltdownDebris:
	var copy: MeltdownDebris = debris.fresh_copy()
	copy.elapsed_ticks = copy.after_ticks.max()
	return copy


static func _show(view: DebrisView, snapshot: Dictionary) -> void:
	view.show_debris(snapshot[SessionSnapshots.DEBRIS_POSITIONS], snapshot[SessionSnapshots.DEBRIS_RADII],
		snapshot[SessionSnapshots.DEBRIS_SOLID], snapshot[SessionSnapshots.DEBRIS_HELD],
		snapshot[SessionSnapshots.DEBRIS_SECONDS], snapshot[SessionSnapshots.DEBRIS_SIZES],
		snapshot[SessionSnapshots.DEBRIS_KINDS], 0)


## A door and a cave-in of each size in `sizes`, all fallen, door first.
static func _pairs(sizes: Array[Vector3]) -> MeltdownDebris:
	var debris: MeltdownDebris = MeltdownDebris.new()
	for index: int in sizes.size() * 2:
		debris.positions_mm.append(Vector3i(0, 0, -20000 * (index + 1)))
		debris.radii_mm.append(0)
		debris.sizes_mm.append(Vector3i((sizes[index / 2] * 1000.0).round()))
		debris.after_ticks.append(1)
		debris.skipped.append(false)
		debris.caveins.append(index % 2 == 1)
	debris.elapsed_ticks = 1
	return debris


## "" when entry `index` of `view` is drawn as `want` ("door" or "rocks").
static func _drawn_as(view: DebrisView, index: int, want: String) -> String:
	var parts: Dictionary = view.entry_parts(index)
	var rocks: int = (parts.get("rocks", []) as Array).size()
	var door: bool = int(parts.get("panel", 0)) > 0
	if want == "door" and (not door or rocks > 0):
		return "entry %d should be a door; it is built of %s" % [index, parts]
	if want == "rocks" and (door or rocks < 2):
		return "entry %d should be rocks; it is built of %s" % [index, parts]
	if want == "rocks" and view.entry(index).material_override != view.material_for(DebrisView.EntryState.SOLID):
		return "entry %d is rock in another material than the rubble's" % index
	return ""


## Criterion 1: on a generated level with both, the door is a door and the
## cave-in rocks; and so for a slab thin along each axis.
func test_a_level_with_both_shows_a_door_and_a_wall_of_rock() -> String:
	var debris: MeltdownDebris = _all_down(SeedLevelCache.level(BOTH_SEED).debris)
	var view: DebrisView = DebrisView.new()
	_show(view, SessionSnapshots.debris(debris))
	var problem: String = ""
	var seen: Dictionary[String, int] = {}
	for index: int in debris.size():
		if not debris.is_box(index) or debris.is_fire(index) or debris.is_skipped(index):
			continue
		var want: String = "rocks" if debris.is_cavein(index) else "door"
		seen[want] = int(seen.get(want, 0)) + 1
		if problem == "":
			problem = _drawn_as(view, index, want)
		if problem == "" and view.entry_is_cavein(index) != debris.is_cavein(index):
			problem = "entry %d: the view's mark is not the generator's" % index
	if problem == "" and seen.size() != 2:
		problem = "seed %d no longer has both a door and a cave-in: %s" % [BOTH_SEED, seen]
	_show(view, SessionSnapshots.debris(_pairs(THIN_ALONG)))
	for index: int in view.entry_count():
		if problem == "":
			problem = _drawn_as(view, index, "rocks" if index % 2 == 1 else "door")
	view.free()
	return problem


## The warning tells them apart too: a door warns in the slab's yellow, a
## cave-in in the falling rock's orange.
func test_the_warning_before_the_fall_tells_them_apart() -> String:
	var debris: MeltdownDebris = _pairs([THIN_ALONG[2]] as Array[Vector3])
	debris.after_ticks.assign([60, 60])
	debris.elapsed_ticks = 1
	var view: DebrisView = DebrisView.new()
	_show(view, SessionSnapshots.debris(debris))
	var problem: String = ""
	if view.entry_state(0) != DebrisView.EntryState.WARNING or view.entry_state(1) != DebrisView.EntryState.WARNING:
		problem = "the two are not warning a second before they fall"
	elif view.entry(0).material_override != view.slab_material_for(DebrisView.EntryState.WARNING):
		problem = "the door does not warn as a door"
	elif view.entry(1).material_override != view.material_for(DebrisView.EntryState.WARNING):
		problem = "the cave-in does not warn as falling rock"
	view.free()
	return problem


## Criterion 2: inside the box, and no hole across the face wider than the
## ship's radius, for every cave-in of the first seeds and each axis.
func test_the_rocks_stay_in_the_box_and_leave_no_hole_the_ship_could_take() -> String:
	var hole_m: float = ShipState.new().radius
	var sizes: Array[Vector3] = THIN_ALONG.duplicate()
	for level_seed: int in SWEPT_SEEDS:
		var debris: MeltdownDebris = SeedLevelCache.level(level_seed).debris
		for index: int in 0 if debris == null else debris.size():
			if debris.is_cavein(index) and not sizes.has(debris.box_size(index)):
				sizes.append(debris.box_size(index))
	if sizes.size() == THIN_ALONG.size():
		return "seeds 0 to %d placed no cave-in to measure" % (SWEPT_SEEDS - 1)
	var meshes: DebrisMeshes = DebrisMeshes.new(DebrisLook.parse(FileAccess.get_file_as_string(DebrisLook.DEFAULT_FILE)))
	for size_m: Vector3 in sizes:
		var problem: String = AcceptanceHazardPose.slab_problem(meshes.cavein_for(size_m), size_m, hole_m)
		if problem != "":
			return "a cave-in of %s %s" % [size_m, problem]
	return ""


## The slab's faces point out of their rocks, so none is culled from outside.
func test_the_slabs_faces_point_out_of_their_rocks() -> String:
	var look: Dictionary = DebrisLook.parse(FileAccess.get_file_as_string(DebrisLook.DEFAULT_FILE))
	for size_m: Vector3 in THIN_ALONG:
		var built: Dictionary = HazardRocks.slab(look, size_m)
		var arrays: Array = (built["mesh"] as Mesh).surface_get_arrays(0)
		var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var rocks: int = (built["parts"]["rocks"] as Array).size()
		var each: int = points.size() / rocks
		for rock: int in rocks:
			var middle: Vector3 = Vector3.ZERO
			for index: int in each:
				middle += points[rock * each + index] * size_m / float(each)
			for start: int in range(rock * each, (rock + 1) * each, 3):
				# In metres, as drawn: the unit box is scaled to the slab.
				var a: Vector3 = points[start] * size_m
				var front: Vector3 = (points[start + 2] * size_m - a).cross(points[start + 1] * size_m - a)
				# A face squeezed flat against the box's side has no front to turn.
				if front.length() > 1e-6 and front.dot(a - middle) <= 0.0:
					return "a slab of %s has rock %d with a face turned inwards" % [size_m, rock]
	return ""


## Criterion 3: a box without the mark is a door, and the mark changes no
## hash: not the simulation's, and not the level's, as nothing writes it.
func test_an_unmarked_box_is_a_door_and_the_mark_changes_no_hash() -> String:
	var level: LevelDef = SeedLevelCache.level(BOTH_SEED)
	var marked: MeltdownDebris = level.debris.fresh_copy()
	var plain: MeltdownDebris = MeltdownDebris.parse_json(marked.to_json())
	if not marked.caveins.has(true) or plain.caveins.has(true):
		return "the generator's copy has marks %s and the file's %s" % [marked.caveins, plain.caveins]
	if marked.to_json().contains(MeltdownFire.KIND_CAVEIN):
		return "the debris text, which the replay and the level hash hold, carries the mark"
	var reactor: ReactorState = level.reactor.fresh_copy()
	reactor.destroyed = true
	for tick: int in marked.after_ticks.max() + 1:
		marked.advance(reactor)
		plain.advance(reactor)
		if marked.state_hash() != plain.state_hash():
			return "the mark changed the debris hash on tick %d" % tick
	var view: DebrisView = DebrisView.new()
	_show(view, SessionSnapshots.debris(plain))
	var problem: String = ""
	for index: int in plain.size():
		if problem == "" and plain.is_box(index) and plain.is_solid(index):
			problem = _drawn_as(view, index, "door")
	view.free()
	return problem


## The mark follows its entry when the generator drops an earlier one to keep
## the escape in time, and the snapshot names it only for a marked box.
func test_the_mark_stays_with_its_entry() -> String:
	var debris: MeltdownDebris = _pairs(THIN_ALONG)
	debris.fire_milli_dps.assign([0])
	DebrisEscape.remove_entry(debris, 0)
	if debris.caveins != ([true, false, true, false, true] as Array[bool]):
		return "after dropping the first door the marks are %s" % [debris.caveins]
	var kinds: Array[String] = SessionSnapshots.debris(debris)[SessionSnapshots.DEBRIS_KINDS]
	if kinds[0] != MeltdownFire.KIND_CAVEIN or kinds[1] != MeltdownFire.KIND_SOLID:
		return "the snapshot's kinds are %s" % [kinds]
	return ""
