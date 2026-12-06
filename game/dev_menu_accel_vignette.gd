class_name DevMenuAccelVignette
extends DevMenuEntry

## The dev menu's two speed-change vignette rows in the Comfort section (#1607,
## CMF-1): Speed-change vignette, a switch, and Speed-change strength, a bar.
## One of `DevMenuWiring`'s entry helpers (`DevMenuEntry`, #892).
##
## Both rows exist only while the active preset offers the effect
## (`AccelVignette.allowed`): presets 1 and 2, and the custom mode when its
## file softens the acceleration feel. On presets 3 and 4 they are absent, not
## off, as the owner asked on 30 Nov. A choice applies at once to the
## `AccelVignette` the comfort wiring holds, for this session; it changes only
## what this player sees, never the ship (CMF-6, ARC-3, MP-2).

const LOG_PREFIX: String = "Meltdown: speed-change vignette"
const PREFIX: String = "accel_vignette:"
const ON: String = "on"
const OFF: String = "off"

## The comfort wiring whose `accel` the rows set; null in tests without one.
var comfort: ComfortWiring = null


func _init(p_comfort: ComfortWiring) -> void:
	super([DevMenuSpec.KIND_ACCEL, DevMenuSpec.KIND_ACCEL_STRENGTH],
		[PREFIX, DevMenuValueAccelStrength.PREFIX])
	comfort = p_comfort


## Whether the active preset offers the speed-change vignette, so its rows show.
func offered() -> bool:
	return comfort != null and AccelVignette.allowed(comfort.preset)


## Shows the switch and slider in use on `model`, and the rows only where offered.
func show_on(model: DevMenuModel) -> void:
	model.accel_shown = offered()
	if comfort != null:
		model.values.accel.on = comfort.accel.enabled
		model.values.accel_strength.strongest = comfort.accel.strongest
	model.rows.leave_hidden()


## Once a frame while the menu is open: a Comfort choice into or out of
## presets 1 and 2 adds or removes the rows then.
func follow(model: DevMenuModel) -> void:
	if model.accel_shown != offered():
		show_on(model)


## Applies `accel_vignette:<on|off>` or `accel_strength:<percent>` at once.
func choose(result: String) -> void:
	if comfort == null:
		return
	if result.begins_with(PREFIX):
		comfort.accel.enabled = result == PREFIX + ON
		print("%s %s (menu)" % [LOG_PREFIX, "on" if comfort.accel.enabled else "off"])
		return
	var percent: String = result.substr(DevMenuValueAccelStrength.PREFIX.length())
	if not percent.is_valid_int():
		return
	comfort.accel.strongest = AccelVignette.snap_strength(int(percent) / 100.0)
	print("%s strength %d%% (menu)" % [LOG_PREFIX, roundi(comfort.accel.strongest * 100.0)])
