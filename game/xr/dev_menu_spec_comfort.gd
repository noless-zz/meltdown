class_name DevMenuSpecComfort
extends RefCounted

## The dev menu's Comfort section in `res://xr/dev_menu.json` (#1301, #2034,
## split from `DevMenuSpec`): each entry kind's built-in label and each text's
## built-in value. A new comfort entry adds them here. Each text is optional.
##
## The `comfort` entry (#805) shows each comfort preset's own `display_name`,
## from the preset files. With a valid custom comfort file it also offers the
## custom mode (#837), shown as `custom_text` with `{base}` naming its base preset.
## The `break` entry (#821) shows `break_on_text` / `break_off_text`.
## The `refresh` entry (#852) shows `refresh_90_text` / `refresh_120_text`,
## and `refresh_note_text` after it while the active preset does not allow 120 Hz.
## The `swivel` entry (#853) shows `swivel_on_text` / `swivel_off_text`, with
## `swivel_custom_text` after it while the custom file decides.
## The `auto_level` entry (#1247) shows `auto_level_on_text` /
## `auto_level_off_text`, with `auto_level_preset_text` after it while the
## preset always levels.
## The `foveation` entry (#871) shows `foveation_off_text` or the level, with
## `foveation_dynamic_text` after it when dynamic and `foveation_note_text` last.
## `accel_vignette` / `accel_strength` (#1607) show only where the preset offers them.

const LABELS: Dictionary[String, String] = {
	"comfort": "Comfort",
	"break": "Break reminder",
	"refresh": "Refresh",
	"swivel": "Swivel chair",
	"foveation": "Foveation",
	"auto_level": "Auto-level",
	"accel_vignette": "Speed-change vignette",
	"accel_strength": "Speed-change strength",
}
const TEXTS: Dictionary[String, String] = {
	"custom_text": "Custom (base {base})",
	"break_on_text": "On",
	"break_off_text": "Off",
	"refresh_90_text": "90 Hz",
	"refresh_120_text": "120 Hz",
	"refresh_note_text": "(preset 4 only)",
	"swivel_on_text": "On",
	"swivel_off_text": "Off",
	"swivel_custom_text": "(custom file)",
	"auto_level_on_text": "On",
	"auto_level_off_text": "Off",
	"auto_level_preset_text": "(preset)",
	"foveation_off_text": "Off",
	"foveation_dynamic_text": "dynamic",
	"foveation_note_text": "(this session)",
}
