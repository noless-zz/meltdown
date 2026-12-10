class_name StatusPanel
extends StatusPanelGaugeRows

## A small panel fixed in the cockpit, below and ahead of the eye point (#146).
## In flight it draws what a pilot needs in a fight (#1207): hull, shield and
## energy (#227), the countdown (#315), every primary slot, the one that fires
## marked (#1210), the hold (#290), its tally (#1356) and how the level ended (#361). Its other
## rows (speed, preset, build, level, #747) take their values but draw only if
## the look's `rows` names them (`StatusPanelRowList`); the dev menu shows them.
##
## It is given plain values every frame and keeps no reference to the ship or
## the session, so it can never read more than it is handed or write
## simulation state (ARC-3, MP-2). Unshaded labels and flat bars: no
## lights, no textures, nothing per-pixel beyond the glyphs (PRF-2).
##
## Its gauge rows and shared look are its base, `StatusPanelGaugeRows` (#2078).

const NODE_NAME: String = "StatusPanel"
const PRESET_NAME: String = "Preset"
const PRESET_LARGE_NAME: String = "PresetLarge"
const SPEED_NAME: String = "Speed"
const BOOST_NAME: String = "Boost"
const BUILD_NAME: String = "Build"
const HOLD_NAME: String = "Hold"
## The first weapon row; the others are `StatusPanelWeaponRows.node_name`.
const WEAPON_NAME: String = StatusPanelWeaponRows.FIRST_NAME
const OUTCOME_NAME: String = "Outcome"
const LEVEL_NAME: String = "Level"
const ESCAPED_TEXT: String = "ESCAPED"
const LOST_TEXT: String = "SHIP LOST"
## An empty hold is said, not left blank, which looks like an unwired panel.
const HOLD_EMPTY: String = "Hold empty"
const BOOST_ON: String = "BOOST"
const BOOST_RECHARGING: String = "recharging"

## How long a new preset is shown large. Two seconds is long enough to read
## the name after pressing Y without leaving a big label in view during flight.
const PRESET_LARGE_SECONDS: float = 2.0
const BOOST_COLOR: Color = Color(1.0, 0.6, 0.15)
const RECHARGING_COLOR: Color = Color(0.6, 0.6, 0.6)
const WEAPON_Y: float = -0.5 * ROW_PITCH
## The large outcome row sits above everything, clear of the large preset label.
const OUTCOME_Y: float = 0.2

## How many times each row's text was replaced. Only tests read them: they
## show that a per-frame call with the same value leaves the glyphs alone.
var hold_text_changes: int:
	get:
		return _hold_row.text_changes if _hold_row != null else 0
var outcome_text_changes: int:
	get:
		return _outcome_row.text_changes if _outcome_row != null else 0
var level_text_changes: int:
	get:
		return _level_row.text_changes if _level_row != null else 0
## Seconds the large preset label has left; 0 when it is hidden.
var large_seconds_left: float:
	get:
		return preset_row.seconds_left if preset_row != null else 0.0

## The rows the panel draws, from the look file's `rows` (#1207).
var rows: Array[String] = []
## The preset row; `RigViews.show_swivel` tags it (#792).
var preset_row: StatusPanelPresetRow
var _level_row: StatusPanelLevelRow
var _speed: Label3D
var _boost: Label3D
var _hold_row: StatusPanelHoldRow
var tally_row: StatusPanelTallyRow = StatusPanelTallyRow.new(self, StatusPanelLook.shared(), StatusPanelTally.shipped_names())
## One row per primary slot (#1210).
var weapon_rows: StatusPanelWeaponRows
var _outcome_row: StatusPanelOutcomeRow


func _init() -> void:
	name = NODE_NAME
	preset_row = StatusPanelPresetRow.new(self)
	# Rows under the weapon rows are placed by `StatusPanelWeaponRows.place_all`, once the slots are known.
	_speed = StatusPanelLabels.make(self, SPEED_NAME, Vector3(LABEL_X, 0.0, 0.0), SMALL_FONT)
	_add_gauge_labels()
	_boost = StatusPanelLabels.make(self, BOOST_NAME, Vector3(0.04, 0.0, 0.0), SMALL_FONT)
	_hold_row = StatusPanelHoldRow.new(
		StatusPanelLabels.make(self, HOLD_NAME, Vector3(LABEL_X, 0.0, 0.0), SMALL_FONT),
		float(StatusPanelLook.shared()["message_seconds"]))
	weapon_rows = StatusPanelWeaponRows.new(self, Vector3(LABEL_X, WEAPON_Y, 0.0))
	_add_meltdown_row()
	preset_row.add_large(self)
	_level_row = StatusPanelLevelRow.new(self, StatusPanelLook.shared())
	_outcome_row = StatusPanelOutcomeRow.new(
		StatusPanelLabels.make(self, OUTCOME_NAME, Vector3(0.0, OUTCOME_Y, 0.0), LARGE_FONT),
		StatusPanelLook.shared()["escaped_color"])
	_add_gauge_bars()
	# Full until the first gauges arrive, so an unwired panel does not look
	# like a dying ship.
	show_gauges(gauges)
	weapon_rows.place_all(self)
	show_rows(StatusPanelLook.shared()["rows"])


## Draws the rows named in `p_rows` (`StatusPanelRowList.NODES`) and no others.
func show_rows(p_rows: Array[String]) -> void:
	rows = p_rows.duplicate()
	StatusPanelRowList.apply(self, rows)
	weapon_rows.set_layers(StatusPanelRowList.DRAWN_LAYERS if rows.has("weapon") else 0)


## Shows this frame's values. `boost` is `""`, `BOOST_ON` or
## `BOOST_RECHARGING`. A preset number different from the last one shows the
## preset large for `PRESET_LARGE_SECONDS`.
func show_values(preset_number: int, preset_name: String, speed_mps: float,
		boost: String, build_text: String) -> void:
	preset_row.show(preset_number, preset_name, build_text)
	StatusPanelLabels.set_text(_speed, "Speed %d m/s" % roundi(speed_mps))
	StatusPanelLabels.set_text(_boost, boost)
	_boost.modulate = RECHARGING_COLOR if boost == BOOST_RECHARGING else BOOST_COLOR


## Shows the part in the hold by name (`secondary` marks one, #1646); an empty
## string shows `HOLD_EMPTY`. A message from `show_hold_message` keeps the row.
## Safe to call every frame: the label is only rebuilt when the text changes.
func show_hold(part_name: String, secondary: bool = false) -> void:
	_hold_row.show_part(part_name, secondary)


## Puts `message` on the hold row for the look's `message_seconds` (#605).
func show_hold_message(message: String) -> void:
	_hold_row.show_message(message)


## Seconds the hold message has left; 0 when the row shows the hold.
func hold_message_seconds_left() -> float:
	return _hold_row.seconds_left


## Shows one row per primary slot: `names` holds each slot's weapon name, ""
## for an empty slot. Every filled slot fires (#1261) and carries the mark. A
## slot filled this frame shows this frame. Safe to call every frame.
func show_weapons(names: Array[String]) -> void:
	if weapon_rows.show_slots(names):
		weapon_rows.place_all(self)  # A ship with another slot count: the rows below move.


## Shows how the level ended, from `ExitRule.Outcome` (#361); see
## `StatusPanelOutcomeRow.show`. Safe to call every frame.
func show_outcome(outcome: int) -> void:
	_outcome_row.show(outcome)


func outcome_visible() -> bool:
	return _outcome_row.visible()


## Names what this launch flies (#747); see `StatusPanelLevelRow.show_level`.
## Safe to call every frame.
func show_level(level_seed: String, level_name: String) -> void:
	_level_row.show_level(level_seed, level_name)


## Runs the large preset label's and the hold message's timers by `delta`
## seconds.
func advance(delta: float) -> void:
	_hold_row.advance(delta)
	preset_row.advance(delta)


## The text each label shows, by node name, for tests and logs.
func texts() -> Dictionary:
	var shown: Dictionary = {}
	for child: Node in get_children():
		if child is Label3D:
			shown[String(child.name)] = (child as Label3D).text
	return shown


func large_preset_visible() -> bool:
	return preset_row.large_visible()


## The panel's transform under the rig origin. `cockpit` is where the ship's
## centre (the eye point) sits in the rig's tracked space, so the panel moves
## with the ship and not with the head. Where it sits is the look file's fixed
## `place_m` (#605, #1545): the flight-test panel and the escape cue hang from it.
static func rig_transform(cockpit: Transform3D) -> Transform3D:
	return cockpit * StatusPanelLook.placement(StatusPanelLook.shared())


## Where a row at panel height `row_y` sits from the eye point, in the
## cockpit's space.
static func row_point(row_y: float) -> Vector3:
	return rig_transform(Transform3D.IDENTITY) * Vector3(0.0, row_y, 0.0)
