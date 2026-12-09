extends RefCounted

## The four comfort presets against the table in requirements section 3
## (CMF-1, CMF-2, CMF-3): the files, the table and every field. What each
## preset leaves on or off and custom copies are in `test_comfort_preset_modes.gd`,
## the separation from the simulation (CMF-6, ARC-3) in
## `test_comfort_preset_separation.gd` (#2033); both read the helpers here.

const PRESET_DIR: String = "res://xr/presets"
const PRESET_SCRIPT: String = "res://xr/comfort_preset.gd"

const Yaw = ComfortPreset.YawMode
const Pitch = ComfortPreset.PitchMode
const Roll = ComfortPreset.RollMode
const Trigger = ComfortPreset.VignetteTrigger
const Frame = ComfortPreset.CockpitKind
const NONE: float = ComfortPreset.NO_LIMIT

## One entry per preset, one key per table row. Numbers the table leaves open
## are the defaults chosen in pull request for #43.
var expected: Dictionary[String, Dictionary] = {
	"anchored": {
		"display_name": "Anchored",
		"yaw_mode": Yaw.SNAP, "snap_angle_deg": 30.0, "yaw_rate_cap_deg_per_s": NONE,
		"pitch_mode": Pitch.SNAP, "pitch_rate_cap_deg_per_s": NONE, "pitch_limit_deg": 60.0,
		"roll_mode": Roll.OFF_AUTO_LEVEL, "auto_level": true,
		"auto_level_rate_deg_per_s": 30.0, "auto_level_snap_threshold_deg": 10.0,
		"vignette_strength": 0.8, "vignette_trigger": Trigger.ALL_MOTION,
		"cockpit_frame": Frame.SOLID_SMALL_WINDOWS,
		"cockpit_file": "res://xr/cockpits/anchored.json",
		"acceleration_softening": true, "inertia_drift": false,
		"hit_shake": 0.0, "hit_spin": false,
		"refresh_rate_hz": 90, "allow_120_hz": false,
		"break_reminder_minutes": 30.0,
		"look_aim": true,
		"climb_view": true,
		"headlight_follow": true,
		"swivel_enabled": false, "swivel_dead_zone_deg": 30.0, "swivel_gain_per_deg": 0.03,
		"swivel_max_input": 1.0, "swivel_follow_deg_per_s": 5.0,
	},
	"guided": {
		"display_name": "Guided",
		"yaw_mode": Yaw.SMOOTH, "snap_angle_deg": 30.0, "yaw_rate_cap_deg_per_s": 60.0,
		"pitch_mode": Pitch.SMOOTH, "pitch_rate_cap_deg_per_s": 45.0, "pitch_limit_deg": NONE,
		"roll_mode": Roll.OFF_AUTO_LEVEL, "auto_level": true,
		"auto_level_rate_deg_per_s": 30.0, "auto_level_snap_threshold_deg": NONE,
		"vignette_strength": 0.5, "vignette_trigger": Trigger.ROTATION,
		"cockpit_frame": Frame.SOLID_WIDE_CANOPY,
		"cockpit_file": "res://xr/cockpits/guided.json",
		"acceleration_softening": true, "inertia_drift": false,
		"hit_shake": 0.3, "hit_spin": false,
		"refresh_rate_hz": 90, "allow_120_hz": false,
		"break_reminder_minutes": 30.0,
		"look_aim": true,
		"climb_view": false,
		"headlight_follow": false,
		"swivel_enabled": false, "swivel_dead_zone_deg": 30.0, "swivel_gain_per_deg": 0.03,
		"swivel_max_input": 1.0, "swivel_follow_deg_per_s": 5.0,
	},
	"pilot": {
		"display_name": "Pilot",
		"yaw_mode": Yaw.SMOOTH, "snap_angle_deg": 30.0, "yaw_rate_cap_deg_per_s": NONE,
		"pitch_mode": Pitch.SMOOTH, "pitch_rate_cap_deg_per_s": NONE, "pitch_limit_deg": NONE,
		"roll_mode": Roll.MANUAL, "auto_level": false,
		"auto_level_rate_deg_per_s": 30.0, "auto_level_snap_threshold_deg": NONE,
		"vignette_strength": 0.25, "vignette_trigger": Trigger.FAST_ROTATION,
		"cockpit_frame": Frame.OPEN_CANOPY,
		"cockpit_file": "res://xr/cockpits/open.json",
		"acceleration_softening": false, "inertia_drift": false,
		"hit_shake": 1.0, "hit_spin": false,
		"refresh_rate_hz": 90, "allow_120_hz": false,
		"break_reminder_minutes": 30.0,
		"look_aim": false,
		"climb_view": false,
		"headlight_follow": false,
		"swivel_enabled": false, "swivel_dead_zone_deg": 30.0, "swivel_gain_per_deg": 0.03,
		"swivel_max_input": 1.0, "swivel_follow_deg_per_s": 5.0,
	},
	"unrestricted": {
		"display_name": "Unrestricted",
		"yaw_mode": Yaw.SMOOTH, "snap_angle_deg": 30.0, "yaw_rate_cap_deg_per_s": NONE,
		"pitch_mode": Pitch.SMOOTH, "pitch_rate_cap_deg_per_s": NONE, "pitch_limit_deg": NONE,
		"roll_mode": Roll.FULLY_MANUAL, "auto_level": false,
		"auto_level_rate_deg_per_s": 30.0, "auto_level_snap_threshold_deg": NONE,
		"vignette_strength": 0.0, "vignette_trigger": Trigger.NEVER,
		"cockpit_frame": Frame.MINIMAL_GLASS,
		"cockpit_file": "res://xr/cockpits/glass.json",
		"acceleration_softening": false, "inertia_drift": true,
		"hit_shake": 1.0, "hit_spin": true,
		"refresh_rate_hz": 90, "allow_120_hz": true,
		"break_reminder_minutes": 0.0,
		"look_aim": false,
		"climb_view": false,
		"headlight_follow": false,
		"swivel_enabled": false, "swivel_dead_zone_deg": 30.0, "swivel_gain_per_deg": 0.03,
		"swivel_max_input": 1.0, "swivel_follow_deg_per_s": 5.0,
	},
}


static func preset_path(preset_name: String) -> String:
	return "%s/comfort_%s.tres" % [PRESET_DIR, preset_name]


static func load_preset(preset_name: String) -> ComfortPreset:
	return ResourceLoader.load(preset_path(preset_name), "", ResourceLoader.CACHE_MODE_IGNORE) \
		as ComfortPreset


## Names of the fields the preset script declares, in declaration order.
static func field_names() -> Array[String]:
	var names: Array[String] = []
	var script: GDScript = load(PRESET_SCRIPT) as GDScript
	for property: Dictionary in script.get_script_property_list():
		if int(property["usage"]) & PROPERTY_USAGE_SCRIPT_VARIABLE:
			names.append(str(property["name"]))
	return names


func test_each_preset_loads() -> String:
	for preset_name: String in expected:
		if load_preset(preset_name) == null:
			return "%s does not load as a ComfortPreset" % preset_path(preset_name)
	return ""


func test_preset_folder_holds_exactly_the_four_presets() -> String:
	var dir: DirAccess = DirAccess.open(PRESET_DIR)
	if dir == null:
		return "cannot open %s" % PRESET_DIR
	var found: Array[String] = []
	for file: String in dir.get_files():
		if file.ends_with(".tres"):
			found.append(file)
	found.sort()
	var wanted: Array[String] = []
	for preset_name: String in expected:
		wanted.append("comfort_%s.tres" % preset_name)
	wanted.sort()
	if found != wanted:
		return "expected %s, found %s" % [str(wanted), str(found)]
	return ""


func test_table_covers_every_field() -> String:
	var fields: Array[String] = field_names()
	if fields.is_empty():
		return "no fields read from %s" % PRESET_SCRIPT
	for preset_name: String in expected:
		var keys: Array[String] = []
		keys.assign(expected[preset_name].keys())
		for field: String in fields:
			if not keys.has(field):
				return "%s: the test table has no value for %s" % [preset_name, field]
		for key: String in keys:
			if not fields.has(key):
				return "%s: %s is not a field of ComfortPreset" % [preset_name, key]
	return ""


func test_each_field_matches_the_table() -> String:
	for preset_name: String in expected:
		var preset: ComfortPreset = load_preset(preset_name)
		if preset == null:
			return "%s does not load" % preset_name
		var row: Dictionary = expected[preset_name]
		for field: String in row:
			var got: Variant = preset.get(field)
			if got != row[field]:
				return "%s.%s is %s, expected %s" % [preset_name, field, str(got), str(row[field])]
	return ""


func test_every_preset_file_states_every_field() -> String:
	# A field left out of a file would follow the class default, so changing
	# a default would silently change a preset.
	var fields: Array[String] = field_names()
	for preset_name: String in expected:
		var text: String = FileAccess.get_file_as_string(preset_path(preset_name))
		for field: String in fields:
			if not text.contains("\n%s = " % field):
				return "%s does not state %s" % [preset_path(preset_name), field]
	return ""
