class_name UpdateSign
extends Node3D

## The "Update available" sign at the home base (#1450, DEV-8, CRW-2): when the
## start-up check finds a newer build, two lines by the pilot name it and say how
## to take it, so the owner sees it without opening anything. It goes when no
## build waits. A sign of its own, not drawn into a station screen.
##
## Where it stands and what it says are data (`UpdateSignLook`). It is hung
## under the rig, not the home base room, so it goes with the pilot as he walks
## or hops (#3037), and turns its face to his eye; it is drawn on the room's
## layer, which the camera shows alone at the base. Its place is taken from the
## eye on the head's heading, and it eases back there once the head turns or
## steps away (`follow_head`, `ViewFollow`; the owner asked for it to follow his
## view). Unshaded and still but for the progress bar's sweep (CMF-3); it reads
## no simulation state and writes none (MP-2, ARC-3).
##
## While the build downloads, a progress bar under the two lines draws the
## download's `UpdateProgress` (#1652), and after a failure the hint names
## the retry.

const NODE_NAME: String = "UpdateSign"
const TEXT_COLOR: Color = Color(1.0, 0.85, 0.3)

var look: UpdateSignLook
## The build the sign names; "" while hidden.
var version: String = ""
## Under the lines; hidden while nothing downloads (#1652).
var progress_bar: UpdateProgressBar
## Brings it back beside the pilot once his head turns or steps away.
var follow: ViewFollow = ViewFollow.new()
var _lines: Array[Label3D] = []


func _init(p_look: UpdateSignLook = UpdateSignLook.load_file()) -> void:
	name = NODE_NAME
	look = p_look
	transform = facing(look.position_m)
	for index: int in 2:
		var label: Label3D = Label3D.new()
		label.name = "Line%d" % index
		label.position = Vector3(0.0, -index * look.line_pitch_m, 0.0)
		label.pixel_size = look.pixel_size_m
		label.font_size = int(look.font_size)
		label.outline_size = 0
		label.shaded = false
		label.double_sided = false
		label.modulate = TEXT_COLOR
		label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		label.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		label.layers = DevMenu.LAYERS
		add_child(label)
		_lines.append(label)
	progress_bar = UpdateProgressBar.new(look.pixel_size_m, int(look.font_size),
		look.line_pitch_m * 0.75)
	progress_bar.position = Vector3(0.0, -look.line_pitch_m * 1.75, 0.0)
	add_child(progress_bar)
	visible = false


## A pose at `position` whose face (+z, where a label reads from) turns to the
## origin, upright.
static func facing(position: Vector3) -> Transform3D:
	var away: Vector3 = position.normalized()
	var flat: Vector3 = Vector3(away.x, 0.0, away.z)
	return Transform3D(Basis.looking_at(flat if flat.length() > 0.001 else Vector3.FORWARD), position)


## Where the sign belongs for `head`, the head's pose in the parent's space:
## `position_m` from the eye, turned to the head's heading.
func target(head: Transform3D) -> Transform3D:
	var beside: Transform3D = facing(ViewFollow.level(head).basis * look.position_m)
	return Transform3D(beside.basis, head.origin + beside.origin)


## Once a frame with the head's pose in the parent's space: a hidden sign
## waits on the head's heading, a shown one stays until the head turns away.
func follow_head(head: Transform3D) -> void:
	if not visible:
		follow.reset()
		transform = target(head)
		return
	transform = follow.step(transform, target(head), head)


## Shows the sign naming `p_version`, or hides it for "".
func show_version(p_version: String) -> void:
	if p_version == version:
		return
	version = p_version
	var shown: Array[String] = look.lines(version)
	for index: int in _lines.size():
		var text: String = shown[index] if index < shown.size() else ""
		if _lines[index].text != text:
			_lines[index].text = text  # Label3D rebuilds its glyphs on every assignment.
	visible = not shown.is_empty()


## Draws `progress` under the lines while the sign shows; after a failure the
## hint line offers the retry instead.
func show_progress(progress: UpdateProgress) -> void:
	progress_bar.show_progress(progress if visible else null)
	if not visible:
		return
	var retry: bool = progress != null and progress.can_retry()
	var hint: String = look.lines(version)[1]
	var text: String = look.retry_text.replace("{version}", version) if retry else hint
	if _lines[1].text != text:
		_lines[1].text = text


## The lines shown, then the progress bar's line while it shows.
func texts() -> Array[String]:
	var shown: Array[String] = []
	for label: Label3D in _lines:
		if visible and label.text != "":
			shown.append(label.text)
	if visible and progress_bar.visible and progress_bar.line.text != "":
		shown.append(progress_bar.line.text)
	return shown
