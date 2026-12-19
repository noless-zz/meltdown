class_name SkinPreviewStage
extends Node3D

## What the skin preview scene draws (#1815, SKN-5, SKN-1): one view of
## `SkinPreviewViews` at a time, built from the game's own pieces so a pack is
## judged on what the game really draws. A mine view is a `LevelView` of the
## data's boxes, lit as the mine is (LGT-1): the ship's `Headlight` at the
## camera, the boxes' baked ambient, and under `emergency` the walls'
## `MeltdownWalls` look at `emergency_seconds` after the reactor's death. A
## base view is the `HubRoom`, with its own lights, ship on the cradle and
## environment. A view with a `cockpit_preset` seats that cockpit at the camera.
## A mine view's `props` (a hazard, a pickup, a robot) are drawn by the game's
## own views (`SkinPreviewProps`, #1816), and its `room_modules` dress boxes
## with a room's large props as the game's `LevelView` does (#2451).
##
## The cockpit is built in `xr/`, which a view may not depend on, so the scene
## hands this stage a `cockpit_builder` (`Callable(preset: int) -> Node3D`).
## A scene view (#2726) is one of the painted rooms between flights, the game's
## own scene class over black, as the game shows it over a dark fade. Two of
## them are in `xr/` too, so they come through `scene_builder`
## (`Callable(id: String) -> Node3D`); they take a pack on when they are next
## shown, so `refresh` shows them again through `scene_refresher`.
##
## Presentation only (ARC-3, SKN-2): no session, no simulation state; the boxes
## are drawn, never flown, and the reactor is only a number of seconds.

const CONTENT_NAME: String = "Content"
const CAMERA_NAME: String = "Camera"

## `Callable(preset: int) -> Node3D`, or empty for no cockpit.
var cockpit_builder: Callable = Callable()
## `Callable(id: String) -> Node3D` and `Callable(scene: Node3D) -> void`, or
## empty for no rooms between flights.
var scene_builder: Callable = Callable()
var scene_refresher: Callable = Callable()
## The view shown, its lighting, and why it could not be built ("" when it was).
var view_id: String = ""
var lighting: String = ""
var problem: String = ""

var _views: Dictionary = {}
var _camera: Camera3D = null
var _content: Node3D = null
var _level: LevelView = null
var _room: HubRoom = null
var _scene: Node3D = null


func _init() -> void:
	_camera = Camera3D.new()
	_camera.name = CAMERA_NAME
	add_child(_camera)


## Uses the parsed views `views` (`SkinPreviewViews.parse`).
func use_views(views: Dictionary) -> void:
	_views = views


## The view entries, in file order.
func views() -> Array[Dictionary]:
	var list: Array[Dictionary] = []
	list.assign(_views.get("views", []))
	return list


func camera() -> Camera3D:
	return _camera


## The mine drawn for the view shown, or null for any other view.
func level_view() -> LevelView:
	return _level


## The base room drawn for the view shown, or null for any other view.
func hub_room() -> HubRoom:
	return _room


## The room between flights drawn for the view shown, or null for any other view.
func flight_scene() -> Node3D:
	return _scene


## Shows the room between flights again after the pack in use changed; the
## other views' materials are redressed by `Skins` alone.
func refresh() -> void:
	if _scene != null and scene_refresher.is_valid():
		scene_refresher.call(_scene)


## Builds view `id` under `wanted` lighting, replacing what was drawn. A
## lighting the view does not list falls back to its first. Returns "" or why
## nothing could be drawn.
func show_view(id: String, wanted: String) -> String:
	_clear()
	var view: Dictionary = {}
	for entry: Dictionary in views():
		if entry["id"] == id:
			view = entry
	if view.is_empty():
		problem = "no view \"%s\" in the preview data" % id
		return problem
	view_id = id
	var lightings: Array = view["lightings"]
	lighting = wanted if lightings.has(wanted) else String(lightings[0])
	_camera.transform = view["camera"]
	_camera.fov = float(view["fov_deg"])
	_content = Node3D.new()
	_content.name = CONTENT_NAME
	add_child(_content)
	match String(view["place"]):
		SkinPreviewViews.PLACE_MINE:
			problem = _build_mine(view)
		SkinPreviewViews.PLACE_SCENE:
			problem = _build_scene(String(view["scene"]))
		_:
			problem = _build_base()
	if problem == "" and int(view["cockpit_preset"]) > 0:
		problem = _seat_cockpit(int(view["cockpit_preset"]))
	return problem


func _build_mine(view: Dictionary) -> String:
	var boxes: Array[BoxBounds] = []
	boxes.assign(_views["mine_boxes"])
	_level = LevelView.new()
	var walls: BoxUnion = BoxUnion.new(boxes)
	# Box n belongs to module n, part 0 of each; "" dresses its box with none.
	var modules: Array[String] = view["room_modules"]
	var box_modules: Array[int] = []
	for index: int in modules.size():
		box_modules.append(index if modules[index] != "" else -1)
	_level.build(walls, null, box_modules, modules)
	_content.add_child(_level)
	var lamp: Headlight = Headlight.new()
	_content.add_child(lamp)
	lamp.show_switch(true)
	lamp.place(view["camera"])
	var seconds: float = float(_views["emergency_seconds"]) if lighting == SkinPreviewViews.EMERGENCY else -1.0
	_level.meltdown_walls.show(seconds)
	var props: Array[Dictionary] = []
	props.assign(view["props"])
	return SkinPreviewProps.build(props, _content, (view["camera"] as Transform3D).origin, walls)


func _build_base() -> String:
	_room = HubRoom.new()
	_content.add_child(_room)
	if not _room.show_for(_camera):
		return "the home base room was not built: %s" % _room.spec.error
	return ""


func _build_scene(id: String) -> String:
	if not scene_builder.is_valid():
		return "no scene builder: open the preview through its scene file"
	_scene = scene_builder.call(id) as Node3D
	if _scene == null:
		return "the scene \"%s\" was not built" % id
	_content.add_child(_scene)
	var dark: Environment = Environment.new()
	dark.background_mode = Environment.BG_COLOR
	dark.background_color = Color.BLACK
	_camera.environment = dark
	return ""


func _seat_cockpit(preset: int) -> String:
	if not cockpit_builder.is_valid():
		return "no cockpit builder: open the preview through its scene file"
	var cockpit: Node3D = cockpit_builder.call(preset) as Node3D
	if cockpit == null:
		return "the cockpit of preset %d was not built" % preset
	cockpit.transform = _camera.transform
	_content.add_child(cockpit)
	return ""


## Frees what the last view drew and gives the camera back its own mask and environment.
func _clear() -> void:
	if _room != null:
		_room.hide_room()
	_level = null
	_room = null
	_scene = null
	_camera.cull_mask = 0xFFFFF
	_camera.environment = null
	if _content != null:
		remove_child(_content)
		_content.free()
		_content = null
	view_id = ""
	lighting = ""
	problem = ""
