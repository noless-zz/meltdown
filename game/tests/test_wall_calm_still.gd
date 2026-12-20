extends RefCounted

## The `wall_calm` check draws the same pictures every run of one replay (#2721,
## GFX-2, CMF-1, DEV-6). The comfort vignette and the parts that age by the
## engine's frame time are held still while it draws, and are put back as they
## were afterwards, also when the check fails part way.

const CHECK_SCRIPT: String = "res://acceptance/checks/wall_calm_check.gd"


static func _check() -> GDScript:
	return load(CHECK_SCRIPT) as GDScript


## A picture the check takes as drawn: not one flat colour.
static func _picture() -> Image:
	var image: Image = Image.create_empty(8, 6, false, Image.FORMAT_RGB8)
	for y: int in 6:
		for x: int in 8:
			image.set_pixel(x, y, Color(x / 8.0, y / 6.0, 0.3))
	return image


## A stand-in for the game scene: a camera with its vignette shown at 0.6, a
## level root, a reactor mid-pulse, particles, a muzzle lamp and a spinning pickup.
static func _scene() -> Node3D:
	var main: Node3D = Node3D.new()
	var camera: Camera3D = Camera3D.new()
	camera.name = "Camera"
	main.add_child(camera)
	var quad: Vignette = Vignette.new()
	quad.name = AcceptanceWallView.VIGNETTE_NODE
	var material: ShaderMaterial = ShaderMaterial.new()
	material.shader = load("res://xr/vignette.gdshader")
	quad.material_override = material
	camera.add_child(quad)
	quad.set_strength(0.6)
	var level: Node3D = Node3D.new()
	level.name = "Level"
	main.add_child(level)
	var reactor: ReactorView = ReactorView.new()
	reactor.pulse_phase = 0.37
	main.add_child(reactor)
	var particles: GPUParticles3D = GPUParticles3D.new()
	particles.name = "Embers"
	main.add_child(particles)
	var lamp: OmniLight3D = OmniLight3D.new()
	lamp.name = "%s0" % BoltLights.MUZZLE_PREFIX
	main.add_child(lamp)
	var salvage: SalvageView = SalvageView.new()
	var pickup: MeshInstance3D = MeshInstance3D.new()
	pickup.name = "Pickup"
	salvage.add_child(pickup)
	main.add_child(salvage)
	var wall: MeshInstance3D = MeshInstance3D.new()
	wall.name = "Wall"
	level.add_child(wall)
	return main


## Draws both poses with `grab` and returns what the vignette hook saw:
## {"calls": [hidden, ...], "at_grabs": [hidden while each picture was taken]}.
static func _draw(main: Node3D, grab: Callable, seen: Dictionary) -> Dictionary:
	var check: GDScript = _check()
	var kept_hook: Callable = check.get("hide_vignettes")
	seen["calls"] = []
	seen["hidden"] = false
	check.set("hide_vignettes", func(quads: Array[MeshInstance3D], hide: bool) -> void:
		(seen["calls"] as Array).append([quads.size(), hide])
		seen["hidden"] = hide)
	var runner: AcceptanceRunner = AcceptanceRunner.new()
	runner.main = main
	runner.screenshots.grab = grab
	var camera: Camera3D = main.get_node("Camera") as Camera3D
	var scene: Dictionary = {"root": main.get_node("Level"), "view": null}
	var poses: Dictionary = {"flight": Transform3D.IDENTITY, "wall": Transform3D(Basis.IDENTITY, Vector3(0.0, 0.0, 4.0))}
	var materials: Array[ShaderMaterial] = []
	var shots: Dictionary = check.call("draw_looks", runner, scene, camera, null, materials, poses, {})
	check.set("hide_vignettes", kept_hook)
	runner.free()
	return shots


static func _vignette(main: Node3D) -> Vignette:
	return main.get_node("Camera/%s" % AcceptanceWallView.VIGNETTE_NODE) as Vignette


func test_the_vignette_is_off_for_every_picture_and_back_afterwards() -> String:
	var main: Node3D = _scene()
	var seen: Dictionary = {}
	var at_grabs: Array[bool] = []
	var grab: Callable = func() -> Variant:
		at_grabs.append(bool(seen["hidden"]))
		return _picture()
	var shots: Dictionary = _draw(main, grab, seen)
	var quad: Vignette = _vignette(main)
	var problem: String = ""
	if shots.has("skipped") or shots.size() != 6:
		problem = "the check took %s" % [shots.keys()]
	elif at_grabs.size() != 6 or at_grabs.has(false):
		problem = "the vignette was shown while pictures were taken: %s" % [at_grabs]
	elif seen["calls"] != [[1, true], [1, false]]:
		problem = "the vignette was hidden and shown as %s, expected once each for its one quad" % [seen["calls"]]
	elif not quad.visible or not is_equal_approx(quad.get_strength(), 0.6):
		problem = "the vignette's node changed: visible %s, strength %s" % [quad.visible, quad.get_strength()]
	main.free()
	return problem


func test_the_vignette_comes_back_when_the_check_fails() -> String:
	var main: Node3D = _scene()
	var seen: Dictionary = {}
	var taken: Array[int] = [0]
	# The second picture is missing, as when the eye image has none: the check gives up there.
	var grab: Callable = func() -> Variant:
		taken[0] += 1
		return _picture() if taken[0] == 1 else "no eye image"
	var shots: Dictionary = _draw(main, grab, seen)
	var reactor: ReactorView = main.find_children("*", "ReactorView", true, false)[0] as ReactorView
	var problem: String = ""
	if not shots.has("skipped"):
		problem = "a missing picture did not stop the check: %s" % [shots.keys()]
	elif seen["calls"] != [[1, true], [1, false]] or bool(seen["hidden"]):
		problem = "after a failed draw the vignette was left %s (%s)" % ["hidden" if seen["hidden"] else "shown", seen["calls"]]
	elif not _vignette(main).visible or not is_equal_approx(_vignette(main).get_strength(), 0.6):
		problem = "the vignette's node changed"
	elif not is_equal_approx(reactor.pulse_phase, 0.37):
		problem = "the reactor's pulse was left at %s, not 0.37" % reactor.pulse_phase
	main.free()
	return problem


func test_the_parts_that_age_by_frame_time_are_held_and_put_back() -> String:
	var main: Node3D = _scene()
	var reactor: ReactorView = main.find_children("*", "ReactorView", true, false)[0] as ReactorView
	var at_rest: float = reactor.pulse_level()
	var shown_before: Dictionary[Node, bool] = {}
	for node: Node in main.find_children("*", "Node3D", true, false):
		shown_before[node] = (node as Node3D).visible
	var still: AcceptanceWallCalmStill = AcceptanceWallCalmStill.new()
	still.hold(main)
	var names: Array[String] = []
	for shown: VisualInstance3D in still.hidden:
		names.append(String(shown.name))
	names.sort()
	var problem: String = ""
	# The reactor's own flames and embers are particles too.
	for wanted: String in ["%s0" % BoltLights.MUZZLE_PREFIX, "Embers", "Pickup", "Flames"]:
		if problem == "" and not names.has(wanted):
			problem = "%s was not held: %s" % [wanted, names]
	if problem == "" and (names.has("Wall") or names.has(AcceptanceWallView.VIGNETTE_NODE)):
		problem = "held %s; the wall stays drawn and the vignette has its own hook" % [names]
	if problem == "" and (not is_zero_approx(reactor.pulse_phase) or not is_equal_approx(reactor.pulse_level(), 1.0)):
		problem = "the reactor was drawn at phase %s, not the top of its pulse" % reactor.pulse_phase
	still.release()
	if problem == "" and (not is_equal_approx(reactor.pulse_phase, 0.37) or not is_equal_approx(reactor.pulse_level(), at_rest)):
		problem = "the reactor was put back at phase %s" % reactor.pulse_phase
	if problem == "" and not still.hidden.is_empty():
		problem = "release kept %d parts" % still.hidden.size()
	for node: Node in shown_before:
		if problem == "" and (node as Node3D).visible != shown_before[node]:
			problem = "%s's node changed; only its renderer instance may" % node.name
	main.free()
	return problem


func test_a_light_the_budget_holds_dark_stays_dark_after_the_draw() -> String:
	var lamp: OmniLight3D = OmniLight3D.new()
	lamp.set_meta(LightBudgetDraw.META_DARK, true)
	var problem: String = ""
	if AcceptanceWallCalmStill.drawn(lamp):
		problem = "a lamp the budget holds dark would be shown again after the draw"
	lamp.free()
	return problem
