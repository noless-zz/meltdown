extends RefCounted

## What each comfort preset leaves on or off, against the table in requirements
## section 3 (CMF-1, CMF-2, CMF-3): preset 1 never rotates smoothly, preset 4
## steps in nowhere, and a custom copy of any preset can change any field
## without touching the preset. Split from `test_comfort_preset.gd` (#2033).

const Table := preload("res://tests/test_comfort_preset.gd")
const Yaw = ComfortPreset.YawMode
const Pitch = ComfortPreset.PitchMode
const Roll = ComfortPreset.RollMode
const Trigger = ComfortPreset.VignetteTrigger
const Frame = ComfortPreset.CockpitKind
const NONE: float = ComfortPreset.NO_LIMIT


func test_anchored_never_rotates_smoothly() -> String:
	var preset: ComfortPreset = Table.load_preset("anchored")
	if preset.yaw_mode != Yaw.SNAP:
		return "preset 1 yaw is not snap"
	if preset.pitch_mode != Pitch.SNAP:
		return "preset 1 pitch is not snap"
	if preset.pitch_limit_deg != 60.0:
		return "preset 1 pitch limit is %s, expected 60" % preset.pitch_limit_deg
	if preset.roll_mode != Roll.OFF_AUTO_LEVEL:
		return "preset 1 roll is not off"
	if preset.hit_spin or preset.hit_shake != 0.0:
		return "preset 1 moves the view on a hit"
	if preset.has_smooth_rotation():
		return "preset 1 reports smooth rotation"
	return ""


func test_only_anchored_is_free_of_smooth_rotation() -> String:
	for preset_name: String in ["guided", "pilot", "unrestricted"]:
		if not Table.load_preset(preset_name).has_smooth_rotation():
			return "%s reports no smooth rotation" % preset_name
	return ""


func test_unrestricted_has_no_intervention() -> String:
	var preset: ComfortPreset = Table.load_preset("unrestricted")
	if preset.yaw_mode == Yaw.SNAP or preset.pitch_mode == Pitch.SNAP:
		return "preset 4 snaps"
	if preset.vignette_strength != 0.0 or preset.vignette_trigger != Trigger.NEVER:
		return "preset 4 has a vignette"
	if preset.acceleration_softening:
		return "preset 4 softens acceleration"
	if preset.auto_level or preset.roll_mode != Roll.FULLY_MANUAL:
		return "preset 4 levels the view"
	if preset.yaw_rate_cap_deg_per_s != NONE or preset.pitch_rate_cap_deg_per_s != NONE \
			or preset.pitch_limit_deg != NONE:
		return "preset 4 caps rotation"
	if not preset.has_no_intervention():
		return "preset 4 reports an intervention"
	return ""


func test_other_presets_report_an_intervention() -> String:
	for preset_name: String in ["anchored", "guided", "pilot"]:
		if Table.load_preset(preset_name).has_no_intervention():
			return "%s reports no intervention" % preset_name
	return ""


func test_custom_preset_from_any_preset_changes_any_field() -> String:
	var replacement: Dictionary = {
		"display_name": "Custom", "yaw_mode": Yaw.SMOOTH, "snap_angle_deg": 45.0,
		"yaw_rate_cap_deg_per_s": 75.0, "pitch_mode": Pitch.SNAP,
		"pitch_rate_cap_deg_per_s": 20.0, "pitch_limit_deg": 30.0,
		"roll_mode": Roll.MANUAL, "auto_level": false, "auto_level_rate_deg_per_s": 45.0,
		"auto_level_snap_threshold_deg": 15.0, "vignette_strength": 0.6,
		"vignette_trigger": Trigger.FAST_ROTATION, "cockpit_frame": Frame.OPEN_CANOPY,
		"cockpit_file": "res://xr/cockpits/custom.json",
		"acceleration_softening": false, "inertia_drift": true, "hit_shake": 0.5,
		"hit_spin": true, "refresh_rate_hz": 72, "allow_120_hz": true,
		"break_reminder_minutes": 45.0, "look_aim": true, "climb_view": true, "headlight_follow": true,
		"swivel_enabled": true, "swivel_dead_zone_deg": 20.0,
		"swivel_gain_per_deg": 0.05, "swivel_max_input": 0.7, "swivel_follow_deg_per_s": 10.0,
	}
	var expected: Dictionary[String, Dictionary] = Table.new().expected
	for preset_name: String in expected:
		var original: ComfortPreset = Table.load_preset(preset_name)
		var custom: ComfortPreset = original.duplicate() as ComfortPreset
		for field: String in Table.field_names():
			if not replacement.has(field):
				return "the test has no replacement value for %s" % field
			custom.set(field, replacement[field])
			if custom.get(field) != replacement[field]:
				return "%s: custom %s did not take %s" % [preset_name, field, str(replacement[field])]
		for field: String in expected[preset_name]:
			if original.get(field) != expected[preset_name][field]:
				return "%s: changing the custom copy changed %s" % [preset_name, field]
	return ""
