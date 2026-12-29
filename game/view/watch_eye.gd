class_name WatchEye
extends RefCounted

## Whose eye the mine is drawn for (#3196, GFX-3, GFX-4): the pilot's own
## camera, or while a teammate is watched the camera of that picture
## (`WatchPicture`). The rooms, the lights and the walls' detail are chosen once
## a frame, and one choice serves because the control room hides the mine from
## the pilot's own eye meanwhile. Whatever chooses by the eye asks here instead
## of asking its viewport.
##
## The mine is also heard from there (#3200, AUD-1): from the watched ship, with
## left and right as the picture has them. It ends with the watching, so whoever
## asks each frame is back with the pilot on the frame the picture stops.
##
## Only a view's choice of what to draw and hear: it moves no camera (CMF-8) and
## reads nothing of the simulation (MP-2).

## Goes up when another eye takes over and when the watched picture cuts to
## another place, so a choice that eases can jump there instead.
static var cuts: int = 0
## The watched ship's headlight, which is lit whatever other lights are near;
## 0 for none.
static var lamp_id: int = 0
## Kept by number, not by reference: the camera may be freed while it watches.
static var _watching_id: int = 0
## The ship the mine is heard from, -1 for none yet; where it is drawn in the
## simulation's space; and the ears there in the scene's, turned as the picture is.
static var _heard_ship: int = -1
static var _heard_place: Vector3 = Vector3.ZERO
static var _ears: Transform3D = Transform3D.IDENTITY


static func watch_from(camera: Camera3D) -> void:
	_watching_id = camera.get_instance_id()
	_heard_ship = -1
	cuts += 1


## Hands the mine back to the pilot's eye; nothing when `camera` is not the one
## watching, so a picture freed late cannot end the next one's.
static func release(camera: Camera3D) -> void:
	if camera == null or camera.get_instance_id() != _watching_id:
		return
	_watching_id = 0
	_heard_ship = -1
	lamp_id = 0
	cuts += 1


## The watching camera, or null while nobody is watched.
static func watching() -> Camera3D:
	return instance_from_id(_watching_id) as Camera3D if _watching_id != 0 and is_instance_id_valid(_watching_id) else null


## The camera to choose for in `node`'s part of the scene, or null without one.
static func of(node: Node) -> Camera3D:
	var watched: Camera3D = watching()
	if watched != null:
		return watched
	return node.get_viewport().get_camera_3d() if node.is_inside_tree() else null


## Where `camera` stands. Outside a tree (tests) a global position cannot be read,
## and the watching camera's own is one: its parent is no 3D node.
static func point_of(camera: Camera3D) -> Vector3:
	return camera.global_position if camera.is_inside_tree() else camera.transform.origin


## `own`, the pilot's eye, or the watching camera in its place.
static func instead_of(own: Node3D) -> Node3D:
	var watched: Camera3D = watching()
	return watched if watched != null else own


## Hears the mine from ship `ship`, drawn at `place` in the simulation's space,
## through `ears` in the scene's. Nothing while nobody watches.
static func hear_from(ship: int, place: Vector3, ears: Transform3D) -> void:
	if watching() == null:
		return
	_heard_ship = ship
	_heard_place = place
	_ears = ears


## The ship the mine is heard from, or -1 while the pilot hears it themselves.
static func heard_ship() -> int:
	return _heard_ship if watching() != null else -1


## `own`, where the pilot's ship is, or the watched ship's place instead of it.
static func heard_at(own: Vector3) -> Vector3:
	return _heard_place if heard_ship() >= 0 else own


## Where the ears are in the scene while `heard_ship` is a ship.
static func ears() -> Transform3D:
	return _ears
