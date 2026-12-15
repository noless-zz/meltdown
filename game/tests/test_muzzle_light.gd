extends RefCounted

## The muzzle light (#2367, LGT-1, GFX-4, CMB-1, ARC-4): a ship's shot lights
## one short light at its muzzle in the weapon's colour for the weapon's
## duration; rapid fire keeps one light per ship, never one per shot; with the
## budget full it takes no slot from the headlight or the cockpit lamp; and its
## look is data in `projectile_look.json`.

const FRAME_S: float = 1.0 / 90.0
const LOOK_PATH: String = "user://test_muzzle_light_look.json"


## The shipped look, parsed, with its `weapons` rows.
static func _shipped() -> Dictionary:
	return ProjectileLook.parse_shipped(FileAccess.get_file_as_string(ProjectileLook.DEFAULT_FILE))


static func _lights(lamps: Array[OmniLight3D]) -> Array[Light3D]:
	var all: Array[Light3D] = []
	all.assign(lamps)
	return all


func test_a_shot_lights_the_muzzle_in_the_weapons_colour_for_its_duration() -> String:
	var shipped: Dictionary = _shipped()
	if shipped.has("error"):
		return "shipped look refused: %s" % shipped["error"]
	var look: Dictionary = ProjectileWeaponLooks.look_for(shipped, "needle_gun")
	var seconds: float = look["muzzle_light_s"]
	var host: Node3D = Node3D.new()
	var lamps: BoltLights = BoltLights.new(host)
	var at: Vector3 = Vector3(0.3, -0.25, -0.6)
	lamps.fire_muzzle(0, at, at, look)
	var lamp: OmniLight3D = lamps.muzzle(0)
	var problem: String = ""
	if seconds <= 0.0:
		problem = "the needle gun's muzzle light lasts %s s" % seconds
	elif lamp == null or not lamp.visible:
		problem = "no muzzle light shown after a shot"
	elif lamp.light_color != look["muzzle_light_color"] or lamp.position != at \
			or not is_equal_approx(lamp.omni_range, look["muzzle_light_range_m"]) \
			or not is_equal_approx(lamp.light_energy, look["muzzle_light_energy"]) \
			or lamp.shadow_enabled:
		problem = "light %s at %s, range %s, energy %s, shadow %s" % [lamp.light_color,
			lamp.position, lamp.omni_range, lamp.light_energy, lamp.shadow_enabled]
	elif look["muzzle_light_color"] == ProjectileWeaponLooks.look_for(shipped, "slug_thrower")["muzzle_light_color"]:
		problem = "the needle gun and the slug thrower share a muzzle light colour"
	if problem == "":
		lamps.age_muzzles(seconds * 0.9)
		if not lamp.visible:
			problem = "the light went out before its duration"
	if problem == "":
		lamps.age_muzzles(seconds * 0.2)
		if lamp.visible:
			problem = "the light still shows after its duration"
	host.free()
	return problem


func test_rapid_fire_keeps_one_muzzle_light_per_ship() -> String:
	var look: Dictionary = ProjectileWeaponLooks.look_for(_shipped(), "needle_gun")
	var host: Node3D = Node3D.new()
	var lamps: BoltLights = BoltLights.new(host)
	for shot: int in 30:
		lamps.fire_muzzle(0, Vector3(0.3, -0.25, -0.6), Vector3(0.3, -0.25, -0.6), look)
		lamps.age_muzzles(4.0 / 60.0)  # The needle gun fires every 4 ticks.
	var problem: String = ""
	if lamps.muzzle_count() != 1 or host.get_child_count() != 1:
		problem = "%d muzzle lights, %d nodes after 30 shots" % [lamps.muzzle_count(), host.get_child_count()]
	elif not lamps.muzzle(0).visible:
		problem = "the light went out during rapid fire"
	else:
		lamps.fire_muzzle(1, Vector3.ZERO, Vector3.ZERO, look)
		if lamps.muzzle_count() != 2 or host.get_child_count() != 2:
			problem = "a second ship made %d muzzle lights" % lamps.muzzle_count()
	host.free()
	return problem


func test_a_look_with_no_duration_lights_nothing() -> String:
	var look: Dictionary = ProjectileWeaponLooks.look_for(ProjectileLook.parse("{}"), "needle_gun")
	var host: Node3D = Node3D.new()
	var lamps: BoltLights = BoltLights.new(host)
	lamps.fire_muzzle(0, Vector3.ZERO, Vector3.ZERO, look)
	var count: int = lamps.muzzle_count()
	host.free()
	return "" if count == 0 else "the default look made %d muzzle lights" % count


func test_with_the_budget_full_the_muzzle_light_takes_no_reserved_slot() -> String:
	var scene: Node3D = Node3D.new()
	var budget: LightBudget = LightBudget.new()
	scene.add_child(budget)
	var headlight: Headlight = Headlight.new()
	scene.add_child(headlight)
	var cockpit: OmniLight3D = OmniLight3D.new()  # The cockpit lamp: never handed to the budget.
	cockpit.light_energy = 0.7
	scene.add_child(cockpit)
	var head_energy: float = headlight.light_energy
	var others: Array[OmniLight3D] = []
	for index: int in budget.slots():
		var lamp: OmniLight3D = OmniLight3D.new()
		lamp.position = Vector3(2.0 + index, 0.0, 0.0)
		scene.add_child(lamp)
		LightBudget.want(lamp, 2.0)
		others.append(lamp)
	for frame: int in ceili(budget.fade_seconds / FRAME_S) + 2:
		budget.step(_lights(others), FRAME_S, Vector3.ZERO)
	var host: Node3D = Node3D.new()
	scene.add_child(host)
	var lamps: BoltLights = BoltLights.new(host)
	var look: Dictionary = ProjectileWeaponLooks.look_for(_shipped(), "slug_thrower")
	look["muzzle_light_s"] = 0.5  # Long enough to fade in after a leaving light.
	lamps.fire_muzzle(0, Vector3(0.3, -0.25, -0.6), Vector3(0.3, -0.25, -0.6), look)
	var all: Array[OmniLight3D] = others.duplicate()
	all.append(lamps.muzzle(0))
	var problem: String = ""
	var muzzle_lit: bool = false
	for frame: int in ceili(0.5 / FRAME_S):
		budget.step(_lights(all), FRAME_S, Vector3.ZERO)
		lamps.age_muzzles(FRAME_S)
		var lit: int = 0
		for lamp: OmniLight3D in all:
			lit += 1 if LightBudget.shown(lamp) and lamp.light_energy > 0.0 else 0
		muzzle_lit = muzzle_lit or lamps.muzzle(0).light_energy > 0.0
		if headlight.light_energy != head_energy or not is_equal_approx(cockpit.light_energy, 0.7):
			problem = "frame %d: headlight %s, cockpit lamp %s" % [frame, headlight.light_energy, cockpit.light_energy]
		elif lit > budget.slots() or lit + 2 > budget.max_in_view:
			problem = "frame %d: %d budgeted lights lit, %d slots" % [frame, lit, budget.slots()]
		if problem != "":
			break
	if problem == "" and not muzzle_lit:
		problem = "the muzzle light nearest the viewer never got a budget slot"
	scene.free()
	return problem


func test_the_view_lights_a_ship_shot_and_not_a_robot_shot() -> String:
	var view: ProjectileView = ProjectileView.new()
	var ship: ShipState = ShipState.new()
	var ids: Array[String] = ["needle_gun"]
	ship.primary_ids = ids
	var ships: Array[ShipState] = [ship]
	view.set_scene(ships, [] as Array[RobotState], null)
	var pose: Transform3D = Transform3D(Basis.IDENTITY, Vector3(5.0, 0.0, 0.0))
	var robot_shot: Projectile = Projectile.new(Vector3(0.0, 0.0, -20.0), Vector3(0.0, 0.0, 60.0),
		Projectile.robot_owner(0), 30, 3.0)
	view.show_projectiles([robot_shot] as Array[Projectile], 1.0, [pose] as Array[Transform3D])
	var problem: String = ""
	if view.muzzle_light(0) != null:
		problem = "a robot's shot lit the ship's muzzle light"
	var shot: Projectile = Projectile.new(Vector3(5.0, 0.0, 0.0), Vector3(0.0, 0.0, -60.0), 0, 30, 3.0)
	view.show_projectiles([robot_shot, shot] as Array[Projectile], 1.0, [pose] as Array[Transform3D])
	var lamp: OmniLight3D = view.muzzle_light(0)
	var needle: Dictionary = view.meshes.look("needle_gun")
	if problem != "":
		pass
	elif lamp == null or not lamp.visible:
		problem = "a ship's shot lit no muzzle light"
	elif lamp.position != pose * view.muzzles.for_slot(0) or lamp.light_color != needle["muzzle_light_color"]:
		problem = "muzzle light at %s in %s" % [lamp.position, lamp.light_color]
	else:
		view._process(float(needle["muzzle_light_s"]) + 0.01)
		if lamp.visible:
			problem = "the muzzle light outlived its duration"
	view.free()
	return problem


func test_bad_muzzle_light_values_are_refused() -> String:
	var cases: Dictionary[String, String] = {
		"{\"muzzle_light_s\": 0.9}": "muzzle_light_s",
		"{\"muzzle_light_energy\": -1}": "muzzle_light_energy",
		"{\"muzzle_light_color\": [1, 1]}": "muzzle_light_color",
		"{\"weapons\": {\"needle_gun\": {\"muzzle_light_range_m\": 0.1}}}": "muzzle_light_range_m",
	}
	for text: String in cases:
		var parsed: Dictionary = ProjectileLook.parse(text)
		if not parsed.has("error") or not (parsed["error"] as String).contains(cases[text]):
			return "%s gave %s" % [text, parsed]
	var good: Dictionary = ProjectileLook.parse(
		"{\"weapons\": {\"needle_gun\": {\"muzzle_light_color\": [0.1, 0.2, 0.3], \"muzzle_light_s\": 0.1}}}")
	if good.has("error"):
		return "a weapon row with a muzzle light was refused: %s" % good["error"]
	if ProjectileLook.DEFAULTS["muzzle_light_s"] != 0.0:
		return "a look without the key should light no muzzle light"
	return ""
