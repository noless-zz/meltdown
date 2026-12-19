class_name AcceptanceBoardShot
extends RefCounted

## Takes a picture of a lettered board in the home base room and measures
## whether the board and its title show in it (#2652, #2687, DEV-6, CRW-2), for
## the checks that photograph the Logbook billboard and the stations' screens.
## The base must have been drawn since it last changed (`AcceptanceDrawnBase`).
##
## In an XR session the eyes follow the headset and not the pose asked for, so
## there the picture is the left-eye mirror's (`AcceptanceScreenshots.picture`).
## The camera is put back after it; nothing here touches the session (ARC-1).

const BOARD: String = "board"
const TITLE: String = "title"


## Draws `room` from `eye` (room space) looking at the middle of `face`, a
## node whose +z points at the reader, and saves it as `path`:
## {"shot" (the path, or why there is none), "parts" (only with a picture:
## `measure` of `face_m` metres of board and of `title`)}.
static func take(runner: AcceptanceRunner, room: HubRoom, path: String, eye: Vector3, face: Node3D, face_m: Vector2,
		title: Label3D, fov: float) -> Dictionary:
	if not AcceptanceFrameHook.draws_here():
		return {"shot": "skipped: headless display, nothing is drawn"}
	var camera: Camera3D = room.get_viewport().get_camera_3d() if room.is_inside_tree() else null
	if camera == null:
		return {"shot": "skipped: no camera draws the room"}
	var pose: Transform3D = Transform3D(Basis(), room.to_global(eye)).looking_at(face.global_position)
	var saved_fov: float = camera.fov
	RenderingServer.camera_set_transform(camera.get_camera_rid(), pose)
	AcceptanceEyeImage.pose_mirror(camera, pose)
	camera.fov = fov
	RenderingServer.force_draw(true, 0.0)
	var got: Variant = runner.screenshots.picture()["got"]
	var shot: Dictionary = {"shot": "skipped: %s" % str(got)}
	if got is Image:
		shot = {"shot": _save(path, got as Image),
			"parts": measure(got as Image, AcceptanceWallView.drawn_with(camera, pose, got as Image), face, face_m, title)}
	RenderingServer.camera_set_transform(camera.get_camera_rid(), camera.global_transform)
	AcceptanceEyeImage.pose_mirror(camera, camera.global_transform)
	camera.fov = saved_fov
	return shot


## `image`'s board and title, each `AcceptanceBoardPicture.measure`'s, as drawn
## by `view` (`AcceptanceWallView.drawn_with`). `title` is a child of `face`.
static func measure(image: Image, view: Dictionary, face: Node3D, face_m: Vector2, title: Label3D) -> Dictionary:
	var line: Vector3 = title.get_aabb().size
	var limits: AcceptanceViewFlatCheck = AcceptanceViewFlatCheck.from_file()
	var areas: Dictionary[String, Rect2] = {
		BOARD: Rect2(-face_m * 0.5, face_m),
		TITLE: Rect2(Vector2(title.position.x - line.x * 0.5, title.position.y - line.y * 0.5), Vector2(line.x, line.y))}
	var parts: Dictionary = {}
	for part: String in areas:
		parts[part] = AcceptanceBoardPicture.measure(
			AcceptanceBoardPicture.colours(image, view, face.global_transform, areas[part]), limits)
	return parts


## What is wrong with the board in a picture whose parts measure as `parts`
## (`measure`), or "". The title holds letters and nothing else, so it fails
## when only they are missing; a view so close that the title is cut off does
## not judge it.
static func problem(parts: Dictionary) -> String:
	var found: String = AcceptanceBoardPicture.problem("the board", parts[BOARD])
	if found == "" and (parts[TITLE] as Dictionary).has("flat"):
		found = AcceptanceBoardPicture.problem("the board's title", parts[TITLE])
	return found


static func _save(path: String, image: Image) -> String:
	DirAccess.make_dir_recursive_absolute(path.get_base_dir())
	var error: Error = image.save_png(path)
	return path if error == OK else "skipped: cannot write %s: %s" % [path, error_string(error)]
