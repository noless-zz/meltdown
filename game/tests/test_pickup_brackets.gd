extends RefCounted

## The pickup brackets (#2448, SLV-1, CRF-1, SKN-2, PRF-4, MP-2): one bracket
## per part or heap its view drew in the eye's cone, none behind the eye or in
## a box the level does not draw, each in its kind's look colour, in a shape
## unlike the robots', all in one multimesh filled in place, nothing written back.


static func _items(items: Array) -> Array[SalvageItem]:
	var typed: Array[SalvageItem] = []
	typed.assign(items)
	return typed


static func _heaps(heaps: Array) -> Array[ComponentItem]:
	var typed: Array[ComponentItem] = []
	typed.assign(heaps)
	return typed


static func _salvage_view(items: Array[SalvageItem], boxes: VisibleBoxes = null) -> SalvageView:
	var view: SalvageView = SalvageView.new()
	view.boxes = boxes
	view.show_salvage(items, items, 1.0)
	return view


static func _heap_view(heaps: Array[ComponentItem]) -> ComponentView:
	var view: ComponentView = ComponentView.new()
	view.draw_heaps(heaps)
	return view


func test_the_shipped_look_has_the_pickups_section_and_matches_the_fallback() -> String:
	var look: Dictionary = RobotBracketsLook.parse(FileAccess.get_file_as_string(RobotBracketsLook.DEFAULT_FILE))
	if look.has("error"):
		return "shipped look rejected: %s" % look["error"]
	if look[PickupBracketsLook.KEY] != PickupBracketsLook.FALLBACK:
		return "pickups %s in the file, %s in the fallback" % [look[PickupBracketsLook.KEY], PickupBracketsLook.FALLBACK]
	return ""


func test_a_bad_pickups_section_is_rejected_by_name() -> String:
	var text: String = FileAccess.get_file_as_string(RobotBracketsLook.DEFAULT_FILE)
	var cases: Dictionary[String, String] = {
		"\"alpha\": 0.85": "\"alpha\": 2",
		"\"fade_end_m\": 60.0": "\"fade_end_m\": 10.0",
		"\"margin\": 1.6": "\"margin\": false",
		"\"capacity\": 32": "\"capacity\": 32, \"blink\": 1",
	}
	for good: String in cases:
		var look: Dictionary = RobotBracketsLook.parse(text.replace(good, cases[good]))
		if not look.has("error") or not (look["error"] as String).contains("pickups."):
			return "replacing %s gave %s" % [good, look]
	if not PickupBracketsLook.parse_section([]).has("error"):
		return "a list was taken for the section"
	return ""


func test_one_bracket_per_pickup_in_view_and_none_behind() -> String:
	var items: Array[SalvageItem] = _items([SalvageItem.new("needle_gun", Vector3(0, 0, -8)),
		SalvageItem.new("pulse_cannon", Vector3(0, 0, 8))])
	var heaps: Array[ComponentItem] = _heaps([ComponentItem.new("cell_salts", 1, Vector3(2, 0, -10)),
		ComponentItem.new("core_glass", 1, Vector3(0, 0, 12))])
	var salvage: SalvageView = _salvage_view(items)
	var heap_view: ComponentView = _heap_view(heaps)
	var brackets: PickupBrackets = PickupBrackets.new()
	brackets.show_brackets(salvage, items, heap_view, heaps, Transform3D.IDENTITY)
	var problem: String = ""
	if brackets.shown_last != 2 or brackets.salvage_shown_last != 1 or brackets.heaps_shown_last != 1:
		problem = "%d brackets (%d parts, %d heaps); expected one of each ahead" % [brackets.shown_last,
			brackets.salvage_shown_last, brackets.heaps_shown_last]
	elif brackets.bracket_transform(0).origin.z > -6.0 or brackets.bracket_transform(1).origin.x < 1.0:
		problem = "brackets at %s and %s" % [brackets.bracket_transform(0).origin, brackets.bracket_transform(1).origin]
	salvage.free()
	heap_view.free()
	brackets.free()
	return problem


func test_no_bracket_for_a_pickup_in_a_box_not_drawn_or_too_far() -> String:
	# Two boxes, the far one (round the pickup at 40 m) not drawn.
	var union: BoxUnion = BoxUnion.new([BoxBounds.new(Vector3(-5, -5, -15), Vector3(5, 5, -5)),
		BoxBounds.new(Vector3(-5, -5, -45), Vector3(5, 5, -35))] as Array[BoxBounds])
	var shown: VisibleBoxes = VisibleBoxes.new(union)
	var flags: Array[bool] = [true, false]
	shown.set_flags(flags)
	var items: Array[SalvageItem] = _items([SalvageItem.new("needle_gun", Vector3(0, 0, -10)),
		SalvageItem.new("needle_gun", Vector3(0, 0, -40)), SalvageItem.new("needle_gun", Vector3(0, 0, -100))])
	var salvage: SalvageView = _salvage_view(items, shown)
	var brackets: PickupBrackets = PickupBrackets.new()
	brackets.show_brackets(salvage, items, null, _heaps([]), Transform3D.IDENTITY)
	var count: int = brackets.shown_last
	salvage.free()
	salvage = _salvage_view(items)
	brackets.show_brackets(salvage, items, null, _heaps([]), Transform3D.IDENTITY)
	var unboxed: int = brackets.shown_last
	salvage.free()
	brackets.free()
	if count != 1:
		return "%d brackets with one pickup in a drawn box" % count
	if unboxed != 2:
		return "%d brackets with two pickups within %.0f m" % [unboxed, PickupBracketsLook.FALLBACK["fade_end_m"]]
	return ""


func test_each_bracket_takes_its_kinds_look_colour_and_fades() -> String:
	var items: Array[SalvageItem] = _items([SalvageItem.new("needle_gun", Vector3(0, 0, -5)),
		SalvageItem.new("needle_gun", Vector3(0, 0, -50))])
	var heaps: Array[ComponentItem] = _heaps([ComponentItem.new("core_glass", 1, Vector3(1, 0, -6))])
	var salvage: SalvageView = _salvage_view(items)
	var heap_view: ComponentView = _heap_view(heaps)
	var brackets: PickupBrackets = PickupBrackets.new()
	brackets.show_brackets(salvage, items, heap_view, heaps, Transform3D.IDENTITY)
	var part: Color = salvage.look_for("needle_gun")["emission_color"]
	var kind: Color = heap_view.color_for("core_glass")
	var near: Color = brackets.bracket_color(0)
	var far: Color = brackets.bracket_color(1)
	var heap: Color = brackets.bracket_color(2)
	salvage.free()
	heap_view.free()
	brackets.free()
	if not Color(near, 1.0).is_equal_approx(Color(part, 1.0)) or not Color(heap, 1.0).is_equal_approx(Color(kind, 1.0)):
		return "colours %s and %s for looks %s and %s" % [near, heap, part, kind]
	if not is_equal_approx(near.a, float(PickupBracketsLook.FALLBACK["alpha"])) or far.a >= near.a or far.a <= 0.0:
		return "alpha %.2f near and %.2f far" % [near.a, far.a]
	return ""


func test_the_pickups_shape_differs_from_the_robots() -> String:
	var robot: PackedVector3Array = RobotBrackets.build_mesh(0.28, 0.07).surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
	var pickup: PackedVector3Array = PickupBrackets.build_mesh(0.28, 0.07).surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
	if pickup.size() != robot.size():
		return "%d vertices against the robots' %d" % [pickup.size(), robot.size()]
	var tip: bool = false
	for point: Vector3 in pickup:
		if point.is_equal_approx(Vector3(0.5, 0.5, 0.0)):
			return "the pickups' bracket has the robots' square corner"
		if point.is_equal_approx(Vector3(0.0, 0.5, 0.0)):
			tip = true
		if absf(point.x) + absf(point.y) > 0.5 + 1e-4:
			return "a point %s outside the 1 m diamond" % point
	if not tip:
		return "no chevron tip on the diamond's top"
	return ""


func test_all_brackets_are_one_draw_and_a_frame_allocates_nothing() -> String:
	var items: Array[SalvageItem] = []
	var heaps: Array[ComponentItem] = []
	for index: int in 10:
		items.append(SalvageItem.new("needle_gun", Vector3(float(index) - 5.0, 1.0, -12.0)))
		heaps.append(ComponentItem.new("cell_salts", 1, Vector3(float(index) - 5.0, -1.0, -12.0)))
	var salvage: SalvageView = _salvage_view(items)
	var heap_view: ComponentView = _heap_view(heaps)
	var brackets: PickupBrackets = PickupBrackets.new()
	brackets.show_brackets(salvage, items, heap_view, heaps, Transform3D.IDENTITY)
	var multimesh: MultiMesh = brackets.instance().multimesh
	var capacity: int = multimesh.instance_count
	var objects: float = Performance.get_monitor(Performance.OBJECT_COUNT)
	for frame: int in 10:
		salvage.show_salvage(items, items, 1.0)
		brackets.show_brackets(salvage, items, heap_view, heaps, Transform3D(Basis.IDENTITY, Vector3(0, 0, frame * 0.1)))
	var problem: String = ""
	var drawn: int = 0
	for child: Node in brackets.get_children():
		if child is GeometryInstance3D:
			drawn += 1
	if drawn != 1 or brackets.shown_last != 20:
		problem = "%d drawn nodes for %d brackets; expected one for 20" % [drawn, brackets.shown_last]
	elif brackets.instance().multimesh != multimesh or multimesh.instance_count != capacity:
		problem = "the multimesh was replaced or resized on a frame"
	elif Performance.get_monitor(Performance.OBJECT_COUNT) != objects:
		problem = "ten frames made %d objects" % int(Performance.get_monitor(Performance.OBJECT_COUNT) - objects)
	elif multimesh.mesh.get_surface_count() != 1:
		problem = "the bracket mesh has %d surfaces, not one" % multimesh.mesh.get_surface_count()
	salvage.free()
	heap_view.free()
	brackets.free()
	return problem


func test_more_pickups_than_its_capacity_grows_the_one_multimesh() -> String:
	var look: Dictionary = RobotBracketsLook.FALLBACK.duplicate(true)
	(look[PickupBracketsLook.KEY] as Dictionary)["capacity"] = 1.0
	var brackets: PickupBrackets = PickupBrackets.new(look)
	var items: Array[SalvageItem] = _items([SalvageItem.new("needle_gun", Vector3(0, 0, -10)),
		SalvageItem.new("needle_gun", Vector3(3, 0, -10)), SalvageItem.new("needle_gun", Vector3(-3, 0, -10))])
	var salvage: SalvageView = _salvage_view(items)
	brackets.show_brackets(salvage, items, null, _heaps([]), Transform3D.IDENTITY)
	var shown: int = brackets.shown_last
	var count: int = brackets.instance().multimesh.instance_count
	salvage.free()
	brackets.free()
	if shown != 3 or count < 3:
		return "%d brackets in a multimesh of %d" % [shown, count]
	return ""


func test_the_brackets_write_no_simulation_state() -> String:
	var items: Array[SalvageItem] = _items([SalvageItem.new("needle_gun", Vector3(0, 0, -8), Vector3(1, 0, 0))])
	var heaps: Array[ComponentItem] = _heaps([ComponentItem.new("cell_salts", 2, Vector3(1, 0, -9))])
	var before: String = var_to_str([items[0].position, items[0].velocity, items[0].part_id, heaps[0].position,
		heaps[0].count, heaps[0].kind_id])
	var salvage: SalvageView = _salvage_view(items)
	var heap_view: ComponentView = _heap_view(heaps)
	var brackets: PickupBrackets = PickupBrackets.new()
	brackets.show_brackets(salvage, items, heap_view, heaps, Transform3D(Basis(Vector3.UP, 0.3), Vector3(0, 1, 2)))
	PickupBrackets.feed(brackets, salvage, items, heap_view, heaps, null)
	var hidden: bool = not brackets.instance().visible
	salvage.free()
	heap_view.free()
	brackets.free()
	if var_to_str([items[0].position, items[0].velocity, items[0].part_id, heaps[0].position, heaps[0].count,
			heaps[0].kind_id]) != before:
		return "a pickup changed"
	if not hidden:
		return "with no eye the brackets still show"
	return ""


func test_the_combat_wiring_adds_the_brackets_beside_the_pickups() -> String:
	var world: Node3D = Node3D.new()
	var combat: CombatWiring = CombatWiring.new()
	combat.attach(world)
	var problem: String = ""
	if combat.pickup_brackets == null or combat.pickup_brackets.get_parent() != world:
		problem = "the brackets are not under the world node"
	world.free()
	return problem
