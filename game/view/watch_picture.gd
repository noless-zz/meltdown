class_name WatchPicture
extends Node

## The picture of a teammate's flight that a pilot who is out watches (#3196,
## part 2 of #3163; MP-10, PRF-2): the mine as the watching camera
## (`WatchCamera`) sees it, drawn into a texture for the control room's screen.
##
## `start` it, call `follow` once a frame, `stop` it. While it runs, the rooms,
## lights and wall detail are chosen for its camera (`WatchEye`), so `follow`
## and `stop` belong before `CombatWiring.update`, the frame's first question
## about what is in view. Stopped, it draws nothing and all is as it was.
##
## It is handed poses and nodes and holds no session (MP-2). The pilot's own
## camera is never touched (CMF-8).

const NODE_NAME: String = "WatchPicture"
const VIEWPORT_NAME: String = "Picture"
const CAMERA_NAME: String = "Camera"

var look: Dictionary = {}
var viewport: SubViewport = null
var camera: Camera3D = null
## Pictures asked for since `start`.
var pictures: int = 0

var _place: WatchCamera = null
var _room: WatchCameraRoom = null
var _world: Node3D = null
## The pilot's rig and the marks of their own flying.
var _own: WatchPictureMask = WatchPictureMask.new()
## The watched ship, while it is not to be seen. Its headlight stays.
var _hull: WatchPictureMask = WatchPictureMask.new(false)
var _hidden_ship_id: int = 0
var _ship: int = -1
var _view: String = ""
var _since: int = 0
## The process frame of the first picture asked for; -1 for none yet.
var _first_frame: int = -1


## With no `p_look` or `camera_look`, the shipped files.
func _init(p_look: Dictionary = {}, camera_look: Dictionary = {}) -> void:
	name = NODE_NAME
	look = p_look if not p_look.is_empty() else WatchPictureLook.load_file()
	_place = WatchCamera.new(camera_look)
	viewport = SubViewport.new()
	viewport.name = VIEWPORT_NAME
	viewport.size = look[WatchPictureLook.SIZE_KEY]
	viewport.msaa_3d = Viewport.MSAA_DISABLED
	viewport.positional_shadow_atlas_size = 0  # Only the pilot's own headlight casts shadows (GFX-4).
	viewport.render_target_clear_mode = SubViewport.CLEAR_MODE_ALWAYS
	viewport.render_target_update_mode = SubViewport.UPDATE_DISABLED
	add_child(viewport)
	camera = Camera3D.new()
	camera.name = CAMERA_NAME
	camera.fov = look["fov_deg"]
	camera.near = look["near_m"]
	camera.far = look["far_m"]
	camera.cull_mask = WatchPictureMask.PICTURE_MASK
	viewport.add_child(camera)


func _exit_tree() -> void:
	stop()


func _notification(what: int) -> void:
	if what == NOTIFICATION_PREDELETE:
		stop()  # Freed outside a tree, there was no `_exit_tree`.


## Starts watching in `world`, whose space is the simulation's, among the solid
## things of `room`. `rig` is the pilot's own: nothing on it is in the picture.
func start(world: Node3D, rig: Node, room: WatchCameraRoom) -> void:
	stop()
	_world = world
	_room = room
	if rig != null:
		_own.take(rig)
	for child: Node in world.get_children():
		if child is RobotBrackets or child is PickupBrackets or child is SalvageRing \
				or child is AimReticle or child is SecondarySight:
			_own.take(child)
	if is_inside_tree():
		get_tree().node_added.connect(_on_node_added)
	camera.current = true
	WatchEye.watch_from(camera)


## Moves the camera for a frame of `delta` seconds and asks for a picture when
## one is due. `ship` is the watched ship's number, `pose` where it is drawn this
## frame in `world`'s space, `view` one of `WatchCameraLook.VIEWS` and `model`
## the node that draws it, or null.
func follow(ship: int, pose: Transform3D, view: String, delta: float, model: Node3D = null,
		frame: int = Engine.get_process_frames()) -> void:
	if not is_watching():
		return
	var cut: bool = ship != _ship or view != _view
	if cut and _ship >= 0:
		WatchEye.cuts += 1
	_ship = ship
	_view = view
	var to_world: Transform3D = _world.global_transform if _world.is_inside_tree() else _world.transform
	# The camera's parent is the viewport, not a 3D node, so its transform is global.
	camera.transform = to_world * _place.follow(_room, ship, pose, view, delta)
	# At the ship and not at the camera, which stands metres off (#3200).
	WatchEye.hear_from(ship, pose.origin, Transform3D(camera.transform.basis, to_world * pose.origin))
	_show_ship(model, view != WatchCameraLook.SEAT and _place.distance() >= float(look["hide_ship_within_m"]))
	_since += 1
	if cut or _since >= int(look[WatchPictureLook.EVERY_KEY]):
		_since = 0
		pictures += 1
		_own.hold()
		_hull.hold()
		# Drawn once and then kept until the next is asked for.
		viewport.render_target_update_mode = SubViewport.UPDATE_ONCE
		if _first_frame < 0:
			_first_frame = frame


## Stops drawing and gives the mine back to the pilot's own eye.
func stop() -> void:
	if _world == null:
		return
	if is_inside_tree() and get_tree().node_added.is_connected(_on_node_added):
		get_tree().node_added.disconnect(_on_node_added)
	viewport.render_target_update_mode = SubViewport.UPDATE_DISABLED
	camera.current = false
	WatchEye.release(camera)
	_own.release()
	_hull.release()
	_hidden_ship_id = 0
	_world = null
	_room = null
	_ship = -1
	_view = ""
	_since = 0
	_first_frame = -1
	pictures = 0


func is_watching() -> bool:
	return _world != null


## The picture for the screen, or null until the first one has been drawn.
func texture(frame: int = Engine.get_process_frames()) -> Texture2D:
	return viewport.get_texture() if _first_frame >= 0 and frame > _first_frame else null


## How far the camera stands from the watched ship, metres.
func distance() -> float:
	return _place.distance()


func _show_ship(model: Node3D, seen: bool) -> void:
	var marks: CrewMarks = model.get_node_or_null(CrewMarks.NODE_NAME) as CrewMarks if model != null else null
	WatchEye.lamp_id = marks.headlight().get_instance_id() if marks != null else 0
	var hide_id: int = model.get_instance_id() if model != null and not seen else 0
	if hide_id == _hidden_ship_id:
		return
	_hull.release()
	_hidden_ship_id = hide_id
	if hide_id != 0:
		_hull.take(model)


func _on_node_added(node: Node) -> void:
	_own.take_added(node)
	_hull.take_added(node)
