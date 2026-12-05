class_name AcceptanceLabelPoses
extends RefCounted

## The frame work of the `control_label_poses` check (#1737, PLT-5, DEV-6):
## holds the scene rig's hands in each pose `ControlLabelClearance` measures,
## the resting grip and then the hands close, for one drawn frame each, and
## asks `AcceptanceScreenshots` for `<step>_resting_grip.png` and
## `<step>_hands_close.png` from that frame. A judge cannot wait for a frame,
## so the poses are held here (`AcceptanceFrameHook`) and the judge reads what
## was held. The labels are held Always shown meanwhile (#1852,
## `AcceptanceLabelsShown`), so the pictures show the layout and not a fade.
## The hands and the label setting are put back afterwards, also when the step times out.
## Only the hands' transforms and the labels' nodes are touched (ARC-3).

## The poses in the order they are held, and each one's screenshot name.
const POSES: Array[String] = [ControlLabelClearance.POSE_HELD, ControlLabelClearance.POSE_CLOSE]
const SHOT_NAMES: Dictionary[String, String] = {
	ControlLabelClearance.POSE_HELD: "resting_grip",
	ControlLabelClearance.POSE_CLOSE: "hands_close",
}

## Why the poses could not be held, or "": the scene has no rig with both hands.
var skipped: String = ""
var done: bool = false
## Each pose held: {"pose", "drawn" (bool), "screenshot" (`take_named`'s entry),
## "hidden" ("labels hidden ..." or "", `AcceptanceLabelsShown.hidden_problem`)}.
var held: Array[Dictionary] = []

var _rig: Node = null
var _hook: AcceptanceFrameHook = null
var _shots: AcceptanceScreenshots = null
var _layout: Dictionary = {}
var _saved: Dictionary = {}
var _shown: AcceptanceLabelsShown = null
var _index: int = 0


## Starts holding the poses on `rig` (an `XRRig` or null), one per drawn frame of `hook`.
static func start(rig: Node, hook: AcceptanceFrameHook, shots: AcceptanceScreenshots,
		layout: Dictionary = ControlLabelLayout.load_file()) -> AcceptanceLabelPoses:
	var work: AcceptanceLabelPoses = AcceptanceLabelPoses.new()
	if rig == null or rig.get_node_or_null("LeftHand") == null or rig.get_node_or_null("RightHand") == null \
			or not rig.has_method("model_for") or rig.call("model_for", "right") == null:
		work.skipped = "the scene has no rig with both hands"
		work.done = true
		return work
	work._rig = rig
	work._hook = hook
	work._shots = shots
	work._layout = layout
	for hand: String in ControlLabelClearance.HANDS:
		work._saved[hand] = _hand(rig, hand).transform
	hook.on_end(func() -> void: work.put_back())  # Also holds the work until the step ends.
	rig.call("refresh_labels")
	work._shown = AcceptanceLabelsShown.hold(rig)
	work._hold_next()
	return work


## Puts the hands back where they were and lets go of the scene, once.
func put_back() -> void:
	if _rig == null:
		return
	for hand: String in ControlLabelClearance.HANDS:
		_hand(_rig, hand).transform = _saved[hand]
	ControlLabelClearance.face_all(_rig, Transform3D.IDENTITY)
	if _shown != null:
		_shown.release()
		_shown = null
	_rig = null
	_hook = null  # The hook holds this work through its cleanup; let go of it in turn.
	_shots = null


func _hold_next() -> void:
	if _index >= POSES.size():
		put_back()
		done = true
		return
	ControlLabelClearance.place_hands(_rig, _layout, POSES[_index])
	ControlLabelClearance.face_all(_rig, Transform3D.IDENTITY)
	_hook.next_drawn_frame(_frame_drawn)


## The frame drawn with the pose held; the viewport's last frame shows it.
func _frame_drawn(drawn: bool, _at_usec: int) -> void:
	if _rig == null:
		return
	var pose: String = POSES[_index]
	held.append({"pose": pose, "drawn": drawn, "screenshot": _shots.take_named(SHOT_NAMES[pose], drawn),
		"hidden": AcceptanceLabelsShown.hidden_problem(_rig)})
	_index += 1
	_hold_next()


static func _hand(rig: Node, hand: String) -> Node3D:
	return rig.get_node("LeftHand" if hand == "left" else "RightHand") as Node3D
