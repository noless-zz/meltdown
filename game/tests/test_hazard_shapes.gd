extends RefCounted

## Hazards look like what they are (#2564; RUN-4, GFX-2, ARC-4, PRF-4): a fallen
## rock is a heap of rocks, a fallen slab or shut door a framed panel with ribs
## and warning stripes, a burning fire flame cards over a bed, all from the shape
## keys of `debris_look.json`; outlined means it blocks you, so the fire is not;
## and the most debris the generator places stays within its draw calls.

const SCRATCH_DIR: String = "user://test_hazard_shapes"
const DEBRIS_PLAN: String = "res://data/gen/debris.json"
const ROCK_AT: Vector3 = Vector3(3.0, -2.0, -30.0)
const DOOR_SIZE: Vector3 = Vector3(4.0, 3.0, 0.5)
const FIRE_RADIUS: float = 2.0


## One fallen rock, one shut door and one burning fire.
func _three(view: DebrisView) -> void:
	view.show_debris([ROCK_AT, Vector3(0, 0, -40), Vector3(0, 0, -50)] as Array[Vector3],
		[2.0, 1.0, FIRE_RADIUS] as Array[float], [true, true, false] as Array[bool],
		[false, false, false] as Array[bool], [0.0, 0.0, 0.0] as Array[float],
		[Vector3.ZERO, DOOR_SIZE, Vector3.ZERO] as Array[Vector3],
		["", "", MeltdownFire.KIND_FIRE] as Array[String], 0)


## Criterion 1: a cave-in is at least five rocks inside its sphere, so inside
## its box however the heap is turned.
func test_a_fallen_rock_is_a_heap_of_five_or_more_rocks_inside_its_box() -> String:
	var view: DebrisView = DebrisView.new()
	_three(view)
	var parts: Dictionary = view.entry_parts(0)
	var mesh: Mesh = view.entry(0).mesh
	var problem: String = ""
	if view.entry_state(0) != DebrisView.EntryState.SOLID:
		problem = "the rock has not fallen"
	elif not parts.has("rocks") or (parts["rocks"] as Array).size() < 5:
		problem = "the fallen rock is drawn as %s, not a heap of five or more rocks" % [parts]
	elif mesh.get_surface_count() != 1:
		problem = "the heap is %d surfaces; one draw each" % mesh.get_surface_count()
	else:
		var sizes: Dictionary = {}
		for rock: AABB in parts["rocks"]:
			sizes[snappedf(rock.get_longest_axis_size(), 0.01)] = true
		if sizes.size() < 3:
			problem = "the heap's rocks are all alike in size: %s" % [sizes.keys()]
		for point: Vector3 in mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]:
			if problem == "" and point.length() > 1.0 + 1e-4:
				problem = "a rock reaches %.3f of the radius, outside the entry" % point.length()
	view.free()
	return problem


## Criterion 1: the same entry gets the same heap and turn in every view and
## every frame; entries elsewhere get other heaps.
func test_the_same_entry_gets_the_same_rocks() -> String:
	var first: DebrisView = DebrisView.new()
	var second: DebrisView = DebrisView.new()
	_three(first)
	_three(second)
	_three(second)
	var problem: String = ""
	if first.entry(0).rotation != second.entry(0).rotation \
			or first.entry_parts(0)["rocks"] != second.entry_parts(0)["rocks"]:
		problem = "the same rock entry was drawn as two different heaps"
	var heaps: Dictionary = {}
	for step: int in 12:
		heaps[first.meshes().rubble_for(Vector3(7.3 * step, 1.1 * step, -4.0 * step))] = true
	if problem == "" and heaps.size() < 2:
		problem = "twelve places all got the same heap"
	first.free()
	second.free()
	return problem


## Criterion 1: a fallen slab or shut door is a panel, a four-bar frame, ribs
## and stripes on both faces, its panel across the slab's thinnest side.
func test_a_fallen_slab_is_a_framed_panel_with_ribs_and_stripes() -> String:
	var view: DebrisView = DebrisView.new()
	_three(view)
	var look: Dictionary = view.look()
	var parts: Dictionary = view.entry_parts(1)
	var problem: String = ""
	if parts.get("panel", 0) != 1 or parts.get("frame", 0) != 4 \
			or parts.get("ribs", 0) != int(look["slab_ribs"]) or int(parts.get("stripes", 0)) < int(look["slab_stripes"]):
		problem = "the door is drawn as %s" % [parts]
	elif view.entry(1).mesh != view.meshes().doors[2] or not view.entry_size(1).is_equal_approx(DOOR_SIZE):
		problem = "a door thinnest along z is not drawn with the z door at its size"
	elif view.meshes().door_for(Vector3(0.5, 3.0, 4.0)) != view.meshes().doors[0] \
			or view.meshes().door_for(Vector3(3.0, 1.0, 3.0)) != view.meshes().doors[1]:
		problem = "the door is not turned to the slab's thinnest side"
	view.free()
	return problem


## Every outside face of a door points out of the box, so none is culled away.
func test_the_door_faces_point_outward() -> String:
	var meshes: DebrisMeshes = DebrisMeshes.new()
	for door: ArrayMesh in meshes.doors:
		var arrays: Array = door.surface_get_arrays(0)
		var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
		var colours: PackedColorArray = arrays[Mesh.ARRAY_COLOR]
		var stripes: int = 0
		for start: int in range(0, points.size(), 3):
			var a: Vector3 = points[start]
			var b: Vector3 = points[start + 1]
			var c: Vector3 = points[start + 2]
			# Godot's front faces run clockwise, so this cross points to the front.
			if (c - a).cross(b - a).dot(normals[start]) <= 0.0:
				return "a door triangle faces away from its normal"
			var middle: Vector3 = (a + b + c) / 3.0
			for axis: int in 3:
				if absf(absf(middle[axis]) - 0.5) < 1e-4 and normals[start][axis] * middle[axis] <= 0.0:
					return "an outside face of the door points in"
			if colours[start] == HazardShapes.STRIPE:
				stripes += 1
		if stripes == 0:
			return "a door has no stripe triangles"
	return ""


## Criterion 1: a burning fire is at least three flame cards over a bed, for a
## fire sphere and a fire box alike.
func test_a_burning_fire_is_flame_cards() -> String:
	var view: DebrisView = DebrisView.new()
	_three(view)
	var parts: Dictionary = view.entry_parts(2)
	var problem: String = ""
	if view.entry_state(2) != DebrisView.EntryState.BURNING:
		problem = "the fire is not burning"
	elif int(parts.get("cards", 0)) < 3 or parts.get("bed", 0) != 1:
		problem = "the fire is drawn as %s, not three or more flame cards over a bed" % [parts]
	elif int(view.meshes().parts_of(view.meshes().flame_box).get("cards", 0)) < 3:
		problem = "a fire box is not flame cards"
	elif not is_equal_approx(view.entry_radius(2), FIRE_RADIUS):
		problem = "the flames fill %.2f m, not the fire's %.2f m" % [view.entry_radius(2), FIRE_RADIUS]
	view.free()
	return problem


## Criterion 1: every count comes from the look file, not the code.
func test_the_pieces_come_from_the_look_file() -> String:
	DirAccess.make_dir_recursive_absolute(SCRATCH_DIR)
	var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(DebrisLook.DEFAULT_FILE))
	data["rubble_rocks"] = 11
	data["slab_ribs"] = 1
	data["slab_stripes"] = 2
	data["fire_cards"] = 6
	var path: String = "%s/shapes.json" % SCRATCH_DIR
	var file: FileAccess = FileAccess.open(path, FileAccess.WRITE)
	file.store_string(JSON.stringify(data))
	file.close()
	var view: DebrisView = DebrisView.new()
	var problem: String = view.load_look(path)
	if problem == "":
		_three(view)
		var rocks: int = (view.entry_parts(0)["rocks"] as Array).size()
		var door: Dictionary = view.entry_parts(1)
		var cards: int = int(view.entry_parts(2)["cards"])
		if rocks != 11 or door["ribs"] != 1 or int(door["stripes"]) < 2 or cards != 6:
			problem = "the file's 11 rocks, 1 rib, 2 stripes and 6 cards drew %d, %s and %d" % [rocks, door, cards]
	view.free()
	return problem


## The new keys are checked like the others.
func test_bad_shape_keys_are_rejected_naming_the_key() -> String:
	var cases: Dictionary = {"rubble_rocks": 4, "fire_cards": 3.5, "fire_rise_hz": 3.0, "rubble_rock_max": 0.2,
		"rubble_press": 0.5}
	for key: String in cases:
		var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(DebrisLook.DEFAULT_FILE))
		data[key] = cases[key]
		var error: String = str(DebrisLook.parse(JSON.stringify(data)).get("error", ""))
		if not error.contains(key):
			return "%s = %s gave \"%s\"" % [key, cases[key], error]
	return ""


## Criterion 2: what blocks the ship is outlined, the fire it can fly through is not.
func test_solid_hazards_are_outlined_and_fire_is_not() -> String:
	var view: DebrisView = DebrisView.new()
	_three(view)
	var problem: String = ""
	for index: int in 3:
		var material: HazardSkin = view.entry(index).material_override as HazardSkin
		var outlined: bool = material != null and material.outline_energy > 0.0
		if outlined != (index != 2):
			problem = "entry %d (fire %s) outlined %s" % [index, view.entry_is_fire(index), outlined]
			break
	view.free()
	return problem


## Criterion 3: the most debris the generator places, every piece fallen or
## burning with its dust and flames, draws within the look's `max_draw_calls`,
## each entry one draw however many pieces it is made of (PRF-4).
func test_the_most_debris_stays_within_its_draw_calls() -> String:
	var plan: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(DEBRIS_PLAN))
	var rocks: int = int(plan["count"][1])
	var doors: int = int(plan["doors"]["count"][1])
	var boxes: int = doors + int(plan["caveins"]["count"][1])
	var fires: int = int(plan["fires"]["count"][1])
	var at: Array[Vector3] = []
	var radii: Array[float] = []
	var sizes: Array[Vector3] = []
	var kinds: Array[String] = []
	for index: int in rocks + boxes + fires:
		at.append(Vector3(0.0, 0.0, -10.0 * index))
		radii.append(3.0 if index < rocks or index >= rocks + boxes else 0.0)
		sizes.append(DOOR_SIZE if index >= rocks and index < rocks + boxes else Vector3.ZERO)
		# The cave-ins are drawn as rock slabs (#2714), each still one draw.
		var cavein: bool = index >= rocks + doors and index < rocks + boxes
		kinds.append(MeltdownFire.KIND_FIRE if index >= rocks + boxes else MeltdownFire.KIND_CAVEIN if cavein else "")
	var count: int = at.size()
	var held: Array[bool] = []
	held.resize(count)
	var solid: Array[bool] = []
	var falling: Array[float] = []
	for index: int in count:
		solid.append(false)
		falling.append(1.0)
	var view: DebrisView = DebrisView.new()
	# Warn first, then fall, so every rock and slab raises its dust.
	view.show_debris(at, radii, solid, held, falling, sizes, kinds, 0)
	for index: int in count:
		solid[index] = kinds[index] != MeltdownFire.KIND_FIRE
		falling[index] = 0.0
	view.show_debris(at, radii, solid, held, falling, sizes, kinds, 60)
	var draws: int = 0
	var problem: String = ""
	for node: Node in view.find_children("*", "GeometryInstance3D", true, false):
		if node is MeshInstance3D and (node as MeshInstance3D).mesh != null:
			var surfaces: int = (node as MeshInstance3D).mesh.get_surface_count()
			if surfaces != 1 and problem == "":
				problem = "%s is drawn in %d surfaces" % [node.name, surfaces]
			draws += surfaces
		elif node is GPUParticles3D:
			draws += (node as GPUParticles3D).draw_passes
	var budget: int = int(view.look()["max_draw_calls"])
	view.free()
	if problem == "" and draws > budget:
		problem = "%d entries draw in %d calls, over the look's %d" % [count, draws, budget]
	if problem == "" and draws < count:
		problem = "%d entries drew only %d calls; something was not drawn" % [count, draws]
	return problem
