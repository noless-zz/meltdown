extends RefCounted

## The rooms between flights in a skin pack (#2659, part of #1945; SKN-1, SKN-2,
## SKN-6, PRF-7): the dig's and the dock's hangar and the end screens' room wear
## the home base's wall and floor pictures, live, and give them back; `default`
## and a pack without those pictures leave every material as built; lamps, signs,
## gauges and banners never change; the picture reads upright and unmirrored from
## the pilot's seat; and a pack costs no draw call and no load. Every test that
## applies a pack puts `default` back.

const FIXTURES: String = "res://tests/fixtures/skins"
## What each scene's pieces wear, by kind; every other piece keeps its own.
const WORN: Dictionary[String, String] = {
	"Floor": Skins.BASE_FLOOR_TARGET, "Pool": Skins.BASE_FLOOR_TARGET, "Roof": Skins.BASE_WALLS_TARGET,
	"Side": Skins.BASE_WALLS_TARGET, "Front": Skins.BASE_WALLS_TARGET, "Back": Skins.BASE_WALLS_TARGET,
}
## How many boxes each scene must dress: floor, roof, two sides and four round
## the port; and back, two sides, pool and two floor strips (no roof is built);
## and the control room's floor, roof and four walls (#3197).
const DRESSED: Dictionary[String, int] = {"dig": 8, "dock": 8, "end": 6, "watch": 6}


func _scenes() -> Dictionary[String, Node3D]:
	return {"dig": DigScene.new(), "dock": DockScene.new(), "end": EndScreenScene.new(), "watch": WatchRoom.new()}


## Plays a frame of `scene` at full opacity, as its owner does.
func _frame(scene: Node3D) -> void:
	if scene is DigScene:
		(scene as DigScene).show_frame()
	elif scene is DockScene:
		(scene as DockScene).show_at(1.0)
	elif scene is WatchRoom:
		(scene as WatchRoom).show_room(null, WatchRoomState.new(), 1.0)
	else:
		(scene as EndScreenScene).show_scene(EndScreenScene.BANNER_WON, 1.0)


func _free_all(scenes: Dictionary[String, Node3D]) -> void:
	for id: String in scenes:
		scenes[id].free()
	Skins.apply(Skins.DEFAULT_ID)


func _drawn(scene: Node3D) -> Array[Node]:
	return scene.find_children("*", "GeometryInstance3D", true, false)


## A piece's kind: its name without the number a scene or a name clash adds.
func _kind(piece: Node) -> String:
	var kind: String = DigSceneHangar.kind_of(piece)
	return kind if kind != "" else String(piece.name).rstrip("0123456789")


## Everything that decides how `node` is drawn, as it was at that moment.
func _look(node: Node) -> Array:
	if node is Label3D:
		var label: Label3D = node as Label3D
		return [label.text, label.modulate, label.visible, label.sorting_offset]
	var box: MeshInstance3D = node as MeshInstance3D
	var plain: StandardMaterial3D = box.material_override as StandardMaterial3D
	return [box.mesh, plain, plain.albedo_color if plain != null else Color(), box.visible,
		plain.albedo_texture if plain != null else null, box.sorting_offset]


func _looks(scene: Node3D) -> Dictionary:
	var looks: Dictionary = {}
	for node: Node in _drawn(scene):
		looks[node] = _look(node)
	return looks


func test_a_pack_dresses_walls_floor_and_roof_and_default_takes_it_off() -> String:
	Skins.apply(Skins.DEFAULT_ID)
	var scenes: Dictionary[String, Node3D] = _scenes()
	var before: Dictionary = {}
	for id: String in scenes:
		_frame(scenes[id])
		before[id] = _looks(scenes[id])
	var problem: String = Skins.apply("swap", FIXTURES)
	for id: String in scenes:
		_frame(scenes[id])
		if problem == "":
			problem = _dressed_problem(id, scenes[id], before[id])
	Skins.apply(Skins.DEFAULT_ID)
	for id: String in scenes:
		_frame(scenes[id])
		if problem == "" and _looks(scenes[id]) != before[id]:
			problem = "default did not give the %s scene its look back" % id
	_free_all(scenes)
	return problem


func _dressed_problem(id: String, scene: Node3D, before: Dictionary) -> String:
	var count: int = 0
	for node: Node in _drawn(scene):
		var kind: String = _kind(node)
		# The dig's level marks and the dock's own pieces have other names.
		if not WORN.has(kind):
			if _look(node) != before[node]:
				return "the pack changed the %s scene's %s" % [id, kind]
			continue
		var material: ShaderMaterial = (node as MeshInstance3D).material_override as ShaderMaterial
		if material == null or material.shader != DigSceneSkin.SHADER:
			return "the %s scene's %s is not dressed" % [id, kind]
		count += 1
		for picture: String in DigSceneSkin.KINDS:
			# The very texture the base draws with: nothing loaded, no memory added.
			var wanted: Texture2D = Skins.texture("%s.%s" % [WORN[kind], picture])
			if wanted == null or material.get_shader_parameter("skin_%s" % picture) != wanted:
				return "the %s scene's %s does not wear %s.%s" % [id, kind, WORN[kind], picture]
	return "" if count == DRESSED[id] else "the %s scene dresses %d boxes, expected %d" % [id, count, DRESSED[id]]


## What the test above cannot see, as it compares with an earlier frame of the
## same code: without a base picture each box is drawn with a plain material in
## the colour its look file gives it, never with the pack's shader.
func test_without_base_pictures_every_box_is_plain_in_its_own_colour() -> String:
	Skins.apply(Skins.DEFAULT_ID)
	var scenes: Dictionary[String, Node3D] = _scenes()
	var problem: String = ""
	# `swap` between them, so a box that was dressed is seen taking it off.
	for pack: String in [Skins.DEFAULT_ID, "tint", "swap", Skins.DEFAULT_ID, "swap", "tint"]:
		var failed: String = Skins.apply(pack, FIXTURES)
		if problem == "":
			problem = failed
		for id: String in scenes:
			_frame(scenes[id])
			if problem == "" and pack != "swap":
				problem = _plain_problem(id, scenes[id], pack)
	_free_all(scenes)
	return problem


func _plain_problem(id: String, scene: Node3D, pack: String) -> String:
	var look: Dictionary = EndScreenSceneLook.load_file() if id == "end" else DigScene.load_file()
	if id == "watch":
		look = WatchRoomLook.load_file()
	var count: int = 0
	for node: Node in _drawn(scene):
		var kind: String = _kind(node)
		if not WORN.has(kind):
			continue
		count += 1
		var key: String = "wall_color"
		if id == "end" and WORN[kind] == Skins.BASE_FLOOR_TARGET:
			key = "pool_color" if kind == "Pool" else "floor_color"
		if id == "watch":
			key = {"Floor": "floor_color", "Roof": "roof_color", "Back": "end_wall_color", "Side": "wall_color"}[kind]
		var plain: StandardMaterial3D = _material_of(node) as StandardMaterial3D
		if plain == null:
			return "under %s the %s scene's %s is not drawn with its plain material" % [pack, id, kind]
		if not plain.albedo_color.is_equal_approx(look[key]) or plain.albedo_texture != null:
			return "under %s the %s scene's %s is not its own %s" % [pack, id, kind, key]
	return "" if count == DRESSED[id] else "the %s scene has %d boxes to check, expected %d" % [id, count, DRESSED[id]]


## `tint` gives the base only colour values: the rooms keep their own look.
func test_a_pack_without_base_pictures_changes_nothing() -> String:
	Skins.apply(Skins.DEFAULT_ID)
	var scenes: Dictionary[String, Node3D] = _scenes()
	var problem: String = ""
	for id: String in scenes:
		_frame(scenes[id])
		var before: Dictionary = _looks(scenes[id])
		Skins.apply("tint", FIXTURES)
		_frame(scenes[id])
		if problem == "" and _looks(scenes[id]) != before:
			problem = "a pack without base pictures changed the %s scene" % id
		Skins.apply(Skins.DEFAULT_ID)
	_free_all(scenes)
	return problem


func test_a_pack_costs_no_draw_call_and_makes_nothing_while_playing() -> String:
	Skins.apply(Skins.DEFAULT_ID)
	var scenes: Dictionary[String, Node3D] = _scenes()
	var calls: Dictionary[String, int] = {}
	for id: String in scenes:
		_frame(scenes[id])
		calls[id] = ExitIrisHangar.draw_calls([scenes[id]])
	var problem: String = Skins.apply("swap", FIXTURES)
	for id: String in scenes:
		_frame(scenes[id])
		var first: Array = _drawn(scenes[id]).map(_material_of)
		_frame(scenes[id])
		if problem == "" and ExitIrisHangar.draw_calls([scenes[id]]) != calls[id]:
			problem = "the %s scene draws %d calls in a pack, %d without" % [
				id, ExitIrisHangar.draw_calls([scenes[id]]), calls[id]]
		elif problem == "" and _drawn(scenes[id]).map(_material_of) != first:
			problem = "the %s scene makes materials while it plays" % id
		for material: Variant in first:
			if problem == "" and material is ShaderMaterial and (material as ShaderMaterial).next_pass != null:
				problem = "the %s scene draws a wall twice" % id
	_free_all(scenes)
	return problem


func _material_of(node: Node) -> Material:
	return (node as GeometryInstance3D).material_override


## The dressed walls fade with the scene and sort with it.
func test_the_dressed_walls_follow_the_scenes_fade() -> String:
	var problem: String = Skins.apply("swap", FIXTURES)
	var dock: DockScene = DockScene.new()
	var end: EndScreenScene = EndScreenScene.new()
	dock.show_at(0.4)
	end.show_scene(EndScreenScene.BANNER_LOST, 0.4)
	var watch: WatchRoom = WatchRoom.new()
	watch.show_room(null, WatchRoomState.new(), 0.4)
	for scene: Node3D in [dock, end, watch]:
		for node: Node in _drawn(scene):
			var material: ShaderMaterial = _material_of(node) as ShaderMaterial
			if material == null or problem != "":
				continue
			if not is_equal_approx(float(material.get_shader_parameter("opacity")), 0.4):
				problem = "%s stands at opacity %s" % [node.name, material.get_shader_parameter("opacity")]
			elif material.render_priority != Material.RENDER_PRIORITY_MAX:
				problem = "%s is drawn at another priority than the scene" % node.name
	dock.free()
	end.free()
	watch.free()
	Skins.apply(Skins.DEFAULT_ID)
	return problem


## Right and up as the pilot sees each face, who looks along -Z from inside: on
## the floor up is ahead, and on the roof ahead of him up is back towards him.
func test_the_picture_reads_upright_from_the_pilots_seat() -> String:
	var faces: Dictionary[String, Array] = {
		"wall ahead": [Vector3.BACK, Vector3.RIGHT, Vector3.UP],
		"right wall": [Vector3.LEFT, Vector3.BACK, Vector3.UP],
		"left wall": [Vector3.RIGHT, Vector3.FORWARD, Vector3.UP],
		"floor": [Vector3.UP, Vector3.RIGHT, Vector3.FORWARD],
		"roof": [Vector3.DOWN, Vector3.RIGHT, Vector3.BACK],
	}
	for face: String in faces:
		var normal: Vector3 = faces[face][0]
		var at: Vector3 = Vector3(0.3, -0.2, 0.7)
		var from: Vector2 = DigSceneSkin.uv(at, normal)
		var along: Vector2 = DigSceneSkin.uv(at + (faces[face][1] as Vector3), normal) - from
		var upward: Vector2 = DigSceneSkin.uv(at + (faces[face][2] as Vector3), normal) - from
		if not along.is_equal_approx(Vector2(1.0, 0.0)):
			return "on the %s the picture runs %s to the pilot's right" % [face, along]
		if not upward.is_equal_approx(Vector2(0.0, -1.0)):
			return "on the %s the picture runs %s upward" % [face, upward]
	return ""


## The shader holds the rule `uv` checks, and each box is laid from its room's
## middle, so the boxes of one wall show one unbroken picture.
func test_the_shader_lays_it_by_the_same_rule_from_the_rooms_middle() -> String:
	var code: String = DigSceneSkin.SHADER.code
	for part: String in ["#include \"%s\"" % SkinFaceUV.SHADER_INCLUDE, "(VERTEX + from_middle) * turn",
			"NORMAL.y < -0.5 ? vec3(1.0) : vec3(-1.0, 1.0, -1.0)", "depth_test_disabled"]:
		if not code.contains(part):
			return "the shader lacks %s" % part
	var problem: String = Skins.apply("swap", FIXTURES)
	var scenes: Dictionary[String, Node3D] = _scenes()
	for id: String in scenes:
		var middle: Variant = null
		for node: Node in _drawn(scenes[id]):
			var material: ShaderMaterial = _material_of(node) as ShaderMaterial
			if material == null:
				continue
			var counted: Vector3 = (node as Node3D).position - (material.get_shader_parameter("from_middle") as Vector3)
			if middle == null:
				middle = counted
			elif problem == "" and not counted.is_equal_approx(middle):
				problem = "the %s scene's %s is laid from %s, another from %s" % [id, node.name, counted, middle]
	_free_all(scenes)
	return problem


## Even a white picture leaves the words over it at 3 to 1, the contrast large
## text needs, and the pool the brightest floor (SKN-2).
func test_the_signs_still_read_over_a_white_picture() -> String:
	var dig: Dictionary = DigScene.load_file()
	var dock: Dictionary = DockScene.load_file()
	var end: Dictionary = EndScreenSceneLook.load_file()
	var wall: float = float(dig["skin_light"])
	var signs: Dictionary[String, Color] = {"readout": dig["readout_color"], "gauge": dig["gauge_color"],
		"level text": (dig["progress"] as Dictionary)["text_color"], "dock sign": dock["sign_color"]}
	for id: String in signs:
		var ratio: float = (signs[id].srgb_to_linear().get_luminance() + 0.05) / (wall + 0.05)
		if ratio < 3.0:
			return "the %s stands %.1f to 1 over a white picture" % [id, ratio]
	if float(end["skin_pool_light"]) <= float(end["skin_light"]):
		return "the pool of light is no brighter than the floor beside it"
	var lamp: float = (end["lamp_color"] as Color).srgb_to_linear().get_luminance()
	return "" if lamp > float(end["skin_pool_light"]) else "the lamps are dimmer than the pool under them"
