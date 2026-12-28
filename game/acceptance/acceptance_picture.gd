class_name AcceptancePicture
extends RefCounted

## The one way a check takes its own picture of the scene (#3204, DEV-6, DEV-8,
## GFX-2): hand every node's place to the renderer, draw, and save the image.
##
## Godot hands a moved node's place over as the frame ends, and a check draws
## inside one. Without `settle` a node moved or built in the same frame is drawn
## where the last frame left it, or at the scene's origin.
##
## Words need a frame of their own. A `Label3D` builds its letters in a call
## deferred to the frame's end, and nothing can ask for them sooner, so a label
## made or changed in this frame is drawn without them. A check whose picture has
## such words changes the scene in one step of `AcceptanceDrawnBase` and calls
## `take` in the next; `show_and_take` makes those two steps.
##
## A check that puts the camera, a lamp or the draw count in place on the rendering
## server itself keeps its own draw; one that poses the camera there and then calls
## `take` calls `settle` before it poses, or a camera moved in this frame would be
## handed over again on top of the pose.
##
## `take` forces a draw inside the frame, which is unsafe on a running OpenXR
## session (`AcceptanceFrameHook`). Only checks that already did so call it.

const NO_DISPLAY: String = "headless display, nothing is drawn"
const NOTHING_TO_TAKE_WITH: String = "nothing to take it with"


## Hands every place under `top` to the renderer now. A node that has not moved
## since the last frame is left alone by Godot.
static func settle(top: Node) -> void:
	if top == null or not top.is_inside_tree():
		return
	if top is Node3D:
		(top as Node3D).force_update_transform()
	for child: Node in top.find_children("*", "Node3D", true, false):
		(child as Node3D).force_update_transform()


## Draws the scene as it is now and saves it as `file` in the pictures' `folder`.
## Returns {"path"} or {"skipped": why}, with the "image" where one was drawn.
static func take(runner: AcceptanceRunner, folder: String, file: String) -> Dictionary:
	settle(runner.main)
	var headless: bool = DisplayServer.get_name() == "headless"
	if not headless:
		RenderingServer.force_draw(true, 0.0)
	# Asked for headless too: it gives the reason, and a test's stand-in for the renderer sees each picture.
	var grab: Callable = runner.screenshots.grab
	var got: Variant = grab.call() if grab.is_valid() else NOTHING_TO_TAKE_WITH
	if headless and got is Image:
		return {"skipped": NO_DISPLAY}
	if not got is Image:
		return {"skipped": str(got)}
	var to: String = runner.screenshots.dir.path_join(folder)
	DirAccess.make_dir_recursive_absolute(to)
	var path: String = to.path_join(file)
	var error: Error = (got as Image).save_png(path)
	if error != OK:
		return {"skipped": "cannot write %s: %s" % [path, error_string(error)], "image": got}
	return {"path": path, "image": got}


## `take` in the words a step's measurements use: the path, or "skipped: <why>",
## with the file named when `names_file`, for a check that lists several in one line.
static func note(runner: AcceptanceRunner, folder: String, file: String, names_file: bool = false) -> String:
	return said(take(runner, folder, file), file if names_file else "")


## What `taken` came to: its path, or why there is none, naming `file` if given.
static func said(taken: Dictionary, file: String = "") -> String:
	if taken.has("path"):
		return taken["path"]
	return "skipped%s: %s" % [" " + file if file != "" else "", taken["skipped"]]


## Two steps for `AcceptanceDrawnBase.run`, between which it lets frames pass, so
## the words are laid out: `show` changes the scene and returns a problem or "",
## then the picture is taken and what came of it noted in `base.measured[noted_as]`.
static func show_and_take(base: AcceptanceDrawnBase, folder: String, file: String, noted_as: String,
		show: Callable) -> Array[Callable]:
	return [show, func() -> String:
		base.measured[noted_as] = note(base.runner, folder, file, true)
		return ""]
