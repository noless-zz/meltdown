extends RefCounted

## What the pilot's own camera draws while the control room is whole (#3256, PRF-2,
## GFX-3, GFX-4, CMF-8). That each way out of the room gives the mine back on its first
## frame is held by `CoopWatchSeat.judge_view` in the watching tests.

const ALL: int = WatchPictureMask.ALL_LAYERS


static func _drawn(node: Node, camera: Camera3D) -> bool:
	return ((node as VisualInstance3D).layers & camera.cull_mask) != 0


## A rig with the pilot's things and a mine round it, all watched from as in the game.
class Scene extends RefCounted:
	var world: Node3D = Node3D.new()
	var rig: Node3D = Node3D.new()
	var camera: Camera3D = Camera3D.new()
	var room: WatchRoom = WatchRoom.new()
	var lamp: Light3D = OmniLight3D.new()
	var picture: WatchPicture = WatchPicture.new()
	var view: WatchOwnView = WatchOwnView.new()
	## By what each is, whether the pilot sees it in the whole room.
	var things: Dictionary[String, VisualInstance3D] = {}
	var wanted: Array[String] = ["a hand", "the menu", "the voice sign", "the cockpit's lamp"]

	func _init() -> void:
		world.add_child(rig)
		for node: Node in [camera, room, lamp]:
			rig.add_child(node)
		world.add_child(picture)
		things = {"a hand": _mesh(1 | HubRoom.HANDS_LAYER_BIT), "the menu": _mesh(DevMenu.LAYERS),
			"the voice sign": _mesh(VoiceSign.LAYERS), "the cockpit": _mesh(), "the headlight": Headlight.new()}
		for own: String in things:
			rig.add_child(things[own])
		var mine: Dictionary[String, VisualInstance3D] = {"a wall": _mesh(LevelView.WALLS_LAYER_BIT), "a robot": _mesh(),
			"a teammate's lamp": SpotLight3D.new()}
		for thing: String in mine:
			world.add_child(mine[thing])
			things[thing] = mine[thing]
		things["the cockpit's lamp"] = lamp
		var sight: AimReticle = AimReticle.new()
		things["a mark"] = _mesh()
		sight.add_child(things["a mark"])
		world.add_child(sight)
		WatchOwnView.keep(room)
		picture.start(world, rig, WatchCameraRoom.new(BoxUnion.new(
			[BoxBounds.new(Vector3.ONE * -40.0, Vector3.ONE * 40.0)] as Array[BoxBounds])))

	static func _mesh(layers: int = 1) -> MeshInstance3D:
		var mesh: MeshInstance3D = MeshInstance3D.new()
		mesh.layers = layers
		return mesh

	func layers() -> Array[int]:
		var found: Array[int] = []
		for thing: String in things:
			found.append(things[thing].layers)
		return found


func test_the_whole_room_leaves_the_room_the_hands_and_the_menu() -> String:
	var scene: Scene = Scene.new()
	var problem: String = ""
	scene.view.follow(scene.camera, false, scene.lamp)
	for thing: String in scene.things:
		if not _drawn(scene.things[thing], scene.camera):
			problem = "before the room is whole %s is not drawn" % thing
	scene.view.follow(scene.camera, true, scene.lamp)
	for thing: String in scene.things:
		if problem == "" and _drawn(scene.things[thing], scene.camera) != scene.wanted.has(thing):
			problem = "in the room %s is %s" % [thing, "missing" if scene.wanted.has(thing) else "drawn"]
	for part: Node in scene.room.find_children("*", "VisualInstance3D", true, false):
		if problem == "" and not _drawn(part, scene.camera):
			problem = "the room's %s is not drawn" % part.name
		if problem == "" and _drawn(part, scene.picture.camera):
			problem = "the room's %s is in the picture" % part.name
	for thing: String in ["a wall", "a robot", "a teammate's lamp"]:
		if problem == "" and not _drawn(scene.things[thing], scene.picture.camera):
			problem = "%s is gone from the picture" % thing
	scene.world.free()
	return problem


func test_all_is_as_it_was_once_the_room_goes() -> String:
	var scene: Scene = Scene.new()
	scene.camera.cull_mask = ALL & ~4  # Whatever it was, not a number of its own.
	var before: Array[int] = scene.layers()
	var problem: String = ""
	for way: String in ["fading", "released"]:
		for frame: int in 3:
			scene.view.follow(scene.camera, true, scene.lamp)
		if not scene.view.hides_mine() or scene.layers() == before:
			problem = "nothing changed for the room; the test shows nothing"
		if way == "fading":
			scene.view.follow(scene.camera, false, scene.lamp)
		else:
			scene.view.release()
		if problem == "" and (scene.view.hides_mine() or scene.camera.cull_mask != ALL & ~4 or scene.layers() != before):
			problem = "%s, the camera draws %x and the layers are %s" % [way, scene.camera.cull_mask, scene.layers()]
	scene.world.free()
	return problem


## The comfort preset can change in the open menu, which builds the cockpit and its lamp anew.
func test_a_new_cockpit_lights_the_hands_too() -> String:
	var scene: Scene = Scene.new()
	scene.view.follow(scene.camera, true, scene.lamp)
	scene.things.erase("the cockpit's lamp")
	scene.lamp.free()
	var lamp: OmniLight3D = OmniLight3D.new()
	scene.rig.add_child(lamp)
	scene.view.follow(scene.camera, true, lamp)
	var problem: String = "" if _drawn(lamp, scene.camera) else "the new lamp does not light the hands"
	scene.view.follow(scene.camera, true, null)
	if problem == "" and (_drawn(lamp, scene.camera) or not scene.view.hides_mine()):
		problem = "a cockpit without a lamp changed more than the lamp"
	scene.world.free()
	scene.view.release()  # The camera is gone; nothing to give back.
	return problem if problem != "" or not scene.view.hides_mine() else "a freed camera is still held"


## The base's room saves the camera's layers as it opens, and must save the flying ones.
func test_the_base_after_the_room_gives_back_the_mine() -> String:
	var scene: Scene = Scene.new()
	var base: HubRoom = HubRoom.new()
	scene.view.follow(scene.camera, true, scene.lamp)
	scene.view.release()
	base.show_for(scene.camera)
	var lit: bool = _drawn(scene.lamp, scene.camera)
	scene.view.release()  # At the base every frame puts the room away again.
	var held: bool = base.hides_mine()
	base.hide_room()
	var mask: int = scene.camera.cull_mask
	base.free()
	scene.world.free()
	if lit or not held:
		return "at the base the cockpit's lamp is lit: %s, and the mine hidden: %s" % [lit, held]
	return "" if mask == ALL else "after the base the camera draws layers %x" % mask
