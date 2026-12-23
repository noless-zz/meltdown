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
## The `remarks` entry (#2831) opens the Remarks page (`DevMenuRemarksPage`):
## `{count}` in its title is how many remarks are kept, `{reason}` in its notes
## is the record's own note on a missing clip or picture. The `remarks_share`
## texts are its WhatsApp row before and after a press (#2904); `{app}` took them.

const LABELS: Dictionary[String, String] = {
	"update": "Update to {version}",
	"check_update": "Check for updates",
	"checklist": "Test checklist",
	"remarks": "Remarks",
	"close": "Close",
}
const TEXTS: Dictionary[String, String] = {
	"cancel_update_text": "Cancel update to {version}",
	"retry_update_text": "Retry update to {version}",
	"info_title_text": "Info",
	"back_text": "Back",
	"remarks_title_text": "Remarks ({count})",
	"remarks_empty_text": "No remarks yet",
	"remarks_clip_text": "clip",
	"remarks_no_clip_text": "no clip",
	"remarks_delete_text": "Delete",
	"remarks_delete_all_text": "Delete all",
	"remarks_confirm_text": "Press again to delete",
	"remarks_no_clip_note_text": "No clip: {reason}",
	"remarks_no_picture_note_text": "No picture: {reason}",
	"remarks_share_text": "Send by WhatsApp",
	"remarks_shared_text": "Handed to {app}",
	"remarks_share_refused_text": "No app took the remarks",
	"remarks_share_unpacked_text": "The remarks were not packed",
	"remarks_share_off_text": "WhatsApp: headset only",
}
