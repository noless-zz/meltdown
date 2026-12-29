extends RefCounted

## What a pilot who watches a teammate hears (#3200, AUD-1, MP-2): the mine from the
## watched ship, turned as the picture is, and quieter by the number in the data. With
## the scene's sounds and a picture, and no game; `test_coop_watch_ears.gd` flies one.

const TICK: float = 1.0 / 90.0
const TUNNEL: Vector3 = Vector3(0.0, 0.0, -10.0)
const ROOM: Vector3 = Vector3(0.0, 0.0, -40.0)


## The scene's sounds, the pilot's head and a picture to watch.
class Scene extends RefCounted:
	var world: Node3D = Node3D.new()
	var camera: Camera3D = Camera3D.new()
	var sound: CombatSound = CombatSound.new()
	var picture: WatchPicture = WatchPicture.new()

	func _init() -> void:
		var rig: Node3D = Node3D.new()
		rig.name = "XRRig"
		camera.name = "Camera"
		rig.add_child(camera)
		HeadListener.attach_to(camera)
		world.add_child(rig)
		world.add_child(picture)
		sound.attach(world)

	func watch(ship: int, pose: Transform3D, view: String) -> void:
		if not picture.is_watching():
			picture.start(world, world.get_node("XRRig"), WatchCameraRoom.new(BoxUnion.new(
				[BoxBounds.new(Vector3.ONE * -90.0, Vector3.ONE * 90.0)] as Array[BoxBounds])))
		picture.follow(ship, pose, view, TICK)
		sound.place_ears()

	func ears() -> HeadListener:
		return HeadListener.on(camera)

	func at_home() -> bool:
		return not ears().top_level and ears().transform == Transform3D.IDENTITY and mine_db() == 0.0 \
			and sound.music.room_tones.quieter_db == 0.0

	func mine_db() -> float:
		return AudioServer.get_bus_volume_db(AudioServer.get_bus_index(RoomReverb.MINE_BUS))


## A robot 1.5 m to the right of `at`.
static func _robot(id: String, at: Vector3) -> RobotSpawn:
	var def: RobotDef = RobotDef.new()
	def.id = id
	return RobotSpawn.new(def, Vector3i(((at + Vector3(1.5, 0.0, 0.0)) * 1000.0).round()))


static func _nearest(scene: Scene) -> String:
	var mix: Array[RobotVoiceMix] = scene.sound.robot_voices.last_mix
	return mix[0].type_id if not mix.is_empty() else ""


static func _in_scene(judge: Callable) -> String:
	var scene: Scene = Scene.new()
	var problem: String = judge.call(scene)
	scene.world.free()
	RoomReverb.quieten_mine(0.0)
	return problem


func test_the_ears_are_at_the_ship_and_turn_with_the_picture() -> String:
	return _in_scene(func(scene: Scene) -> String:
		var pose: Transform3D = Transform3D(Basis(Vector3.UP, 0.7), Vector3(5.0, 2.0, -30.0))
		scene.world.transform = Transform3D(Basis.IDENTITY, Vector3(100.0, 0.0, 0.0))
		for view: String in WatchCameraLook.VIEWS:
			scene.watch(1, pose, view)
			scene.camera.transform = Transform3D(Basis(Vector3.UP, 1.5), Vector3.ONE)  # The pilot looks round the room.
			scene.sound.place_ears()
			var ears: Transform3D = scene.ears().transform
			if not scene.ears().top_level or not ears.origin.is_equal_approx(pose.origin + Vector3(100.0, 0.0, 0.0)):
				return "from %s the ears are at %s" % [view, ears.origin]
			if not ears.basis.is_equal_approx(scene.picture.camera.transform.basis):
				return "from %s left and right are not the picture's" % view
			# A robot on the ship's right is on the right of the picture, or on its left seen from ahead.
			var side: float = (ears.affine_inverse() * (scene.world.transform * pose * Vector3(10.0, 0.0, 0.0))).x
			if (side > 0.0) != (view != WatchCameraLook.AHEAD):
				return "from %s a robot on the ship's right is heard at %.1f" % [view, side]
		return "")


func test_the_mine_is_quieter_by_the_number_in_the_data_and_the_menu_is_not() -> String:
	return _in_scene(func(scene: Scene) -> String:
		var quieter: float = WatchRules.load_file()["mine_quieter_db"]
		if quieter <= 0.0 or not scene.at_home():
			return "before the watching the mine plays at %.1f dB" % scene.mine_db()
		scene.watch(1, Transform3D.IDENTITY, WatchCameraLook.BEHIND)
		if not is_equal_approx(scene.mine_db(), -quieter) or scene.sound.music.room_tones.quieter_db != quieter:
			return "watching, the mine plays at %.1f dB" % scene.mine_db()
		if AudioServer.get_bus_volume_db(AudioServer.get_bus_index(RoomReverb.BUS)) != 0.0:
			return "the menu's bus was turned down too"
		scene.picture.stop()
		scene.sound.place_ears()
		return "" if scene.at_home() else "after the watching the mine plays at %.1f dB" % scene.mine_db())


func test_a_picture_that_is_freed_gives_the_ears_back() -> String:
	return _in_scene(func(scene: Scene) -> String:
		scene.watch(1, Transform3D.IDENTITY, WatchCameraLook.BEHIND)
		scene.picture.free()
		scene.sound.place_ears()
		return "" if scene.at_home() and WatchEye.heard_ship() < 0 else "the ears stayed at the ship")


func test_the_ears_wait_for_a_ship_to_be_followed() -> String:
	return _in_scene(func(scene: Scene) -> String:
		WatchEye.hear_from(1, Vector3.ONE, Transform3D.IDENTITY)
		scene.sound.place_ears()
		if not scene.at_home():
			return "a ship is heard from while nobody watches"
		scene.watch(1, Transform3D.IDENTITY, WatchCameraLook.BEHIND)
		scene.picture.start(scene.world, null, scene.picture._room)
		scene.sound.place_ears()
		return "" if scene.at_home() else "a new picture is heard from the last one's ship")


func test_robots_and_the_rooms_echo_are_the_watched_ships() -> String:
	return _in_scene(func(scene: Scene) -> String:
		var walls: BoxUnion = BoxUnion.new([BoxBounds.new(Vector3(-2, -2, -20), Vector3(2, 2, 0)),
			BoxBounds.new(Vector3(-20, -20, -60), Vector3(20, 20, -20))] as Array[BoxBounds])
		var session: LocalSession = LocalSession.new(3200, null, null, null, [_robot("drone", TUNNEL), _robot("hauler", ROOM)])
		session.sim.set_walls(walls)
		session.sim.ships[0].position = TUNNEL
		session.advance(ShipState.TICK_DT)
		var reverb: RoomReverb = scene.sound.room_reverb
		var tunnel: ReverbSetting = reverb.table.setting_at(walls, TUNNEL)
		var room: ReverbSetting = reverb.table.setting_at(walls, ROOM)
		if tunnel.same_as(room):
			return "the two places sound the same, so this tests nothing"
		scene.sound.feed(session)
		if not is_equal_approx(reverb.effect.room_size, tunnel.room_size):
			return "in flight the echo is not the own ship's"
		if _nearest(scene) != "drone":
			return "in flight the nearest robot heard is \"%s\"" % _nearest(scene)
		scene.watch(1, Transform3D(Basis.IDENTITY, ROOM), WatchCameraLook.BEHIND)
		session.advance(0.0)  # A frame between two ticks.
		scene.sound.feed(session)
		if not is_equal_approx(reverb.effect.room_size, room.room_size):
			return "the echo is %.2f, not the watched ship's room's %.2f" % [reverb.effect.room_size, room.room_size]
		if _nearest(scene) != "hauler":
			return "from the watched ship the nearest robot heard is \"%s\"" % _nearest(scene)
		scene.sound.music.update(session, false, 0.1)
		if scene.sound.music.room_tones.mix.bed != scene.sound.music.room_tones.table.space_at(walls, ROOM):
			return "the room tone is \"%s\"" % scene.sound.music.room_tones.mix.bed
		scene.picture.stop()
		scene.sound.place_ears()
		session.advance(0.0)
		scene.sound.feed(session)
		return "" if is_equal_approx(reverb.effect.room_size, tunnel.room_size) else "the echo stayed with the watched ship")


## Near as the ears are, distance would make it louder than the pilot's own.
func test_the_watched_ships_engine_is_as_loud_as_an_own_one_before_the_mine_is_quieter() -> String:
	return _in_scene(func(scene: Scene) -> String:
		var engines: OtherEngines = scene.sound.music.other_engines
		var ships: Array[ShipState] = [ShipState.new(), ShipState.new()]
		var hear: Callable = func() -> Array:
			engines.follow(ships, ships, [0, 2] as Array[int], 1.0, [] as Array[SimEvent], true, TICK)
			return engines.engines().map(func(engine: EngineSound) -> bool:
				return ["idle", "thrust", "burst"].all(func(which: String) -> bool:
					return engine.player(which).attenuation_model == AudioStreamPlayer3D.ATTENUATION_DISABLED))
		var got: Array = [hear.call()]
		for ship: int in [2, 0]:
			scene.watch(ship, Transform3D.IDENTITY, WatchCameraLook.BEHIND)
			got.append(hear.call())
		scene.picture.stop()
		got.append(hear.call())
		var want: Array = [[false, false], [false, true], [true, false], [false, false]]
		return "" if got == want else "heard as from the seat: %s" % [got])
