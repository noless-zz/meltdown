extends RefCounted

## The cockpit's own lamp no longer lights the walls (#2621, PRF-1, PRF-2,
## GFX-4). The renderer lights a mesh with a light only when the light's cull
## mask holds one of the mesh's render layers, so these tests read the masks:
## the lamp misses every wall of a mine, of G2 and of the test tunnel and still
## takes every cockpit part; every other light, and the head camera, still
## takes the walls.

const G2_LEVEL: String = "res://data/levels/g2_level.json"
const MINE_SEED: int = 57
const RIG_SCENE: String = "res://xr/xr_rig.tscn"


static func _frame(preset: int) -> CockpitFrame:
	return CockpitFrame.new(CockpitSpec.for_preset(ComfortPresetFiles.load_number(preset)))


static func _lamp(frame: CockpitFrame) -> OmniLight3D:
	return frame.get_node_or_null(CockpitMaterials.LIGHT_NAME) as OmniLight3D


## Every wall and bevel of `view`.
static func _level_walls(view: LevelView) -> Array[GeometryInstance3D]:
	var walls: Array[GeometryInstance3D] = []
	for index: int in view.box_count():
		for part: MeshInstance3D in [view.walls_of(index), view.bevels_of(index)]:
			if part != null:
				walls.append(part)
	return walls


## The walls of a generated mine, of G2 and of the test tunnel, all under `world`.
static func _walls(world: Node3D) -> Dictionary[String, Array]:
	var found: Dictionary[String, Array] = {}
	for source: String in [LevelSwitch.seed_source(MINE_SEED), G2_LEVEL]:
		var place: Node3D = Node3D.new()
		world.add_child(place)
		found[source] = _level_walls(LevelSwitch.show_level(place, LevelSwitch.load_level(source)))
	var tunnel: TestTunnel = TestTunnel.new()
	world.add_child(tunnel)
	tunnel.build()
	var shell: Array[GeometryInstance3D] = []
	for child: Node in tunnel.get_node("Shell").get_children():
		shell.append(child as GeometryInstance3D)
	found["test tunnel"] = shell
	return found


## The first wall in `walls` that `mask` reaches (`wanted` false) or misses
## (`wanted` true), as a message, or "".
static func _wrong(walls: Dictionary[String, Array], mask: int, wanted: bool, who: String) -> String:
	for place: String in walls:
		if walls[place].size() < 6:
			return "%s: only %d wall pieces" % [place, walls[place].size()]
		for wall: GeometryInstance3D in walls[place]:
			if (mask & wall.layers != 0) != wanted:
				return "%s: %s %s %s (layers %d)" % [place, who, "misses" if wanted else "reaches",
					wall.name, wall.layers]
	return ""


func test_the_lamp_reaches_no_wall_on_any_preset() -> String:
	var world: Node3D = Node3D.new()
	var walls: Dictionary[String, Array] = _walls(world)
	var problem: String = ""
	for preset: int in range(1, 5):
		var frame: CockpitFrame = _frame(preset)
		var lamp: OmniLight3D = _lamp(frame)
		if problem == "":
			problem = "preset %d has no lamp" % preset if lamp == null \
				else _wrong(walls, lamp.light_cull_mask, false, "preset %d's lamp" % preset)
		frame.free()
	world.free()
	return problem


func test_the_lamp_still_reaches_every_cockpit_part_on_every_preset() -> String:
	for preset: int in range(1, 5):
		var frame: CockpitFrame = _frame(preset)
		var lamp: OmniLight3D = _lamp(frame)
		var problem: String = ""
		var lit: int = 0
		for node: Node in frame.find_children("*", "GeometryInstance3D", true, false):
			var part: GeometryInstance3D = node as GeometryInstance3D
			if part.layers == 0:
				continue  # A row the console hides this way is not drawn.
			lit += 1
			if lamp.light_cull_mask & part.layers == 0:
				problem = "preset %d: the lamp misses %s (layers %d)" % [preset, part.name, part.layers]
		for part_name: String in CockpitFrame.PARTS:
			var part: MultiMeshInstance3D = frame.part(part_name)
			if problem == "" and part != null and part.layers != 1:
				problem = "preset %d: %s moved to layers %d" % [preset, part_name, part.layers]
		frame.free()
		if problem == "" and lit < 5:
			problem = "preset %d: only %d cockpit parts" % [preset, lit]
		if problem != "":
			return problem
	return ""


func test_every_other_light_still_reaches_the_walls() -> String:
	var world: Node3D = Node3D.new()
	var walls: Dictionary[String, Array] = _walls(world)
	var headlight: Headlight = Headlight.new()
	world.add_child(headlight)
	var bolts: Node3D = Node3D.new()
	world.add_child(bolts)
	var look: Dictionary = ProjectileLook.parse_shipped(FileAccess.get_file_as_string(ProjectileLook.DEFAULT_FILE))
	var lamps: BoltLights = BoltLights.new(bolts)
	lamps.fire_muzzle(0, Vector3.ZERO, Vector3.ZERO, ProjectileWeaponLooks.look_for(look, "needle_gun"))
	var flares: FlareView = FlareView.new()
	world.add_child(flares)
	flares.show_flares([Vector3.ZERO] as Array[Vector3], [5.0] as Array[float])
	var reactor: ReactorView = ReactorView.new()
	world.add_child(reactor)
	var lights: Dictionary[String, Light3D] = {
		"the headlight": headlight,
		"a muzzle flash": lamps.muzzle(0),
		"a flare": flares.light(0),
		"the reactor": reactor.get_node(ReactorView.LIGHT_NAME) as Light3D,
	}
	for light: Node in world.find_children("Light*", "OmniLight3D", true, false):
		lights["%s/%s" % [light.get_parent().name, light.name]] = light as Light3D
	var problem: String = ""
	for who: String in lights:
		if problem == "":
			problem = "%s was not made" % who if lights[who] == null \
				else _wrong(walls, lights[who].light_cull_mask, true, who)
	if problem == "":
		problem = _wrong(walls, headlight.shadow_caster_mask, true, "the headlight's shadow")
	world.free()
	return problem


func test_the_head_camera_still_draws_the_walls() -> String:
	var world: Node3D = Node3D.new()
	var walls: Dictionary[String, Array] = _walls(world)
	var rig: Node = (load(RIG_SCENE) as PackedScene).instantiate()
	var camera: Camera3D = rig.get_node("Camera") as Camera3D
	var problem: String = _wrong(walls, camera.cull_mask, true, "the head camera")
	rig.free()
	world.free()
	return problem


## What the mask is for: a wall piece the lamp touches does not pay for it, and
## still pays for another light in the same place.
func test_a_wall_at_the_glass_does_not_pay_for_the_lamp() -> String:
	var view: LevelView = LevelView.new()
	view.build(BoxUnion.new([BoxBounds.new(Vector3(-2, -2, -20), Vector3(2, 2, 0.3))] as Array[BoxBounds]))
	var frame: CockpitFrame = _frame(1)
	var lamp: OmniLight3D = _lamp(frame)
	var touching: bool = LightReach.touches(LightReach.range_box(lamp), LightReach.piece_box(view.walls_of(0)))
	var with_lamp: PackedInt32Array = LightReach.lights_per_piece(view, [lamp] as Array[Light3D])
	lamp.light_cull_mask = 0xFFFFFFFF
	var unmasked: PackedInt32Array = LightReach.lights_per_piece(view, [lamp] as Array[Light3D])
	frame.free()
	view.free()
	if not touching:
		return "the lamp's range box misses the wall, so this proves nothing"
	if with_lamp != PackedInt32Array([0]) or unmasked != PackedInt32Array([1]):
		return "counted %s with the lamp's mask and %s without, want [0] and [1]" % [with_lamp, unmasked]
	return ""
