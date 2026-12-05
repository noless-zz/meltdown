class_name AcceptanceLabelsShown
extends RefCounted

## Holds the scene rig's control labels Always shown for a check that looks
## at them (#1852, PLT-5, DEV-6), and puts the mode back afterwards. A device
## run lays the controllers down where nobody looks at them, so under Auto
## the labels fade out (`LabelFade`), and a check measured on faded labels
## failed on where the controllers lay rather than on the labels' layout. The
## mode is held in memory only (`LabelVisibility.step_mode`), never saved, so
## the pilot's own setting is neither read nor written. View only (ARC-3).

## Leads the failure message when the labels were hidden all the same.
const HIDDEN: String = "labels hidden"
## Opacity below which a hand's labels count as hidden.
const SHOWN_ALPHA: float = 0.99

var _rig: Node = null
var _before: String = ""


## Holds `rig`'s labels shown, or returns null when it has no label setting.
static func hold(rig: Node) -> AcceptanceLabelsShown:
	var visibility: LabelVisibility = _visibility(rig)
	if visibility == null:
		return null
	var held: AcceptanceLabelsShown = AcceptanceLabelsShown.new()
	held._rig = rig
	held._before = visibility.step_mode
	visibility.step_mode = LabelSetting.SHOWN
	rig.call("apply_labels")
	return held


## Puts back the mode the rig had before `hold`, once.
func release() -> void:
	var visibility: LabelVisibility = _visibility(_rig)
	if visibility != null:
		visibility.step_mode = _before
		_rig.call("apply_labels")
	_rig = null


## "labels hidden (<hand> hand ...)" when either hand's labels are not drawn
## fully, else "".
static func hidden_problem(rig: Node) -> String:
	for hand: String in ControlLabelClearance.HANDS:
		var model: ControllerModel = rig.call("model_for", hand) as ControllerModel
		if model != null and (not model.labels_visible() or model.label_alpha() < SHOWN_ALPHA):
			return "%s (%s hand, opacity %.2f)" % [HIDDEN, hand,
				model.label_alpha() if model.labels_visible() else 0.0]
	return ""


static func _visibility(rig: Node) -> LabelVisibility:
	if rig == null or not rig.has_method("apply_labels"):
		return null
	return rig.get("labels") as LabelVisibility
