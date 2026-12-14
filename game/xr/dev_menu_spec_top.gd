class_name DevMenuSpecTop
extends RefCounted

## The dev menu's top list in `res://xr/dev_menu.json`, the entries in no
## section, and the texts the whole menu shares (#2034, split from
## `DevMenuSpec`). Each entry kind's built-in label and each text's built-in
## value; a new top entry adds them here.
##
## The `update` entry (#763) shows only while a newer build waits; `{version}`
## in its label, and in `cancel_update_text` while that build downloads, and in
## `retry_update_text` after its download failed (#1652), names it.
## The `check_update` entry asks for a newer build now and shows the answer
## after its label: found, up to date, or why the check failed. It shows only
## in a build that may check (`UpdateRequest.allowed`).
## The `checklist` entry (#1325) shows only in a build with a checklist attached.
## `info_title_text` heads the read-only Info section under the entries
## (#1207, `DevMenuInfo`). `back_text` labels the row at the top of each
## section that returns to the top list (#1301). Each text is optional.

const LABELS: Dictionary[String, String] = {
	"update": "Update to {version}",
	"check_update": "Check for updates",
	"checklist": "Test checklist",
	"close": "Close",
}
const TEXTS: Dictionary[String, String] = {
	"cancel_update_text": "Cancel update to {version}",
	"retry_update_text": "Retry update to {version}",
	"info_title_text": "Info",
	"back_text": "Back",
}
