extends RefCounted

## Tunnel rings (#2368, LGT-1, GFX-4, PRF-4, ARC-4): where they stand, that a
## level's rings are one draw call with no light, that they face into the
## tunnel, and that they take the meltdown's look with the guide strips.

const RingsCheck := preload("res://acceptance/checks/tunnel_rings_check.gd")
const LEVEL_FILE: String = "res://data/levels/g2_level.json"


func _rules() -> Dictionary:
	return TunnelRingRules.parse(LevelLook.load_file()[TunnelRingRules.KEY])


## A tunnel 8 m square along z, and a room across its middle on one side.
func _tunnel_with_a_side_room() -> BoxUnion:
	var boxes: Array[BoxBounds] = [BoxBounds.new(Vector3(-4, -4, -60), Vector3(4, 4, 0)),
		BoxBounds.new(Vector3(3, -8, -40), Vector3(23, 8, -20))]
	return BoxUnion.new(boxes)


func _g2_view() -> LevelView:
	return LevelSwitch.show_level(Node3D.new(), LevelSwitch.load_level(LEVEL_FILE))


func test_rings_stand_evenly_in_tunnels_and_clear_of_openings() -> String:
	var union: BoxUnion = _tunnel_with_a_side_room()
	var rules: Dictionary = _rules()
	var rings: Array[Dictionary] = TunnelRings.place(union, rules, 0.3)
	var spacing: float = float(rules["spacing_m"])
	if rings.size() < 3:
		return "a 60 m tunnel got %d rings" % rings.size()
	for index: int in rings.size():
		var at: float = rings[index]["at"]
		if int(rings[index]["box"]) != 0 or int(rings[index]["axis"]) != 2:
			return "ring %d stands in box %d across axis %d" % [index, rings[index]["box"], rings[index]["axis"]]
		if at > -40.5 and at < -19.5:
			return "a ring at %s crosses the opening at -40..-20" % at
		var steps: float = (at - float(rings[0]["at"])) / spacing
		if absf(steps - roundf(steps)) > 1e-3:
			return "a ring at %s is not on the %s m spacing" % [at, spacing]
		if (rings[index]["pieces"] as Array).size() != 8:
			return "a ring has %d strips" % (rings[index]["pieces"] as Array).size()
	return ""


func test_rooms_and_stubs_get_no_ring() -> String:
	var rules: Dictionary = _rules()
	var cases: Dictionary = {Vector3(30, 16, 30): -1, Vector3(10, 10, 12): -1, Vector3(10, 10, 30): 2,
		Vector3(12, 40, 12): 1, Vector3(40, 10, 10): 0}
	for size: Vector3 in cases:
		var axis: int = TunnelRings.run_axis(BoxBounds.new(Vector3.ZERO, size), rules)
		if axis != cases[size]:
			return "a %s box runs along %d, expected %d" % [size, axis, cases[size]]
	if not TunnelRings.positions(0.0, 2.0 * float(rules["end_margin_m"]) - 0.1, rules).is_empty():
		return "a tunnel shorter than its end margins got a ring"
	return ""


func test_every_strip_is_drawn_from_inside_on_the_walls() -> String:
	var box: BoxBounds = _tunnel_with_a_side_room().boxes[0]
	var ring: Dictionary = TunnelRings.place(_tunnel_with_a_side_room(), _rules(), 0.3)[0]
	var middle: Vector3 = Vector3(0, 0, ring["at"])
	for piece: Dictionary in ring["pieces"]:
		var corners: Array[Vector3] = LevelBevels.triangles(piece)
		var normal: Vector3 = piece["normal"]
		if (middle - corners[0]).dot(normal) <= 0.0:
			return "a strip with normal %s faces out of the tunnel" % normal
		for start: int in [0, 3]:
			# Godot draws the side from which the corners run clockwise.
			var drawn: Vector3 = (corners[start + 2] - corners[start]).cross(corners[start + 1] - corners[start])
			if drawn.dot(normal) <= 0.0:
				return "a strip with normal %s is drawn from outside" % normal
		for corner: Vector3 in corners:
			if corner.clamp(box.min_corner, box.max_corner) != corner:
				return "a strip's corner %s lies in the rock" % corner
	return ""


func test_a_level_s_rings_are_one_draw_call_and_no_light() -> String:
	var view: LevelView = _g2_view()
	var measurements: Dictionary = {}
	var verdict: Array = RingsCheck.judge_view(view, measurements)
	var result: String = ""
	if verdict[0] != AcceptanceReport.RESULT_PASS:
		result = "G2 fails the check: %s" % [verdict]
	elif int(measurements["tunnel_ring_triangles"]) != view.tunnel_rings.rings.size() * 16:
		result = "%d rings draw %d triangles" % [view.tunnel_rings.rings.size(), measurements["tunnel_ring_triangles"]]
	elif not TunnelRings.SHADER.code.contains("unshaded"):
		result = "the rings are lit"
	else:
		var node: MeshInstance3D = view.get_node(TunnelRings.NODE_NAME) as MeshInstance3D
		if node.cast_shadow != GeometryInstance3D.SHADOW_CASTING_SETTING_OFF:
			result = "the rings cast shadows"
	view.get_parent().free()
	return result


func test_building_again_replaces_the_rings() -> String:
	var view: LevelView = _g2_view()
	view.build(_tunnel_with_a_side_room())
	var nodes: int = view.find_children("TunnelRings*", "MeshInstance3D", true, false).size()
	var rings: int = view.tunnel_rings.rings.size()
	var room: Array[BoxBounds] = [BoxBounds.new(Vector3.ZERO, Vector3(30, 16, 30))]
	view.build(BoxUnion.new(room))
	var left: int = view.find_children("TunnelRings*", "MeshInstance3D", true, false).size()
	var verdict: Array = RingsCheck.judge_view(view, {})
	view.get_parent().free()
	if nodes != 1 or rings == 0:
		return "a second build left %d ring meshes for %d rings" % [nodes, rings]
	if left != 0 or verdict[0] != AcceptanceReport.RESULT_FAIL:
		return "a lone room has %d ring meshes and the check says %s" % [left, verdict]
	return ""


func test_the_rings_take_the_meltdown_s_look() -> String:
	var view: LevelView = _g2_view()
	view.meltdown_walls.show(3.0)
	var material: ShaderMaterial = view.tunnel_rings.material
	var got: Variant = material.get_shader_parameter(MeltdownWalls.PARAMETER)
	var strip: Variant = material.get_shader_parameter(MeltdownWalls.STRIP_PARAMETER)
	var want: Vector3 = view.meltdown_walls.value()
	var want_strip: Color = view.meltdown_walls.rules["strip_color"]
	view.get_parent().free()
	if got != want or want == MeltdownWalls.OFF:
		return "the rings show meltdown %s, not %s" % [got, want]
	return "" if strip == want_strip else "the rings' alert colour is %s" % strip


func test_bad_rules_name_their_field_and_draw_nothing() -> String:
	var shipped: Dictionary = LevelLook.load_file()
	var cases: Dictionary[String, Dictionary] = {
		"tunnel_rings.spacing_m": {"spacing_m": 0.5},
		"tunnel_rings.energy must be a number": {"energy": true},
		"tunnel_rings.color": {"color": [1, 2, 0]},
		"tunnel_rings has unknown key \"glow\"": {"glow": 1},
	}
	for expected: String in cases:
		var look: Dictionary = shipped.duplicate(true)
		(look[TunnelRingRules.KEY] as Dictionary).merge(cases[expected], true)
		var made: TunnelRings = TunnelRings.for_look(_tunnel_with_a_side_room(), look)
		if not made.error.contains(expected) or not made.rings.is_empty() or made.node() != null:
			return "expected \"%s\", got \"%s\" and %d rings" % [expected, made.error, made.rings.size()]
	shipped.erase(TunnelRingRules.KEY)
	var none: TunnelRings = TunnelRings.for_look(_tunnel_with_a_side_room(), shipped)
	return "" if none.error == "" and none.rings.is_empty() else "a look without the section drew rings"


func test_the_g2_step_checks_the_rings() -> String:
	for step: AcceptanceStep in AcceptanceSuite.load_named("m6")[0].steps:
		if step.id == "guide_lights_g2":
			return "" if step.checks.has(RingsCheck.CHECK) else "the step does not check %s" % RingsCheck.CHECK
	return "m6 has no guide_lights_g2 step"
