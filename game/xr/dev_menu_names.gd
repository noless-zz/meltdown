class_name DevMenuNames
extends RefCounted

## The names the development menu (`DevMenuModel`) uses: the input actions it
## reads, the prefixes and words of what `press` returns, and the entry kinds
## confirming acts on. Fixed tables with no state, so they live apart from the
## menu's state and keep `dev_menu_model.gd` under 260 lines (#2193, DEV-1).
## `DevMenuModel` extends it, so `DevMenuModel.CONFIRM`, `DevMenuModel.ACTIONS`
## and every other name still work for every caller.

const UP: String = "menu_up"
const DOWN: String = "menu_down"
const LEFT: String = "menu_left"
const RIGHT: String = "menu_right"
const CONFIRM: String = "menu_confirm"
## Step the seed while the level entry shows a seed: by 1, and by 10 (`FAR`).
const SEED_DOWN: String = "menu_seed_down"
const SEED_UP: String = "menu_seed_up"
const SEED_DOWN_FAR: String = "menu_seed_down_far"
const SEED_UP_FAR: String = "menu_seed_up_far"
const ACTIONS: Array[String] = [UP, DOWN, LEFT, RIGHT, CONFIRM, SEED_DOWN, SEED_UP,
	SEED_DOWN_FAR, SEED_UP_FAR]
const SEED_STEPS: Dictionary = {SEED_DOWN: -1, SEED_UP: 1, SEED_DOWN_FAR: -10, SEED_UP_FAR: 10}
const CONTROLS_PREFIX: String = "controls:"
const HANDS_PREFIX: String = "hands:"
const PITCH_PREFIX: String = "pitch:"
const COMFORT_PREFIX: String = "comfort:"
const BREAK_PREFIX: String = "break:"
const BREAK_ON: String = "on"
const BREAK_OFF: String = "off"
const REFRESH_PREFIX: String = "refresh:"
const REFRESH_HIGH: String = RefreshChoice.ON
const REFRESH_STANDARD: String = RefreshChoice.OFF
const SWIVEL_PREFIX: String = "swivel:"
const SWIVEL_ON: String = "on"
const SWIVEL_OFF: String = "off"
const AUTO_LEVEL_PREFIX: String = "auto_level:"
const AUTO_LEVEL_ON: String = "on"
const AUTO_LEVEL_OFF: String = "off"
const FOVEATION_PREFIX: String = "foveation:"
## The hand and pitch choices, in the order left / right steps through them.
const HANDS: Array[String] = ["right", "left"]
const PITCHES: Array[String] = ["normal", "inverted"]
const LEVEL_PREFIX: String = "level:"
const RANDOM: String = DevMenuLevels.RANDOM
const RESTART: String = "restart"
const FLIGHT_TEST: String = "flight_test"
const CLOSE: String = "close"
const UPDATE: String = "update"
const CHECK_UPDATE: String = "check_update"
const RETURN: String = "return_to_base"
const CHECKLIST: String = "checklist"
const MUTE_PREFIX: String = "mute:"  # The ship follows (#3111).
const REMARKS: String = "remarks"  # Opens the Remarks page in the menu (#2831).

## The entries confirming acts on with no value to step (`value` gives null).
const ACTION_KINDS: Array[String] = [DevMenuSpec.KIND_RESTART, DevMenuSpec.KIND_FLIGHT_TEST,
	DevMenuSpec.KIND_UPDATE, DevMenuSpec.KIND_CLOSE, DevMenuSpec.KIND_RETURN, DevMenuSpec.KIND_CHECKLIST,
	DevMenuSpec.KIND_CHECK_UPDATE, DevMenuSpec.KIND_REMARKS,
	DevMenuSpecTeam.KINDS[0], DevMenuSpecTeam.KINDS[1], DevMenuSpecTeam.KINDS[2], DevMenuSpecTeam.KINDS[3]]
## What confirming each action entry but Return to base and the mutes returns; anything else closes.
const ACTION_RESULTS: Dictionary = {DevMenuSpec.KIND_RESTART: RESTART, DevMenuSpec.KIND_FLIGHT_TEST: FLIGHT_TEST,
	DevMenuSpec.KIND_UPDATE: UPDATE, DevMenuSpec.KIND_CHECKLIST: CHECKLIST,
	DevMenuSpec.KIND_CHECK_UPDATE: CHECK_UPDATE, DevMenuSpec.KIND_REMARKS: REMARKS}

## What `kind` gives on a section row and on a section's Back row (#1301).
const KIND_SECTION: String = "section"
const KIND_BACK: String = "back"
