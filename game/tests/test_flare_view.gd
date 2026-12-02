extends RefCounted

## The burning flares in the view (#1603; CMB-5, LGT-1, GFX-4, MP-2): the
## look file, one light and bead per flare placed where it burns and dimmed
## over the end of its burn, every light handed to the `LightBudget` so flares
## never make a ninth light, and the wiring that reads the session's flares.

const FRAME_S: float = 1.0 / 90.0


static func _positions(count: int) -> Array[Vector3]:
	var positions: Array[Vector3] = []
	for index: int in count:
		positions.append(Vector3(float(index + 1), 0.0, 0.0))
	return positions


static func _seconds(count: int, each: float) -> Array[float]:
	var seconds: Array[float] = []
	for index: int in count:
		seconds.append(each)
	return seconds


func test_the_shipped_look_is_read() -> String:
	var view: FlareView = FlareView.new()
	var problem: String = view.look_error
	if problem == "" and FlareLook.parse(FileAccess.get_file_as_string(FlareLook.DEFAULT_FILE)).size() \
			!= FlareLook.FALLBACK.size():
		problem = "the shipped file and the fallback differ in keys"
	if problem == "" and float(view.look["energy"]) <= 0.0:
		problem = "a flare gives no light"
	view.free()
	return problem


func test_a_bad_look_is_refused_naming_the_field() -> String:
	var good: Dictionary = {"color": [1.0, 0.9, 0.6], "energy": 2.0, "range_m": 10.0, "glow_radius_m": 0.1,
		"fade_out_seconds": 3.0}
	var cases: Dictionary = {"energy": -1.0, "range_m": 100.0, "color": [1.0, 2.0, 0.0],
		"glow_radius_m": "big", "fade_out_seconds": 61.0}
	for key: String in cases:
		var bad: Dictionary = good.duplicate()
		bad[key] = cases[key]
		var look: Dictionary = FlareLook.parse(JSON.stringify(bad))
		if not look.has("error") or not String(look["error"]).contains(key):
			return "%s = %s gave %s" % [key, cases[key], look]
	var extra: Dictionary = good.duplicate()
	extra["shadow"] = true
	if not String(FlareLook.parse(JSON.stringify(extra)).get("error", "")).contains("shadow"):
		return "an unknown key was taken"
	return ""


func test_each_flare_gets_a_light_and_bead_where_it_burns() -> String:
	var view: FlareView = FlareView.new()
	view.show_flares(_positions(3), _seconds(3, 20.0))
	var problem: String = ""
	if view.shown_count() != 3:
		problem = "%d flares shown of 3" % view.shown_count()
	for index: int in 3:
		var lamp: OmniLight3D = view.light(index)
		if problem == "" and (lamp.position != Vector3(float(index + 1), 0.0, 0.0) or lamp.shadow_enabled
				or lamp.light_energy != float(view.look["energy"])):
			problem = "light %d at %s, shadow %s, energy %s" % [index, lamp.position, lamp.shadow_enabled,
				lamp.light_energy]
	view.show_flares(_positions(1), _seconds(1, 20.0))
	if problem == "" and (view.shown_count() != 1 or view.pool_size() != 3):
		problem = "after two burnt out: %d shown, %d pooled" % [view.shown_count(), view.pool_size()]
	if problem == "" and view.get_node_or_null(FlareView.BEAD_PREFIX + "0") == null:
		problem = "no bead drawn"
	view.free()
	return problem


func test_a_flare_dims_over_the_end_of_its_burn() -> String:
	var look: Dictionary = FlareLook.FALLBACK
	var fade: float = float(look["fade_out_seconds"])
	var full: float = float(look["energy"])
	if FlareLook.energy_at(look, fade + 5.0) != full or FlareLook.energy_at(look, fade) != full:
		return "a flare well before its end is not at full energy"
	if not is_equal_approx(FlareLook.energy_at(look, fade * 0.5), full * 0.5):
		return "half way through the fade gives %s" % FlareLook.energy_at(look, fade * 0.5)
	if FlareLook.energy_at(look, 0.0) != 0.0:
		return "a burnt-out flare still asks for light"
	return ""


func test_flare_lights_go_through_the_budget_and_never_pass_it() -> String:
	var scene: Node3D = Node3D.new()
	scene.add_child(LightBudget.new())
	var budget: LightBudget = scene.get_node(LightBudget.NODE_NAME) as LightBudget
	var view: FlareView = FlareView.new()
	scene.add_child(view)
	var count: int = budget.slots() + 4
	view.show_flares(_positions(count), _seconds(count, 20.0))
	var all: Array[Light3D] = []
	for index: int in view.pool_size():
		all.append(view.light(index))
	var problem: String = ""
	for light: Light3D in all:
		if problem == "" and not light.is_in_group(LightBudget.LIGHTS_GROUP):
			problem = "%s is outside the budget" % light.name
	for frame: int in ceili(budget.fade_seconds / FRAME_S) * 3:
		budget.step(all, FRAME_S, Vector3.ZERO)
		var lit: int = 0
		for light: Light3D in all:
			lit += 1 if light.light_energy > 0.0 else 0
		if problem == "" and lit > budget.slots():
			problem = "frame %d: %d flare lights lit, budget %d" % [frame, lit, budget.slots()]
	if problem == "" and view.light(0).light_energy <= 0.0:
		problem = "the nearest flare is dark"
	if problem == "" and view.light(count - 1).light_energy != 0.0:
		problem = "the farthest flare is lit past the budget"
	scene.free()
	return problem


func test_the_wiring_shows_the_session_flares_without_writing_them() -> String:
	var session: LocalSession = LocalSession.new(0, null, BoxBounds.new(Vector3(-5.0, -5.0, -30.0), Vector3(5.0, 5.0, 5.0)))
	var world: Node3D = Node3D.new()
	var wiring: FlareWiring = FlareWiring.new()
	wiring.attach(world)
	wiring.attach(world)
	var problem: String = ""
	if world.get_child_count() != 1 or world.get_node_or_null(FlareView.NODE_NAME) == null:
		problem = "attach put %d nodes under the world" % world.get_child_count()
	session.sim.flares.append(Flare.new(Vector3(0.0, 1.0, -30.0), 120, 0))
	var before: int = session.sim.state_hash()
	wiring.update(session)
	if problem == "" and (wiring.view.shown_count() != 1 or wiring.view.light(0).position != Vector3(0.0, 1.0, -30.0)):
		problem = "the session's flare is not shown where it burns"
	var burning: Array = FlareWiring.burning_flares(session.sim)
	if problem == "" and not is_equal_approx(burning[1][0], 2.0):
		problem = "120 ticks read as %s s" % burning[1][0]
	if problem == "" and session.sim.state_hash() != before:
		problem = "showing the flares changed the simulation"
	world.free()
	return problem


func test_the_meltdown_wiring_carries_the_flares() -> String:
	var wiring: MeltdownWiring = MeltdownWiring.new()
	return "" if wiring.flares != null else "MeltdownWiring holds no flare wiring"
