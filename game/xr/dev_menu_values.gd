class_name DevMenuValues
extends RefCounted

## The development menu's value table (#908): one value helper per value entry
## kind, built from the menu spec. Split from `DevMenuModel` (#1282) so the
## model keeps the highlight, the presses and the action rows, and a new value
## entry adds one field and one table line here (ARC-4, files under about 300
## lines). The helpers only hold the menu's own choice; none reads or writes
## the simulation (MP-2, ARC-3).

var scheme: DevMenuValueList
var hands: DevMenuValueList
var pitch: DevMenuValueList
var comfort: DevMenuValueComfort
var break_reminder: DevMenuValueToggle
var refresh: DevMenuValueToggle
var swivel: DevMenuValueToggle
var auto_level: DevMenuValueToggle
var foveation: DevMenuValueFoveation
var level: DevMenuValueLevel
## On is the cockpit place and the map following the ship (#1321).
var map_place: DevMenuValueToggle
var map_turn: DevMenuValueToggle
## The skin packs (#1726); `DevMenuSkin` fills the list when the menu opens.
var skin: DevMenuValueSkin
## Auto, Always shown or Hidden (#1852, `LabelSetting.MODES`).
var labels: DevMenuValueList
var render_scale: DevMenuValueRenderScale = DevMenuValueRenderScale.new()  # Read-only (#1417).
## The speed-change vignette's switch and slider (#1607), with the break entry's On / Off words.
var accel: DevMenuValueToggle
var accel_strength: DevMenuValueAccelStrength = DevMenuValueAccelStrength.new()
## The rock soften test switch (#2274), off by default, with the break entry's On / Off words.
var rock_soften: DevMenuValueToggle

var _by_kind: Dictionary[String, DevMenuValue] = {}


## The value helpers for the entries of `spec`, the Level entry showing `levels`.
func _init(spec: DevMenuSpec, levels: DevMenuLevels) -> void:
	scheme = DevMenuValueList.new(DevMenuModel.CONTROLS_PREFIX, spec.schemes)
	hands = DevMenuValueList.new(DevMenuModel.HANDS_PREFIX, DevMenuModel.HANDS,
		[spec.right_handed_text, spec.left_handed_text] as Array[String])
	pitch = DevMenuValueList.new(DevMenuModel.PITCH_PREFIX, DevMenuModel.PITCHES,
		[spec.normal_pitch_text, spec.inverted_pitch_text] as Array[String])
	comfort = DevMenuValueComfort.new(DevMenuModel.COMFORT_PREFIX, spec.custom_text)
	break_reminder = DevMenuValueToggle.new(DevMenuModel.BREAK_PREFIX, DevMenuModel.BREAK_ON,
		DevMenuModel.BREAK_OFF, spec.break_on_text, spec.break_off_text, "", true)
	refresh = DevMenuValueToggle.new(DevMenuModel.REFRESH_PREFIX, DevMenuModel.REFRESH_HIGH,
		DevMenuModel.REFRESH_STANDARD, spec.refresh_120_text, spec.refresh_90_text,
		spec.refresh_note_text)
	swivel = DevMenuValueToggle.new(DevMenuModel.SWIVEL_PREFIX, DevMenuModel.SWIVEL_ON,
		DevMenuModel.SWIVEL_OFF, spec.swivel_on_text, spec.swivel_off_text,
		spec.swivel_custom_text)
	auto_level = DevMenuValueToggle.new(DevMenuModel.AUTO_LEVEL_PREFIX,
		DevMenuModel.AUTO_LEVEL_ON, DevMenuModel.AUTO_LEVEL_OFF, spec.auto_level_on_text,
		spec.auto_level_off_text, spec.auto_level_preset_text)
	foveation = DevMenuValueFoveation.new(DevMenuModel.FOVEATION_PREFIX,
		spec.foveation_off_text, spec.foveation_dynamic_text, spec.foveation_note_text)
	level = DevMenuValueLevel.new(DevMenuModel.LEVEL_PREFIX, levels, spec)
	map_place = DevMenuValueToggle.new(MapChoice.PLACE_PREFIX, MapChoice.PLACE_COCKPIT,
		MapChoice.PLACE_HAND, spec.map_cockpit_text, spec.map_hand_text)
	map_turn = DevMenuValueToggle.new(MapChoice.TURN_PREFIX, MapChoice.TURN_FOLLOWS,
		MapChoice.TURN_FIXED, spec.map_follows_text, spec.map_fixed_text)
	labels = DevMenuValueList.new(LabelSetting.PREFIX, LabelSetting.MODES,
		[spec.labels_auto_text, spec.labels_shown_text, spec.labels_hidden_text] as Array[String])
	accel = DevMenuValueToggle.new(DevMenuAccelVignette.PREFIX, DevMenuAccelVignette.ON,
		DevMenuAccelVignette.OFF, spec.break_on_text, spec.break_off_text, "", true)
	rock_soften = DevMenuValueToggle.new(DevMenuRockSoften.PREFIX, DevMenuRockSoften.ON,
		DevMenuRockSoften.OFF, spec.break_on_text, spec.break_off_text)
	skin = DevMenuValueSkin.new(SkinChoice.PREFIX, spec.skin_refused_text, spec.skin_in_use_text,
		spec.skin_loading_text)
	_by_kind = {DevMenuSpec.KIND_CONTROLS: scheme,
		DevMenuSpec.KIND_HANDS: hands, DevMenuSpec.KIND_PITCH: pitch,
		DevMenuSpec.KIND_COMFORT: comfort, DevMenuSpec.KIND_BREAK: break_reminder,
		DevMenuSpec.KIND_REFRESH: refresh, DevMenuSpec.KIND_SWIVEL: swivel,
		DevMenuSpec.KIND_FOVEATION: foveation, DevMenuSpec.KIND_AUTO_LEVEL: auto_level,
		DevMenuSpec.KIND_LEVEL: level, DevMenuSpec.KIND_MAP_PLACE: map_place,
		DevMenuSpec.KIND_MAP_TURN: map_turn, DevMenuSpec.KIND_RENDER_SCALE: render_scale,
		DevMenuSpec.KIND_SKIN: skin, DevMenuSpec.KIND_LABELS: labels,
		DevMenuSpec.KIND_ACCEL: accel, DevMenuSpec.KIND_ACCEL_STRENGTH: accel_strength,
		DevMenuSpec.KIND_ROCK_SOFTEN: rock_soften}


## The value helper of entry kind `entry_kind`, or null for an action entry.
func value(entry_kind: String) -> DevMenuValue:
	return _by_kind.get(entry_kind, null)


## The words entry kind `entry_kind` shows for its value; "" for an action entry.
func value_text(entry_kind: String) -> String:
	var helper: DevMenuValue = value(entry_kind)
	return helper.value_text() if helper != null else ""
