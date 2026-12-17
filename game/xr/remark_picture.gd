class_name RemarkPicture
extends RefCounted

## The picture kept with a remark (#2548, DEV-7): what the pilot sees as the
## remark starts. It is read through the same sources as the acceptance
## steps' pictures (`AcceptanceEyeImage`): on the Quest 3 the main viewport
## reads back blank under OpenXR, so with XR on a left-eye mirror camera
## (`AcceptanceEyeMirror`) is started with the remark and freed once the
## picture is taken. The first frame that gives a picture is saved as PNG;
## after `RemarkRules.picture_wait_frames` frames without one, the remark keeps
## no picture and says why.
##
## View only: it reads the drawn image and the eye's pose (ARC-3, MP-2).

## Returns the Image to save, or a String saying why there is none. Tests
## pass their own; `live` reads the eye image.
var grab: Callable = Callable()
## Where the picture taken goes, or "" while none is wanted.
var path: String = ""
## Why no picture was kept, or "".
var note: String = ""
## Whether the picture wanted was saved.
var saved: bool = false

var _wait_frames: int = 30
var _frames: int = 0
var _root: Viewport = null
var _mirror: AcceptanceEyeMirror = null
var _mirror_reason: String = ""


func _init(wait_frames: int = 30) -> void:
	_wait_frames = wait_frames


## A picture taker reading the eye image under `root`.
static func live(root: Viewport, wait_frames: int) -> RemarkPicture:
	var picture: RemarkPicture = RemarkPicture.new(wait_frames)
	picture._root = root
	picture.grab = picture.read_eye
	return picture


## Starts wanting a picture saved at `p_path`; the next `tend` frames try to take it.
func want(p_path: String) -> void:
	stop()
	path = p_path
	note = ""
	saved = false
	_frames = 0
	if _root != null and _root.use_xr and DisplayServer.get_name() != "headless":
		var started: Variant = AcceptanceEyeMirror.start(_root, XRServer.primary_interface)
		if started is AcceptanceEyeMirror:
			_mirror = started
		else:
			_mirror_reason = str(started)


## True while a picture is wanted and not yet taken or given up.
func pending() -> bool:
	return path != "" and not saved and note == ""


## Once a frame: tries to take the picture; gives up after the wait.
func tend() -> void:
	if not pending():
		return
	_frames += 1
	var got: Variant = grab.call() if grab.is_valid() else "nothing to take it with"
	if got is Image and AcceptanceEyeImage.blank_reason(got as Image) == "":
		var failed: Error = (got as Image).save_png(path)
		if failed == OK:
			saved = true
		else:
			note = "cannot write %s: %s" % [path.get_file(), error_string(failed)]
		stop()
	elif _frames >= _wait_frames:
		note = str(got) if not got is Image else AcceptanceEyeImage.missing_reason(got)
		stop()


## Frees the mirror, so its cost ends with the picture.
func stop() -> void:
	if _mirror != null and is_instance_valid(_mirror):
		_mirror.get_parent().remove_child(_mirror)
		_mirror.queue_free()
	_mirror = null
	_mirror_reason = ""


## The eye image now: the main viewport's, or the mirror's once it has drawn.
func read_eye() -> Variant:
	if DisplayServer.get_name() == "headless":
		return "headless display: nothing is drawn"
	if _root == null:
		return "no main viewport"
	var live_mirror: AcceptanceEyeMirror = _mirror if _mirror != null and is_instance_valid(_mirror) else null
	var got: Variant = AcceptanceEyeImage.first_picture(AcceptanceEyeImage.live_sources(_root, live_mirror))
	if got is String and _mirror_reason != "":
		return "%s; left-eye mirror camera: %s" % [got, _mirror_reason]
	return got
