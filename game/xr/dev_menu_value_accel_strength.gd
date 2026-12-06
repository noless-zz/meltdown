class_name DevMenuValueAccelStrength
extends DevMenuValue

## The Speed-change strength entry's value (#1607, CMF-1): the speed-change
## vignette's strongest closing (`AccelVignette.strongest`), drawn as a bar
## with the percentage beside it (#1458). Left and right step it by
## `AccelVignette.STEP` within `LOWEST`..`HIGHEST`, stopping at the ends;
## confirming returns `accel_strength:<percent>`, which `DevMenuAccelVignette`
## applies. It holds only the menu's own choice (ARC-3).

const PREFIX: String = "accel_strength:"

var strongest: float = AccelVignette.LOWEST


func drawing() -> String:
	return DRAW_BAR


func fill() -> float:
	return clampf(strongest, 0.0, 1.0)


func plain_text() -> String:
	return "%d%%" % roundi(strongest * 100.0)


func step(direction: int) -> void:
	strongest = AccelVignette.snap_strength(strongest + AccelVignette.STEP * signf(direction))


func confirmed() -> String:
	return "%s%d" % [PREFIX, roundi(strongest * 100.0)]
