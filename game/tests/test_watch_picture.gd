extends RefCounted

## The picture of a watched teammate (#3196, MP-10, PRF-2): when it is drawn, what
## is kept out of it, and which ship and lights are in it. What the mine shows
## for it is in `test_watch_picture_mine.gd`.

const TICK: float = 1.0 / 90.0
const BEHIND: String = WatchCameraLook.BEHIND
const SEAT: String = WatchCameraLook.SEAT
const AHEAD: String = WatchCameraLook.AHEAD
const ONCE: SubViewport.UpdateMode = SubViewport.UPDATE_ONCE
const OFF: SubViewport.UpdateMode = SubViewport.UPDATE_DISABLED


static func _room(half: float = 40.0) -> WatchCameraRoom:
	return WatchCameraRoom.new(BoxUnion.new([BoxBounds.new(Vector3.ONE * -half, Vector3.ONE * half)] as Array[BoxBounds]))


## A world with the pilot's rig and the marks of their flying; the caller frees it.
static func _world() -> Node3D:
	var world: Node3D = Node3D.new()
	var rig: Node3D = Node3D.new()
	rig.name = "XRRig"
	world.add_child(rig)
	var panel: MeshInstance3D = MeshInstance3D.new()
	panel.name = "Panel"
	rig.add_child(panel)
	var lamp: Headlight = Headlight.new()
	rig.add_child(lamp)
	for mark: Node3D in [RobotBrackets.new(), PickupBrackets.new(), SalvageRing.new(), AimReticle.new(),
			SecondarySight.new()] as Array[Node3D]:
		world.add_child(mark)
	_drop(world, 1)
	return world


## Has `parts` parts floating in the mine, each with its ring; returns the last ring.
static func _drop(world: Node3D, parts: int) -> MeshInstance3D:
	var items: Array[SalvageItem] = []
	for index: int in parts:
		items.append(SalvageItem.new("pulse_cannon", Vector3(float(index), 0.0, -5.0)))
	var rings: SalvageRing = world.get_node(SalvageRing.NODE_NAME) as SalvageRing
	rings.show_rings(items, items, 1.0, ShipState.new(), SalvageRules.new())
	return rings.node(rings.node_count() - 1)


static func _ship(world: Node3D) -> ShipModel:
	var look: ShipLook = ShipLook.load_file()
	var ship: ShipModel = ShipModel.create(look)
	ship.add_child(CrewMarks.create(look))
	world.add_child(ship)
	return ship


static func _picture(world: Node3D, every: int = 1, room: WatchCameraRoom = null) -> WatchPicture:
	var look: Dictionary = WatchPictureLook.FALLBACK.duplicate()
	look["every_frames"] = every
	var picture: WatchPicture = WatchPicture.new(look)
	world.add_child(picture)
	picture.start(world, world.get_node("XRRig"), room if room != null else _room())
	return picture


static func _drawn(node: VisualInstance3D, picture: WatchPicture) -> bool:
	return (node.layers & picture.camera.cull_mask) != 0


## The nodes under `root` the picture's camera draws, lights counted apart.
static func _seen(root: Node, picture: WatchPicture, lights: bool) -> int:
	var count: int = 0
	for node: Node in root.find_children("*", "VisualInstance3D", true, false):
		if node is Light3D == lights and _drawn(node as VisualInstance3D, picture):
			count += 1
	return count


func test_nothing_is_drawn_unless_somebody_is_watched() -> String:
	var world: Node3D = _world()
	var picture: WatchPicture = WatchPicture.new()
	world.add_child(picture)
	var problem: String = ""
	picture.follow(1, Transform3D.IDENTITY, BEHIND, TICK)
	if picture.viewport.render_target_update_mode != OFF or picture.texture() != null or WatchEye.watching() != null:
		problem = "a picture never started draws"
	picture.start(world, world.get_node("XRRig"), _room())
	picture.follow(1, Transform3D.IDENTITY, BEHIND, TICK, null, 10)
	if problem == "" and (picture.viewport.render_target_update_mode != ONCE or WatchEye.watching() != picture.camera):
		problem = "a started picture does not draw"
	if problem == "" and picture.texture(10) != null:
		problem = "the screen gets a picture not yet drawn"
	if problem == "" and picture.texture(11) == null:
		problem = "the screen gets no picture a frame later"
	picture.stop()
	if problem == "" and (picture.viewport.render_target_update_mode != OFF or picture.texture(12) != null \
			or WatchEye.watching() != null or picture.camera.current):
		problem = "a stopped picture still draws"
	world.free()
	return problem


func test_a_freed_picture_lets_go_of_the_mine() -> String:
	var world: Node3D = _world()
	var picture: WatchPicture = _picture(world)
	var panel: VisualInstance3D = world.get_node("XRRig/Panel") as VisualInstance3D
	picture.free()
	var problem: String = ""
	if WatchEye.watching() != null:
		problem = "the freed camera is still the eye"
	elif panel.layers != 1:
		problem = "the pilot's panel stays on layers %d" % panel.layers
	world.free()
	return problem


func test_it_is_drawn_as_often_as_the_data_says_and_at_once_for_another_view() -> String:
	for every: int in [1, 2, 3]:
		var world: Node3D = _world()
		var picture: WatchPicture = _picture(world, every)
		var asked: Array[bool] = []
		for frame: int in 7:
			var before: int = picture.pictures
			picture.follow(1, Transform3D.IDENTITY, BEHIND, TICK, null, frame)
			asked.append(picture.pictures > before)
		var after: int = picture.pictures
		picture.follow(1, Transform3D.IDENTITY, SEAT, TICK, null, 8)
		var at_once: bool = picture.pictures == after + 1
		world.free()
		for frame: int in asked.size():
			if asked[frame] != (frame % every == 0):
				return "every %d: frames drawn are %s" % [every, asked]
		if not at_once:
			return "every %d: another view waits" % every
	return ""


func test_between_two_pictures_the_screen_keeps_the_last_one() -> String:
	for every: int in [2, 3]:
		var world: Node3D = _world()
		var picture: WatchPicture = _picture(world, every)
		var problem: String = ""
		var shown: Texture2D = null
		for frame: int in 8:
			picture.follow(1, Transform3D.IDENTITY, BEHIND, TICK, null, frame)
			var due: bool = frame % every == 0
			# Asked for again, the picture would be cleared and drawn; nothing else touches it.
			if problem == "" and picture.viewport.render_target_update_mode != (ONCE if due else OFF):
				problem = "every %d: frame %d is %s" % [every, frame, "not drawn" if due else "drawn"]
			if problem == "" and frame > 0 and picture.texture(frame) == null:
				problem = "every %d: the screen is without a picture in frame %d" % [every, frame]
			if problem == "" and frame > 1 and picture.texture(frame) != shown:
				problem = "every %d: the screen gets another texture in frame %d" % [every, frame]
			shown = picture.texture(frame)
			picture.viewport.render_target_update_mode = OFF  # As the engine leaves it once drawn.
		world.free()
		if problem != "":
			return problem
	return ""


func test_the_picture_has_the_size_of_the_data_and_the_pose_of_the_camera() -> String:
	var world: Node3D = _world()
	world.position = Vector3(0.0, 100.0, 0.0)
	var picture: WatchPicture = _picture(world)
	var pose: Transform3D = Transform3D(Basis.from_euler(Vector3(0.3, 1.0, 0.0)), Vector3(4.0, 2.0, 1.0))
	picture.follow(1, pose, BEHIND, TICK)
	var wanted: Transform3D = world.transform * WatchCamera.new().follow(_room(), 1, pose, BEHIND, TICK)
	var problem: String = ""
	if picture.viewport.size != Vector2i(1024, 576):
		problem = "size %s" % picture.viewport.size
	elif not picture.camera.transform.is_equal_approx(wanted):
		problem = "the camera is at %s, not %s" % [picture.camera.transform, wanted]
	world.free()
	return problem


func test_the_pilots_own_things_are_out_of_the_picture_and_come_back() -> String:
	var world: Node3D = _world()
	var before: Dictionary = {}
	for node: Node in world.find_children("*", "VisualInstance3D", true, false):
		before[node] = (node as VisualInstance3D).layers
	var picture: WatchPicture = _picture(world)
	picture.follow(1, Transform3D.IDENTITY, BEHIND, TICK)
	var problem: String = ""
	if before.size() < 6:
		problem = "only %d things of the pilot's to look at" % before.size()
	for node: VisualInstance3D in before:
		if problem == "" and _drawn(node, picture):
			problem = "%s is in the picture" % node.name
		if problem == "" and (node.layers & 0xFFFFF) == 0:
			problem = "%s is gone from the pilot's own view too" % node.name
	picture.stop()
	for node: VisualInstance3D in before:
		if problem == "" and node.layers != before[node]:
			problem = "%s has layers %d after, %d before" % [node.name, node.layers, before[node]]
	world.free()
	return problem


func test_what_comes_later_or_sets_its_own_layer_goes_out_too() -> String:
	var world: Node3D = _world()
	var picture: WatchPicture = _picture(world)
	var late: Label3D = Label3D.new()
	world.get_node("XRRig").add_child(late)
	picture._on_node_added(late)  # Outside a tree nothing tells it.
	var other: MeshInstance3D = MeshInstance3D.new()
	world.add_child(other)
	picture._on_node_added(other)
	var panel: VisualInstance3D = world.get_node("XRRig/Panel") as VisualInstance3D
	panel.layers = 1
	picture.follow(1, Transform3D.IDENTITY, BEHIND, TICK)
	var problem: String = ""
	if _drawn(late, picture):
		problem = "a sign hung on the rig later is in the picture"
	elif not _drawn(other, picture):
		problem = "a thing of the mine is kept out"
	elif _drawn(panel, picture):
		problem = "a panel that set its own layer stays in the picture"
	picture.stop()
	if problem == "" and late.layers != 1:
		problem = "the late sign has layers %d after" % late.layers
	world.free()
	return problem


func test_a_pickup_ring_is_out_of_the_picture_before_and_after_it_starts() -> String:
	var world: Node3D = _world()
	var first: MeshInstance3D = _drop(world, 1)
	var picture: WatchPicture = _picture(world)
	var second: MeshInstance3D = _drop(world, 2)
	picture._on_node_added(second)  # Outside a tree nothing tells it.
	picture.follow(1, Transform3D.IDENTITY, BEHIND, TICK)
	var problem: String = ""
	if _drawn(first, picture) or _drawn(second, picture):
		problem = "the ring from before the watching, or the one of a part dropped since, is in the picture"
	picture.stop()
	if problem == "" and (first == second or first.layers != 1 or second.layers != 1):
		problem = "the rings have layers %d and %d after" % [first.layers, second.layers]
	world.free()
	return problem


func test_a_mask_over_many_nodes_comes_round_to_each() -> String:
	var root: Node3D = Node3D.new()
	for index: int in WatchPictureMask.HELD_AT_ONCE * 3:
		root.add_child(MeshInstance3D.new())
	var mask: WatchPictureMask = WatchPictureMask.new()
	mask.take(root)
	for node: Node in root.get_children():
		(node as VisualInstance3D).layers = 1
	root.get_child(5).free()
	for call_index: int in 3:
		mask.hold()
	var left: int = 0
	for node: Node in root.get_children():
		left += 1 if (node as VisualInstance3D).layers == 1 else 0
	mask.release()
	root.free()
	return "" if left == 0 else "%d nodes are still in the picture" % left


func test_the_ship_is_in_the_outside_views_and_its_headlight_in_all() -> String:
	var world: Node3D = _world()
	var ship: ShipModel = _ship(world)
	var parts: int = _parts(ship)
	var picture: WatchPicture = _picture(world)
	var problem: String = ""
	for view: String in [BEHIND, SEAT, AHEAD, SEAT, BEHIND]:
		picture.follow(1, Transform3D.IDENTITY, view, TICK, ship)
		var seen: int = _seen(ship, picture, false)
		if problem == "" and seen != (0 if view == SEAT else parts):
			problem = "%d of %d parts of the ship in the view %s" % [seen, parts, view]
		if problem == "" and _seen(ship, picture, true) != 1:
			problem = "no headlight in the view %s" % view
	picture.follow(1, Transform3D.IDENTITY, SEAT, TICK, ship)
	picture.stop()
	if problem == "" and _parts(ship) != parts:
		problem = "the ship is not whole after the watching"
	world.free()
	return problem


func test_a_ship_the_camera_was_pushed_into_is_not_drawn() -> String:
	var world: Node3D = _world()
	var ship: ShipModel = _ship(world)
	var picture: WatchPicture = _picture(world, 1, _room(1.2))
	picture.follow(1, Transform3D.IDENTITY, BEHIND, TICK, ship)
	var near: float = picture.distance()
	var seen: int = _seen(ship, picture, false)
	world.free()
	return "" if near < 1.5 and seen == 0 else "at %.2f m %d parts are drawn" % [near, seen]


func test_the_watched_headlight_is_lit_among_nearer_lights() -> String:
	var world: Node3D = _world()
	var ship: ShipModel = _ship(world)
	var crew: CrewMarks = ship.get_node(CrewMarks.NODE_NAME) as CrewMarks
	var budget: LightBudget = LightBudget.new()
	var lights: Array[Light3D] = [crew.headlight()]
	var picture: WatchPicture = _picture(world)
	picture.follow(1, Transform3D.IDENTITY, BEHIND, TICK, ship)
	for index: int in budget.slots() + 3:
		var lamp: OmniLight3D = OmniLight3D.new()
		lamp.position = picture.camera.position + Vector3(0.1 * index, 0.0, 0.0)
		world.add_child(lamp)
		LightBudget.want(lamp, 1.0)
		lights.append(lamp)
	crew.show_crew(true, Vector3.FORWARD, false)
	budget.step(lights, TICK, picture.camera.position)
	var level: float = LightBudget.level_of(crew.headlight())
	var lit: int = 0
	for light: Light3D in lights:
		lit += 1 if LightBudget.level_of(light) > 0.0 else 0
	var slots: int = budget.slots()
	budget.free()
	world.free()
	if level != 1.0:
		return "the watched headlight is at %s on the first frame" % level
	return "" if lit == slots else "%d lights lit, %d allowed" % [lit, slots]


static func _parts(ship: ShipModel) -> int:
	var count: int = 0
	for node: Node in ship.find_children("*", "VisualInstance3D", true, false):
		if not node is Light3D and (node as VisualInstance3D).layers == 1:
			count += 1
	return count
