class_name LabelHint
extends Label3D

## The one small line under the left controller that says how to bring the
## control labels back while they are hidden, by the setting or by the fade
## (#1852, PLT-5). A second player could not find the labels again, and the
## only other way, the hold on the stick click, is named on a label that is
## itself hidden then. The menu button is always on the left controller
## (`ResetHold.BUTTON`), so the hint stays on the left hand in left-handed
## mode too.
##
## It fades in as the labels fade out (`show_for`), so the two are never both
## fully drawn, and it hangs below the controller's sphere, under the handle,
## where no label's column is (`ControlLabelLayout`). View only (ARC-3).

const NODE_NAME: String = "LabelHint"
const TEXT: String = "menu: labels"
## Hand-local, below the bottom of the controller's sphere in
## `control_label_layout.json` (centre y -0.015 m, radius 0.065 m).
const OFFSET: Vector3 = Vector3(0.0, -0.095, 0.02)
const FONT_SIZE: int = 32
## Smaller than the labels' text: a hint, not a label.
const PIXEL_SIZE: float = 0.00025
const OUTLINE_SIZE: int = 4
const COLOR: Color = Color(0.85, 0.9, 1.0)


func _init() -> void:
	name = NODE_NAME
	text = TEXT
	position = OFFSET
	font_size = FONT_SIZE
	pixel_size = PIXEL_SIZE
	outline_size = OUTLINE_SIZE
	outline_modulate = Color(0.0, 0.0, 0.0)
	modulate = COLOR
	billboard = BaseMaterial3D.BILLBOARD_ENABLED
	no_depth_test = true  # Readable with the cockpit in front, as the labels are.
	show_for(1.0)


## Shows the hint as far as the labels are hidden: `labels_alpha` 1 hides it,
## 0 shows it fully.
func show_for(labels_alpha: float) -> void:
	var shown: float = 1.0 - clampf(labels_alpha, 0.0, 1.0)
	modulate.a = shown
	outline_modulate.a = shown
	visible = shown > 0.0


## The hint under `hand_node`, adding it once.
static func attach_to(hand_node: Node3D) -> LabelHint:
	if hand_node == null:
		return null
	var hint: LabelHint = hand_node.get_node_or_null(NODE_NAME) as LabelHint
	if hint == null:
		hint = LabelHint.new()
		hand_node.add_child(hint)
	return hint
