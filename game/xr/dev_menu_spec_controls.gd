class_name DevMenuSpecControls
extends RefCounted

## The dev menu's Controls section in `res://xr/dev_menu.json` (#1301, #2034,
## split from `DevMenuSpec`): each entry kind's built-in label and each text's
## built-in value. A new controls entry adds them here. Each text is optional.
##
## The `controls` entry offers the file's `schemes` (#778, `DevMenuSpec.schemes`).
## The `hands` and `pitch` entries (#790) show `right_handed_text` /
## `left_handed_text` and `normal_pitch_text` / `inverted_pitch_text`.
## The `labels` entry (#1852) shows `labels_auto_text` / `labels_shown_text` /
## `labels_hidden_text` (`LabelSetting.MODES`).

const LABELS: Dictionary[String, String] = {
	"controls": "Controls",
	"hands": "Hands",
	"pitch": "Pitch",
	"labels": "Controller labels",
}
const TEXTS: Dictionary[String, String] = {
	"right_handed_text": "right-handed",
	"left_handed_text": "left-handed",
	"normal_pitch_text": "normal",
	"inverted_pitch_text": "inverted",
	"labels_auto_text": "Auto",
	"labels_shown_text": "Always on",
	"labels_hidden_text": "Hidden",
}
