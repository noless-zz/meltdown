class_name DevMenuValueUpdate
extends DevMenuValue

## The menu's update entry drawn as a bar while its build downloads (#1652,
## DEV-8): the share done from the same `UpdateProgress` the base's sign draws,
## a sweeping block while the size is unknown, and the progress line as the
## row's words. Not registered as a value in `DevMenuValues`: the entry stays
## an action (cancel, retry or take the build), so `DevMenuModel` confirms it
## as before. It reads the model and writes nothing (MP-2, ARC-3).

## Steps the sweep is drawn at, so the row is not rebuilt every frame.
const PULSE_STEPS: float = 20.0

var progress: UpdateProgress


func _init(p_progress: UpdateProgress) -> void:
	progress = p_progress


## The bar for `model`'s update entry, or null while nothing downloads.
static func of(model: DevMenuModel) -> DevMenuValueUpdate:
	if model.update_progress == null or not model.update_progress.is_active():
		return null
	return DevMenuValueUpdate.new(model.update_progress)


## The words after the update entry's bar; "" while nothing downloads.
static func words(model: DevMenuModel) -> String:
	var shown: DevMenuValueUpdate = of(model)
	return shown.plain_text() if shown != null else ""


func drawing() -> String:
	return DRAW_BAR


func fill() -> float:
	return maxf(progress.share, 0.0)


func pulse() -> float:
	if progress.pulse < 0.0:
		return -1.0
	return round(progress.pulse * PULSE_STEPS) / PULSE_STEPS


func plain_text() -> String:
	return progress.line()
