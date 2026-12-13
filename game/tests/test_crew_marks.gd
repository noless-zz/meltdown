extends RefCounted

## What each teammate's ship shows of its pilot in co-op (#2306, MP-10, GFX-2,
## MP-2): with `crew` on, every other ship drawn by `OtherShipsView` carries a
## helmet at the cockpit's eye turned where the pilot looks, its headlight while
## the ship's is on and the map hologram while the pilot holds it. The view is
## handed copies and never writes the simulation.


static func _ship(position: Vector3, facing: Vector3 = Vector3(0, 0, -1)) -> ShipState:
	var ship: ShipState = ShipState.new()
	ship.position = position
	ship.orientation = Basis.looking_at(facing, Vector3.UP)
	return ship


func test_without_crew_the_view_draws_no_pilot_light_or_map() -> String:
	var view: OtherShipsView = OtherShipsView.new()
	var ships: Array[ShipState] = [_ship(Vector3.ZERO), _ship(Vector3.ONE)]
	var heads: Array[Vector3] = [Vector3.LEFT, Vector3.UP]
	var maps: Array[bool] = [true, true]
	view.show_ships(ships, ships, 0.0, heads, maps)
	var marks: Array[Node] = view.find_children("*", "CrewMarks", true, false)
	var lights: Array[Node] = view.find_children("*", "Light3D", true, false)
	view.free()
	if not marks.is_empty() or not lights.is_empty():
		return "the stress scene's view drew %d pilots and %d lights" % [marks.size(), lights.size()]
	return ""


func test_each_other_ship_gets_a_helmet_headlight_and_held_map() -> String:
	var view: OtherShipsView = OtherShipsView.new()
	view.crew = true
	var ships: Array[ShipState] = [_ship(Vector3(4, 0, 0)), _ship(Vector3(-4, 1, 0), Vector3(1, 0, 0))]
	ships[1].headlight_on = false
	var heads: Array[Vector3] = [Vector3(-1, 0, -1).normalized(), Vector3(0, 0.5, -1).normalized()]
	var maps: Array[bool] = [true, false]
	view.show_ships(ships, ships, 0.0, heads, maps)
	var problem: String = ""
	for index: int in 2:
		var model: ShipModel = view.models()[index]
		var marks: CrewMarks = model.get_node_or_null(CrewMarks.NODE_NAME) as CrewMarks
		if marks == null:
			problem = "ship %d has no pilot marks" % index
			break
		var looking: Vector3 = -(marks.helmet().get_parent() as Node3D).basis.z
		if not looking.is_equal_approx(heads[index]):
			problem = "pilot %d looks %s, its head says %s" % [index, looking, heads[index]]
		var eye: Vector3 = model.transform * (marks.helmet().get_parent() as Node3D).position
		var expected_eye: Vector3 = model.transform * view.models()[index].ship_look().look[ShipLook.CANOPIES]["eye_m"]
		if problem == "" and not eye.is_equal_approx(expected_eye):
			problem = "pilot %d sits at %s, the cockpit's eye is at %s" % [index, eye, expected_eye]
		var lit: bool = index == 0
		var light: SpotLight3D = marks.headlight()
		if problem == "" and (light.visible != lit or (LightBudget.wanted_of(light) > 0.0) != lit
				or light.shadow_enabled):
			problem = "ship %d's headlight: shown %s, energy %s, shadows %s" % [
					index, light.visible, LightBudget.wanted_of(light), light.shadow_enabled]
		if problem == "" and marks.held_map().visible != maps[index]:
			problem = "pilot %d's map shown %s, held %s" % [index, marks.held_map().visible, maps[index]]
		if problem == "" and -light.basis.z != Vector3.FORWARD:
			problem = "ship %d's headlight points %s" % [index, -light.basis.z]
	view.free()
	return problem


func test_the_head_turns_smoothly_to_a_new_direction() -> String:
	var marks: CrewMarks = CrewMarks.create(ShipLook.load_file())
	marks.show_crew(true, Vector3.FORWARD, false)
	marks.show_crew(true, Vector3.LEFT, false)
	var halfway: Vector3 = marks.facing()
	var problem: String = ""
	if halfway.is_equal_approx(Vector3.FORWARD) or halfway.is_equal_approx(Vector3.LEFT):
		problem = "one head later the helmet faces %s, not part way" % halfway
	for i: int in 40:
		marks.show_crew(true, Vector3.LEFT, false)
	if problem == "" and marks.facing().distance_to(Vector3.LEFT) > 0.001:
		problem = "the helmet settled at %s, not left" % marks.facing()
	marks.show_crew(true, Vector3.UP, false)
	for i: int in 40:
		marks.show_crew(true, Vector3.UP, false)
	if problem == "" and not CrewMarks.facing_basis(marks.facing()).is_finite():
		problem = "looking straight up gave no basis"
	marks.free()
	return problem


func test_the_crew_look_file_is_read_and_checked() -> String:
	var shipped: Dictionary = CrewLook.parse(FileAccess.get_file_as_string(CrewLook.DEFAULT_FILE))
	if shipped != CrewLook.FALLBACK:
		return "the shipped file reads %s, the fallback is %s" % [shipped, CrewLook.FALLBACK]
	var bad: Dictionary = CrewLook.FALLBACK.duplicate()
	bad["head_blend"] = 0.0
	if not CrewLook.parse(JSON.stringify(bad)).get("error", "").contains("head_blend"):
		return "a head blend of 0 was accepted"
	bad = CrewLook.FALLBACK.duplicate()
	bad["glow"] = 1.0
	if not CrewLook.parse(JSON.stringify(bad)).get("error", "").contains("unknown key"):
		return "an unknown key was accepted"
	return ""


func test_drawing_the_crew_never_writes_the_simulation() -> String:
	for path: String in ["res://view/crew_marks.gd", "res://view/crew_look.gd", "res://view/other_ships_view.gd"]:
		var source: String = FileAccess.get_file_as_string(path)
		for forbidden: String in ["Sim", "LocalSession", "NetClient", "NetHost", "NetOthers", ".sim"]:
			if source.contains(forbidden + " ") or source.contains(forbidden + ".") or source.contains(forbidden + ")"):
				return "%s names %s" % [path, forbidden]
	var sim: Sim = Sim.new(2306, 3)
	sim.set_start_pose(1, Vector3(5, 0, 0), Basis.IDENTITY)
	sim.set_start_pose(2, Vector3(-5, 0, 0), Basis.IDENTITY)
	var others: NetOthers = NetOthers.new()
	var heads: NetHeads = NetHeads.new()
	heads.take(1, 6, Vector3.LEFT, true)
	others.take(sim, 0, heads)
	var before: int = sim.state_hash()
	var view: OtherShipsView = OtherShipsView.new()
	view.crew = true
	var current: Array[ShipState] = others.current()
	view.show_ships(others.previous(), current, 0.5, others.heads(), others.maps())
	current[0].position = Vector3(100, 100, 100)
	current[0].hull = 0.0
	view.show_ships(others.previous(), current, 0.5, others.heads(), others.maps())
	view.free()
	if sim.state_hash() != before or sim.ships[1].position != Vector3(5, 0, 0):
		return "drawing or changing the copies changed the sim"
	return ""
