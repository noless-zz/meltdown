class_name WatchOwnView
extends RefCounted

## What the pilot's own eye draws while the control room is whole round it (#3256,
## PRF-2, PRF-4, GFX-3): the room, the hands, an open menu and the signs that are up
## everywhere, and nothing of the mine, which the room hides anyway. The picture on
## the room's screen has a camera of its own and is not touched.
##
## It draws by the base's rule (`HubRoom.SHOWN_MASK`): the hands, the menu and the
## signs are on those layers already, and `keep` puts the room there too. A light on
## no drawn layer is not worked out, nor its shadows, so the headlight costs nothing.
##
## `follow` belongs in every frame of the watching and `release` in every way out of it,
## before the frame is drawn: the frame that shows less than the whole room has the mine
## in it. Only a camera's choice of what to draw: it moves none (CMF-8).

var _camera: Camera3D = null
var _saved_mask: int = 0
## The light on the hands while the mine's are out.
var _lamp: Light3D = null


## Has everything drawn under `root` show without the mine as well; hidden stays hidden.
static func keep(root: Node) -> void:
	if root is VisualInstance3D:
		(root as VisualInstance3D).layers |= HubRoom.LAYER_BIT
	for child: Node in root.get_children():
		keep(child)


## Draws no mine for `camera` while the room is `whole`, and all of it otherwise.
## `lamp`, the cockpit's own or null, goes on lighting the hands.
func follow(camera: Camera3D, whole: bool, lamp: Light3D = null) -> void:
	if not whole or camera == null or camera != _held():
		release()
	if not whole or camera == null:
		return
	if _camera == null:
		_camera = camera
		_saved_mask = camera.cull_mask
		camera.cull_mask = HubRoom.SHOWN_MASK
	if lamp != _lit():
		_let_lamp_go()
		_lamp = lamp
		if lamp != null:
			lamp.layers |= HubRoom.LAYER_BIT


## Gives the pilot's eye the mine back; nothing when it has it.
func release() -> void:
	if _held() != null:
		_camera.cull_mask = _saved_mask
	_camera = null
	_let_lamp_go()


func hides_mine() -> bool:
	return _held() != null


## The camera, or null: a freed one compares as neither.
func _held() -> Camera3D:
	return _camera if is_instance_valid(_camera) else null


func _lit() -> Light3D:
	return _lamp if is_instance_valid(_lamp) else null


## Off the base's layer again, or it would light the base.
func _let_lamp_go() -> void:
	if _lit() != null:
		_lamp.layers &= ~HubRoom.LAYER_BIT
	_lamp = null
